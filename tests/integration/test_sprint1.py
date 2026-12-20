"""Resto de historias del sprint 1: crear y modificar usuarios, tareas propias del alumno,
clases, tareas de clase y foto de perfil."""
import struct
import zlib

from sqlalchemy import text

from conftest import LUNES, as_user, error_code

AJUSTES_ALUMNO = {
    "stud_access_main_col": "#ffffff",
    "stud_access_sec_col": "#000000",
    "stud_access_ntasks_visible": 4,
    "stud_access_pictograms": True,
    "stud_access_contrast": False,
    "stud_access_fontsize": 18,
    "stud_access_filters": True,
    "stud_access_ndays_visible": 7,
    "stud_access_prof_mod": False,
    "stud_access_timebar": True,
    "stud_access_talkback": False,
    "stud_access_profile_mod": True,
    "stud_access_task_mod": True,
    "stud_access_img_pwd": False,
}


def _bloque_png(tipo, datos):
    return struct.pack(">I", len(datos)) + tipo + datos + struct.pack(">I", zlib.crc32(tipo + datos))


PNG = (
    b"\x89PNG\r\n\x1a\n"
    + _bloque_png(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
    + _bloque_png(b"IDAT", zlib.compress(b"\x00\xff\x00\x00"))
    + _bloque_png(b"IEND", b"")
)
JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 32 + b"\xff\xd9"
_CUERPO_WEBP = b"WEBPVP8 " + b"\x00" * 24
WEBP = b"RIFF" + struct.pack("<I", len(_CUERPO_WEBP)) + _CUERPO_WEBP


def subir_foto(
    client,
    usuario,
    contenido,
    nombre="foto",
    rol_destino="student",
    username_destino="pablo",
    propia=False,
    alt_text=None,
):
    ruta = (
        "/users/me/avatar"
        if propia
        else f"/users/{rol_destino}/{username_destino}/avatar"
    )
    return client.put(
        ruta,
        files={"file": (nombre, contenido)},
        data={"alt_text": alt_text} if alt_text is not None else None,
        headers=as_user(usuario),
    )


def crear_tarea_propia(client, usuario="pablo", hora="17:00"):
    body = {"task_title": "Mia", "task_date": LUNES, "task_duration": 30}
    if hora is not None:
        body["task_start_hour"] = hora
    return client.post("/student-tasks/me", json=body, headers=as_user(usuario))


def crear_tarea_individual(client, usuario, hora):
    body = {"task_title": "Tarea", "task_date": LUNES, "task_start_hour": hora, "task_duration": 30}
    return client.post("/student-tasks/students/pablo", json=body, headers=as_user(usuario))


def crear_tarea_de_clase(client, usuario="lucia"):
    body = {"task_title": "Clase", "task_date": LUNES, "task_start_hour": "10:00", "task_duration": 30}
    return client.post("/classes/1A/tasks", json=body, headers=as_user(usuario))


# ---------------------------------------------------------- crear usuarios

def test_admin_crea_un_alumno_que_puede_entrar(client):
    body = {"username": "luis", "full_name": "Luis Perez", "password": "1234", "role": "student", **AJUSTES_ALUMNO}
    assert client.post("/users", json=body, headers=as_user("admin")).status_code == 200
    datos = {"username": "luis", "password": "1234", "role": "student"}
    assert client.post("/auth/login", json=datos).status_code == 200


def test_admin_crea_cuentas(client, count):
    for rol in ["admin", "staff", "parent"]:
        body = {"username": f"n{rol}", "full_name": "Nombre", "password": "x", "role": rol}
        assert client.post("/users", json=body, headers=as_user("admin")).status_code == 200
    assert count("users WHERE username LIKE 'n%'") == 3


def test_no_se_repiten_usuarios(client):
    base = {"full_name": "Nombre", "password": "x", "role": "parent"}
    cabecera = as_user("admin")
    assert client.post("/users", json={**base, "username": "madre"}, headers=cabecera).status_code == 409


def test_solo_el_admin_crea_usuarios(client):
    body = {"username": "x1", "full_name": "Nombre", "password": "x", "role": "parent"}
    assert client.post("/users", json=body, headers=as_user("lucia")).status_code == 403


# ------------------------------------------------------ modificar usuarios

def test_admin_modifica_nombre(client, count):
    body = {"full_name": "Otra"}
    assert client.put("/users/parent/madre", json=body, headers=as_user("admin")).status_code == 200
    assert count("users WHERE username = 'madre' AND full_name = 'Otra'") == 1


def test_cambiar_la_contrasena_cierra_la_sesion(client):
    cabecera = as_user("madre")
    assert client.put("/users/parent/madre", json={"password": "Nueva1"}, headers=as_user("admin")).status_code == 200
    assert client.get("/student-links/parents/madre/students", headers=cabecera).status_code == 401
    datos = {"username": "madre", "password": "Nueva1", "role": "parent"}
    assert client.post("/auth/login", json=datos).status_code == 200


def test_renombrar_un_alumno_conserva_sus_vinculos(client, count):
    assert crear_tarea_de_clase(client).status_code == 201
    assert client.put("/users/student/pablo", json={"username": "pablito"}, headers=as_user("admin")).status_code == 200
    assert count("class_stud WHERE stud_usr_fk = 'pablito'") == 1
    assert count("par_stud WHERE stud_usr_fk = 'pablito'") == 1
    assert count("stud_task WHERE stud_usr_fk = 'pablito'") == 1


def test_renombrar_al_personal_actualiza_el_autor_de_sus_tareas(client, count):
    crear_tarea_individual(client, "lucia", "10:00")
    assert client.put("/users/staff/lucia", json={"username": "lucia2"}, headers=as_user("admin")).status_code == 200
    assert count("Tasks WHERE task_creator = 'lucia2'") == 1


def test_sin_ser_admin_no_se_editan_otras_cuentas_ni_el_nombre(client):
    assert client.put("/users/parent/otra_madre", json={"password": "x"}, headers=as_user("madre")).status_code == 403
    assert client.put("/users/parent/madre", json={"full_name": "Otro"}, headers=as_user("madre")).status_code == 403


def test_no_se_puede_cambiar_el_rol(client):
    assert client.put("/users/parent/madre", json={"role": "staff"}, headers=as_user("admin")).status_code == 403


# ----------------------------------------------- consulta y tareas del alumno

def test_admin_consulta_los_alumnos_de_un_tutor(client):
    r = client.get("/student-links/parents/madre/students", headers=as_user("admin"))
    assert r.status_code == 200
    assert [a["username"] for a in r.json()["students"]] == ["pablo"]


def test_el_alumno_crea_y_elimina_su_tarea(client, count):
    r = crear_tarea_propia(client)
    assert r.status_code == 201
    assert r.json()["task_creator"] == "pablo"
    tarea = r.json()["task_id"]
    borrado = client.delete(f"/student-tasks/me/{tarea}", params={"task_date": LUNES}, headers=as_user("pablo"))
    assert borrado.status_code == 200
    assert count("Tasks WHERE task_id = :t", t=tarea) == 0


def test_el_alumno_no_crea_una_tarea_sin_hora(client):
    r = crear_tarea_propia(client, hora=None)
    assert r.status_code == 422
    assert error_code(r) == 1005


def test_el_alumno_no_crea_en_horario_escolar(client):
    assert crear_tarea_propia(client, hora="10:00").status_code == 400


def test_el_alumno_sin_permiso_no_crea_tareas(client, engine):
    with engine.begin() as conn:
        conn.execute(text("UPDATE Student SET stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'"))
    assert crear_tarea_propia(client).status_code == 403


def test_el_alumno_no_elimina_tareas_de_otros(client, count):
    tarea = crear_tarea_individual(client, "madre", "17:00").json()["task_id"]
    r = client.delete(f"/student-tasks/me/{tarea}", params={"task_date": LUNES}, headers=as_user("pablo"))
    assert r.status_code == 404
    assert count("stud_task WHERE task_id_fk = :t", t=tarea) == 1


def test_un_adulto_no_usa_las_rutas_del_alumno(client):
    assert crear_tarea_propia(client, usuario="madre").status_code == 403


# ------------------------------------------------------------------ clases

def test_admin_crea_edita_y_borra_una_clase(client, count):
    cabecera = as_user("admin")
    assert client.post("/classes", json={"class_name": "3C"}, headers=cabecera).status_code == 201
    assert client.post("/classes", json={"class_name": "3C"}, headers=cabecera).status_code == 409
    assert client.put("/classes/3C", json={"class_name": "3D"}, headers=cabecera).status_code == 200
    assert count("Class WHERE class_name = '3D'") == 1
    assert client.put("/classes/3D", json={"class_name": "1A"}, headers=cabecera).status_code == 409
    assert client.delete("/classes/3D", headers=cabecera).status_code == 200
    assert count("Class WHERE class_name = '3D'") == 0


def test_hora_recreo_opcional_se_guarda_y_se_devuelve_en_la_agenda(client):
    cabecera = as_user("admin")
    creada = client.post("/classes", json={"class_name": "3C"}, headers=cabecera)
    assert creada.status_code == 201
    assert creada.json()["class_break_time"] is None

    actualizada = client.put(
        "/classes/3C",
        json={"class_name": "3C", "class_break_time": "10:30"},
        headers=cabecera,
    )
    assert actualizada.status_code == 200
    assert actualizada.json()["class_break_time"] == "10:30:00"
    assert client.get("/classes/3C", headers=cabecera).json()["class_break_time"] == "10:30:00"

    # Un formulario antiguo que solo renombra no debe borrar el horario.
    renombrada = client.put(
        "/classes/3C", json={"class_name": "3D"}, headers=cabecera
    )
    assert renombrada.json()["class_break_time"] == "10:30:00"
    clases = client.get("/classes", headers=cabecera).json()["classes"]
    clase = next(item for item in clases if item["class_name"] == "3D")
    assert clase["class_break_time"] == "10:30:00"
    limpiada = client.put(
        "/classes/3D",
        json={"class_name": "3D", "class_break_time": None},
        headers=cabecera,
    )
    assert limpiada.json()["class_break_time"] is None

    # El alumno recibe el recreo de su clase incluso en una agenda sin tareas.
    client.put(
        "/classes/1A",
        json={"class_name": "1A", "class_break_time": "11:15"},
        headers=cabecera,
    )
    agenda = client.get(
        "/student-tasks/me", params={"task_date": str(LUNES)}, headers=as_user("pablo")
    )
    assert agenda.status_code == 200
    assert agenda.json()["class_name"] == "1A"
    assert agenda.json()["class_break_time"] == "11:15:00"


def test_solo_el_admin_gestiona_las_clases(client):
    cabecera = as_user("lucia")
    assert client.post("/classes", json={"class_name": "X"}, headers=cabecera).status_code == 403
    assert client.put("/classes/1A", json={"class_name": "X"}, headers=cabecera).status_code == 403
    assert client.delete("/classes/1A", headers=cabecera).status_code == 403


def test_renombrar_una_clase_conserva_alumnos_y_tareas(client, count):
    assert crear_tarea_de_clase(client).status_code == 201
    assert client.put("/classes/1A", json={"class_name": "1Z"}, headers=as_user("admin")).status_code == 200
    assert count("stud_task WHERE class_name_fk = '1Z'") == 1
    assert count("class_stud WHERE class_name_fk = '1Z'") == 1


def test_borrar_una_clase_borra_sus_tareas_y_no_los_alumnos(client, count):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    assert client.delete("/classes/1A", headers=as_user("admin")).status_code == 200
    assert count("stud_task WHERE task_id_fk = :t", t=tarea) == 0
    assert count("Tasks WHERE task_id = :t", t=tarea) == 0
    assert count("Student WHERE stud_usr = 'pablo'") == 1


def test_el_personal_consulta_solo_sus_clases(client):
    r = client.get("/classes", headers=as_user("lucia"))
    assert [c["class_name"] for c in r.json()["classes"]] == ["1A"]
    assert client.get("/classes/1A", headers=as_user("lucia")).status_code == 200
    assert client.get("/classes/2B", headers=as_user("lucia")).status_code == 403
    assert client.get("/classes", headers=as_user("madre")).status_code == 403


def test_admin_inscribe_y_retira_alumnos_de_una_clase(client, count):
    alta = client.post("/classes/2B/students/ana", headers=as_user("admin"))
    assert alta.status_code == 201
    assert count("class_stud WHERE stud_usr_fk = 'ana' AND class_name_fk = '2B'") == 1

    baja = client.delete("/classes/2B/students/ana", headers=as_user("admin"))
    assert baja.status_code == 200
    assert count("class_stud WHERE stud_usr_fk = 'ana'") == 0


def test_un_alumno_nuevo_recibe_las_tareas_de_su_clase(client, count):
    crear_tarea_de_clase(client)
    r = client.post("/classes/1A/students/ana", headers=as_user("lucia"))
    assert r.json()["class_tasks_assigned"] == 1
    assert count("stud_task WHERE stud_usr_fk = 'ana'") == 1


def test_sacar_a_un_alumno_quita_solo_las_tareas_de_clase(client, count):
    crear_tarea_de_clase(client)
    crear_tarea_individual(client, "lucia", "11:00")
    assert client.delete("/classes/1A/students/pablo", headers=as_user("lucia")).status_code == 200
    assert count("stud_task WHERE stud_usr_fk = 'pablo' AND class_name_fk IS NOT NULL") == 0
    assert count("stud_task WHERE stud_usr_fk = 'pablo' AND class_name_fk IS NULL") == 1


# --------------------------------------------------------- tareas de clase

def test_el_personal_consulta_las_tareas_de_su_clase(client):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    r = client.get("/classes/1A/tasks", headers=as_user("lucia"))
    assert r.status_code == 200
    assert (r.json()["tasks"][0]["task_id"], r.json()["tasks"][0]["students"]) == (tarea, ["pablo"])


def test_el_personal_modifica_una_tarea_de_clase(client, count):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    body = {"task_title": "Nuevo", "task_date": "2026-11-17", "task_start_hour": "11:00", "task_duration": 20}
    r = client.put(f"/classes/1A/tasks/{tarea}", json=body, headers=as_user("lucia"))
    assert r.status_code == 200
    assert r.json()["task_title"] == "Nuevo"
    assert count("stud_task WHERE task_id_fk = :t", t=tarea) == 1
    assert count("stud_task WHERE task_id_fk = :t AND task_date = '2026-11-17'", t=tarea) == 1


def test_una_tarea_de_clase_no_se_mueve_fuera_del_horario(client):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    body = {"task_title": "Nuevo", "task_date": LUNES, "task_start_hour": "17:00", "task_duration": 20}
    assert client.put(f"/classes/1A/tasks/{tarea}", json=body, headers=as_user("lucia")).status_code == 400


def test_el_personal_elimina_una_tarea_de_clase(client, count):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    assert client.delete(f"/classes/1A/tasks/{tarea}", headers=as_user("lucia")).status_code == 200
    assert count("stud_task WHERE task_id_fk = :t", t=tarea) == 0
    assert count("Tasks WHERE task_id = :t", t=tarea) == 0


def test_personal_de_otra_clase_no_gestiona_sus_tareas(client):
    tarea = crear_tarea_de_clase(client).json()["task_id"]
    assert crear_tarea_de_clase(client, usuario="pedro").status_code == 403
    assert client.get("/classes/1A/tasks", headers=as_user("pedro")).status_code == 403
    assert client.delete(f"/classes/1A/tasks/{tarea}", headers=as_user("pedro")).status_code == 403


# --------------------------------------------------------- foto de perfil

def test_admin_establece_un_png_en_el_perfil_comun(client):
    upload = subir_foto(client, "admin", PNG, alt_text="Retrato de Pablo")
    assert upload.status_code == 200
    assert upload.json()["alt_text"] == "Retrato de Pablo"
    foto = client.get("/users/student/pablo/avatar-image", headers=as_user("pablo"))
    assert foto.headers["content-type"] == "image/png"
    assert foto.headers["x-alt-text"] == "Retrato%20de%20Pablo"
    assert foto.content == PNG


def test_admin_establece_un_jpeg_como_foto_de_perfil(client):
    assert subir_foto(client, "admin", JPEG).status_code == 200
    foto = client.get("/users/me/avatar", headers=as_user("pablo"))
    assert foto.headers["content-type"] == "image/jpeg"


def test_admin_establece_fotos_en_cualquier_rol(client):
    for rol, username in [("admin", "admin"), ("staff", "lucia"), ("parent", "madre"), ("student", "pablo")]:
        respuesta = subir_foto(
            client, "admin", WEBP, rol_destino=rol, username_destino=username
        )
        assert respuesta.status_code == 200
        assert respuesta.json()["avatar_url"] == f"/users/{rol}/{username}/avatar-image"
        foto = client.get(
            f"/users/{rol}/{username}/avatar-image", headers=as_user("admin")
        )
        assert foto.headers["content-type"] == "image/webp"


def test_cambiar_la_foto_no_acumula_imagenes(client, count):
    imagenes_iniciales = count("Avatar")
    subir_foto(client, "admin", JPEG)
    subir_foto(client, "admin", WEBP)
    assert count("Avatar") == imagenes_iniciales


def test_alumno_tiene_foto_predeterminada_al_crearse(client, count):
    r = client.get("/users/me/avatar", headers=as_user("pablo"))
    assert r.headers["content-type"].startswith("image/svg+xml")
    assert count("users WHERE username = 'pablo' AND avatar_id_fk IS NOT NULL") == 1


def test_todas_las_especializaciones_heredan_foto_predeterminada(client, count):
    for rol, username in [("admin", "admin"), ("staff", "lucia"), ("parent", "madre"), ("student", "pablo")]:
        foto = client.get(
            "/users/me/avatar", headers=as_user(username)
        )
        assert foto.status_code == 200
        assert foto.headers["content-type"].startswith("image/svg+xml")
        assert count("users WHERE username = :u AND avatar_id_fk IS NOT NULL", u=username) == 1


def test_se_rechazan_ficheros_invalidos_o_demasiado_grandes(client):
    assert subir_foto(client, "admin", b"hola").status_code == 422
    assert subir_foto(
        client, "admin", b"\xff\xd8\xff" + b"0" * (5 * 1024 * 1024 + 1)
    ).status_code == 413


def test_solo_el_admin_cambia_la_foto_de_perfil(client):
    assert subir_foto(client, "admin", JPEG).status_code == 200
    for usuario in ["pablo", "lucia", "madre"]:
        assert subir_foto(client, usuario, JPEG).status_code == 403


def test_un_usuario_puede_cambiar_su_foto_propia(client):
    for usuario in ["admin", "lucia", "madre", "pablo"]:
        assert subir_foto(client, usuario, JPEG, propia=True).status_code == 200
        foto = client.get("/users/me/avatar", headers=as_user(usuario))
        assert foto.headers["content-type"] == "image/jpeg"


def test_alumno_ve_companeros_tutor_y_profesor_de_su_clase(client, engine):
    client.post(
        "/users",
        json={"username": "compa", "full_name": "Compañera", "password": "1234", "role": "student", **AJUSTES_ALUMNO},
        headers=as_user("admin"),
    )
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO class_stud VALUES ('1A', 'compa')"))

    for rol, username in [("student", "compa"), ("parent", "madre"), ("staff", "lucia")]:
        assert client.get(
            f"/users/{rol}/{username}/avatar-image", headers=as_user("pablo")
        ).status_code == 200
    for rol, username in [("student", "ana"), ("parent", "otra_madre"), ("staff", "pedro")]:
        assert client.get(
            f"/users/{rol}/{username}/avatar-image", headers=as_user("pablo")
        ).status_code == 403


def test_tutor_ve_su_alumno_y_al_profesor_a_cargo(client):
    assert client.get("/users/student/pablo/avatar-image", headers=as_user("madre")).status_code == 200
    assert client.get("/users/staff/lucia/avatar-image", headers=as_user("madre")).status_code == 200
    assert client.get("/users/staff/pedro/avatar-image", headers=as_user("madre")).status_code == 403
    assert client.get("/users/student/ana/avatar-image", headers=as_user("madre")).status_code == 403
    assert client.get("/users/student/pablo/avatar-image", headers=as_user("otra_madre")).status_code == 403


def test_profesor_ve_solo_alumnado_de_sus_clases(client):
    assert client.get("/users/student/pablo/avatar-image", headers=as_user("lucia")).status_code == 200
    assert client.get("/users/student/ana/avatar-image", headers=as_user("lucia")).status_code == 403
    assert client.get("/users/student/pablo/avatar-image", headers=as_user("pedro")).status_code == 403


def test_admin_ve_todos_y_el_login_visual_solo_expone_alumnado_matriculado(client):
    for rol, username in [("admin", "admin"), ("staff", "lucia"), ("parent", "madre"), ("student", "pablo")]:
        assert client.get(f"/users/{rol}/{username}/avatar-image", headers=as_user("admin")).status_code == 200
    assert client.get("/users/student/pablo/avatar-image").status_code == 200
    assert client.get("/users/student/ana/avatar-image").status_code == 403
    assert client.get("/users/staff/lucia/avatar-image").status_code == 403
    assert client.get("/users/admin/admin/avatar-image").status_code == 403
