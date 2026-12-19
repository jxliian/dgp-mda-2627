"""Pruebas de aceptación del formato y la longitud de la contraseña del alumnado."""
import base64

import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from conftest import as_user, error_code, pwd_context

# PNG 1x1 válido para comprobar el modo gráfico con un único ID repetido.
PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)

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
}


def crear_alumno(client, username, password, image_mode=False):
    return client.post(
        "/users",
        headers=as_user("admin"),
        json={
            "username": username,
            "full_name": "Alumno de prueba",
            "password": password,
            "role": "student",
            **AJUSTES_ALUMNO,
            "stud_access_img_pwd": image_mode,
        },
    )


def subir_imagen(client):
    return client.post(
        "/auth/password-images",
        headers=as_user("admin"),
        files={"file": ("imagen.png", PNG_1X1, "image/png")},
    )


def iniciar_sesion(client, username, password):
    return client.post(
        "/auth/login",
        json={"username": username, "password": password, "role": "student"},
    )


def comprobar_hash(engine, username, password):
    with engine.connect() as conn:
        stored = conn.execute(
            text("SELECT password FROM users WHERE username = :username"),
            {"username": username},
        ).scalar_one()
    assert stored != password
    assert pwd_context.verify(password, stored)


def test_crear_alumno_con_contrasena_texto_de_cuatro_digitos(client, engine):
    response = crear_alumno(client, "alumno_texto", "0077")
    assert response.status_code == 200
    comprobar_hash(engine, "alumno_texto", "0077")
    assert iniciar_sesion(client, "alumno_texto", "0077").status_code == 200


@pytest.mark.parametrize("password", ["", "12345", "12a4", "１２３４", "a", " "])
def test_crear_alumno_rechaza_contrasenas_que_no_son_de_uno_a_cuatro_digitos_ascii(
    client, count, password
):
    response = crear_alumno(client, "alumno_invalido", password)
    assert response.status_code == 422
    assert error_code(response) == 1005
    assert count("users WHERE username = 'alumno_invalido'") == 0


def test_crear_alumno_con_imagen_repetida_en_los_cuatro_digitos(client, engine):
    with engine.begin() as conn:
        conn.execute(text("TRUNCATE passwords RESTART IDENTITY CASCADE"))
    uploaded = subir_imagen(client)
    assert uploaded.status_code == 201
    image_id = uploaded.json()["pwd_id"]
    password = str(image_id) * 4

    created = crear_alumno(client, "alumno_imagen", password, image_mode=True)
    assert created.status_code == 200
    comprobar_hash(engine, "alumno_imagen", password)
    assert iniciar_sesion(client, "alumno_imagen", password).status_code == 200


def test_cambiar_contrasena_texto_de_alumno_y_autenticarla(client, engine):
    response = client.put(
        "/users/student/pablo",
        headers=as_user("admin"),
        json={"password": "0909"},
    )
    assert response.status_code == 200
    comprobar_hash(engine, "pablo", "0909")
    assert iniciar_sesion(client, "pablo", "0909").status_code == 200


@pytest.mark.parametrize("password", ["", "12345", "12a4", "１２３４", "a", " "])
def test_cambiar_contrasena_alumno_rechaza_formato_invalido(client, password):
    response = client.put(
        "/users/student/pablo",
        headers=as_user("admin"),
        json={"password": password},
    )
    assert response.status_code == 422
    assert error_code(response) == 1005


def test_cambiar_modo_grafico_acepta_id_repetido_y_login(client, engine):
    with engine.begin() as conn:
        conn.execute(text("TRUNCATE passwords RESTART IDENTITY CASCADE"))
    uploaded = subir_imagen(client)
    assert uploaded.status_code == 201
    password = str(uploaded.json()["pwd_id"]) * 4

    response = client.put(
        "/users/student/pablo",
        headers=as_user("admin"),
        json={"stud_access_img_pwd": True, "password": password},
    )
    assert response.status_code == 200
    comprobar_hash(engine, "pablo", password)
    assert iniciar_sesion(client, "pablo", password).status_code == 200


def test_login_rechaza_contrasena_legacy_de_alumno_que_no_cumple_formato(client, engine):
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE users SET password = :password WHERE username = 'pablo'"),
            {"password": pwd_context.hash("clave")},
        )
    response = iniciar_sesion(client, "pablo", "clave")
    assert response.status_code == 401
    assert error_code(response) == 1001


# --- Longitud adaptable: de 1 a 4 símbolos ------------------------------------


def longitud_guardada(engine, username):
    with engine.connect() as conn:
        return conn.execute(
            text("SELECT stud_pwd_len FROM Student WHERE stud_usr = :username"),
            {"username": username},
        ).scalar_one()


def longitud_publicada(client, username, role="student"):
    response = client.get("/auth/login-mode", params={"username": username, "role": role})
    assert response.status_code == 200
    return response.json()["stud_pwd_len"]


def cambiar(client, username="pablo", actor="admin", **campos):
    return client.put(f"/users/student/{username}", headers=as_user(actor), json=campos)


@pytest.mark.parametrize("password", ["7", "07", "000", "1234"])
def test_crear_alumno_guarda_la_longitud_y_permite_entrar(client, engine, password):
    assert crear_alumno(client, "alumno_nuevo", password).status_code == 200
    comprobar_hash(engine, "alumno_nuevo", password)
    assert longitud_guardada(engine, "alumno_nuevo") == len(password)
    assert longitud_publicada(client, "alumno_nuevo") == len(password)
    with engine.connect() as conn:
        # Un cliente antiguo que omite el ajuste conserva la portada actual.
        assert conn.execute(
            text("SELECT stud_access_mainpage_tasks FROM Student WHERE stud_usr = :u"),
            {"u": "alumno_nuevo"},
        ).scalar_one() is True
    assert iniciar_sesion(client, "alumno_nuevo", password).status_code == 200


def test_alumno_existente_conserva_cuatro_por_defecto(client):
    assert longitud_publicada(client, "pablo") == 4
    assert iniciar_sesion(client, "pablo", "1234").status_code == 200


def test_cambiar_la_longitud_varias_veces_invalida_la_contrasena_anterior(client, engine):
    anterior = "1234"
    for nueva in ("3", "07", "999", "4321"):
        assert cambiar(client, password=nueva).status_code == 200
        assert longitud_guardada(engine, "pablo") == len(nueva)
        assert longitud_publicada(client, "pablo") == len(nueva)
        assert iniciar_sesion(client, "pablo", anterior).status_code == 401
        assert iniciar_sesion(client, "pablo", nueva).status_code == 200
        anterior = nueva


@pytest.mark.parametrize("intento", ["1", "123", "1212", "21"])
def test_no_se_entra_con_una_contrasena_parecida(client, intento):
    assert cambiar(client, password="12").status_code == 200
    response = iniciar_sesion(client, "pablo", intento)
    assert response.status_code == 401
    assert error_code(response) == 1001


def test_cambiar_otros_ajustes_no_cambia_la_longitud(client):
    assert cambiar(client, password="12").status_code == 200
    assert cambiar(client, stud_access_fontsize=24).status_code == 200
    assert longitud_publicada(client, "pablo") == 2
    assert iniciar_sesion(client, "pablo", "12").status_code == 200


def test_cambiar_la_longitud_solo_afecta_a_ese_alumno(client):
    assert cambiar(client, password="12").status_code == 200
    assert longitud_publicada(client, "ana") == 4


def test_cambiar_usuario_y_contrasena_a_la_vez(client):
    assert cambiar(client, username="pablo", password="5").status_code == 200
    response = client.put(
        "/users/student/pablo",
        headers=as_user("admin"),
        json={"username": "pablo_nuevo", "password": "123"},
    )
    assert response.status_code == 200
    assert longitud_publicada(client, "pablo_nuevo") == 3
    assert iniciar_sesion(client, "pablo_nuevo", "123").status_code == 200


def test_una_contrasena_rechazada_no_cambia_la_longitud(client):
    assert cambiar(client, password="12345").status_code == 422
    assert longitud_publicada(client, "pablo") == 4
    assert iniciar_sesion(client, "pablo", "1234").status_code == 200


@pytest.mark.parametrize("longitud", [1, 2, 3, 4])
def test_contrasena_de_imagenes_de_cada_longitud(client, engine, longitud):
    with engine.begin() as conn:
        conn.execute(text("TRUNCATE passwords RESTART IDENTITY CASCADE"))
    uploaded = subir_imagen(client)
    assert uploaded.status_code == 201
    image_id = uploaded.json()["pwd_id"]
    password = str(image_id) * longitud
    assert cambiar(client, stud_access_img_pwd=True, password=password).status_code == 200
    assert longitud_publicada(client, "pablo") == longitud
    assert iniciar_sesion(client, "pablo", password).status_code == 200


@pytest.mark.parametrize("actor", ["pablo", "lucia", "madre"])
def test_solo_el_administrador_cambia_la_longitud(client, actor):
    response = cambiar(client, actor=actor, password="12")
    assert response.status_code == 403
    assert longitud_publicada(client, "pablo") == 4


def test_la_longitud_no_se_puede_enviar_aparte(client):
    assert cambiar(client, stud_pwd_len=2).status_code == 422
    assert longitud_publicada(client, "pablo") == 4


@pytest.mark.parametrize("username,role", [("no_existe", "student"), ("lucia", "staff"), ("admin", "admin")])
def test_login_mode_de_otras_cuentas_da_los_valores_por_defecto(client, username, role):
    assert longitud_publicada(client, username, role) == 4


@pytest.mark.parametrize("longitud", [0, 5])
def test_la_base_de_datos_rechaza_longitudes_fuera_de_rango(engine, longitud):
    with pytest.raises(IntegrityError):
        with engine.begin() as conn:
            conn.execute(
                text("UPDATE Student SET stud_pwd_len = :n WHERE stud_usr = 'pablo'"),
                {"n": longitud},
            )


# --- Pictogramas visibles a la vez en el teclado gráfico (1 a 10) -------------


def visibles_publicados(client, username, role="student"):
    response = client.get("/auth/login-mode", params={"username": username, "role": role})
    assert response.status_code == 200
    return response.json()["stud_access_npwd_imgs_visible"]


def test_pictogramas_visibles_por_defecto_en_login_mode_y_perfiles(client):
    assert visibles_publicados(client, "pablo") == 10

    me = client.get("/users/me", headers=as_user("pablo"))
    assert me.status_code == 200
    assert me.json()["stud_access_npwd_imgs_visible"] == 10

    by_admin = client.get("/users/student/pablo", headers=as_user("admin"))
    assert by_admin.status_code == 200
    assert by_admin.json()["stud_access_npwd_imgs_visible"] == 10

    listed = client.get("/users", params={"role": "student"}, headers=as_user("admin"))
    assert listed.status_code == 200
    pablo = next(u for u in listed.json()["users"] if u["username"] == "pablo")
    assert pablo["stud_access_npwd_imgs_visible"] == 10


def test_crear_alumno_sin_pictogramas_visibles_usa_diez_por_defecto(client):
    assert crear_alumno(client, "alumno_defecto", "1234").status_code == 200
    assert visibles_publicados(client, "alumno_defecto") == 10
    detail = client.get("/users/student/alumno_defecto", headers=as_user("admin"))
    assert detail.status_code == 200
    assert detail.json()["stud_access_npwd_imgs_visible"] == 10


@pytest.mark.parametrize("cantidad", [1, 4, 10])
def test_crear_alumno_con_pictogramas_visibles_validos(client, cantidad):
    response = client.post(
        "/users",
        headers=as_user("admin"),
        json={
            "username": f"alumno_vis_{cantidad}",
            "full_name": "Alumno de prueba",
            "password": "1234",
            "role": "student",
            **AJUSTES_ALUMNO,
            "stud_access_img_pwd": False,
            "stud_access_npwd_imgs_visible": cantidad,
        },
    )
    assert response.status_code == 200
    assert visibles_publicados(client, f"alumno_vis_{cantidad}") == cantidad
    detail = client.get(f"/users/student/alumno_vis_{cantidad}", headers=as_user("admin"))
    assert detail.status_code == 200
    assert detail.json()["stud_access_npwd_imgs_visible"] == cantidad


@pytest.mark.parametrize("valor_invalido", [0, -1, 11, True, 3.5, "4"])
def test_rechaza_pictogramas_visibles_invalidos_en_creacion_y_edicion(client, valor_invalido):
    created = client.post(
        "/users",
        headers=as_user("admin"),
        json={
            "username": "alumno_vis_invalido",
            "full_name": "Alumno de prueba",
            "password": "1234",
            "role": "student",
            **AJUSTES_ALUMNO,
            "stud_access_img_pwd": False,
            "stud_access_npwd_imgs_visible": valor_invalido,
        },
    )
    assert created.status_code == 422
    assert error_code(created) == 1005

    updated = cambiar(client, stud_access_npwd_imgs_visible=valor_invalido)
    assert updated.status_code == 422
    assert error_code(updated) == 1005
    assert visibles_publicados(client, "pablo") == 10


def test_alumno_con_permiso_de_perfil_puede_cambiar_sus_pictogramas_visibles(client):
    response = cambiar(client, username="pablo", actor="pablo", stud_access_npwd_imgs_visible=3)
    assert response.status_code == 200
    assert visibles_publicados(client, "pablo") == 3
    assert visibles_publicados(client, "ana") == 10
    assert longitud_publicada(client, "pablo") == 4

    # La sesión sigue activa y /users/me refleja el cambio.
    me = client.get("/users/me", headers=as_user("pablo"))
    assert me.status_code == 200
    assert me.json()["stud_access_npwd_imgs_visible"] == 3


def test_alumno_sin_permiso_de_perfil_no_puede_cambiar_pictogramas_visibles(client):
    assert cambiar(client, username="pablo", actor="admin", stud_access_profile_mod=False).status_code == 200

    denied = cambiar(client, username="pablo", actor="pablo", stud_access_npwd_imgs_visible=4)
    assert denied.status_code == 403
    assert visibles_publicados(client, "pablo") == 10

    # El administrador sí puede cambiarlo aunque el alumno no tenga permiso de edición.
    allowed = cambiar(client, username="pablo", actor="admin", stud_access_npwd_imgs_visible=4)
    assert allowed.status_code == 200
    assert visibles_publicados(client, "pablo") == 4


@pytest.mark.parametrize("actor", ["lucia", "madre"])
def test_tutor_y_personal_pueden_cambiar_pictogramas_visibles_de_alumno_asociado(client, actor):
    allowed = cambiar(client, username="pablo", actor=actor, stud_access_npwd_imgs_visible=5)
    assert allowed.status_code == 200
    assert visibles_publicados(client, "pablo") == 5


@pytest.mark.parametrize("actor", ["lucia", "madre"])
def test_tutor_y_personal_no_pueden_cambiar_pictogramas_visibles_de_alumno_no_asociado(
    client, actor
):
    assert crear_alumno(client, "alumno_no_asociado", "1234").status_code == 200

    denied = cambiar(
        client,
        username="alumno_no_asociado",
        actor=actor,
        stud_access_npwd_imgs_visible=5,
    )
    assert denied.status_code == 403
    assert visibles_publicados(client, "alumno_no_asociado") == 10


def test_un_alumno_no_puede_cambiar_pictogramas_visibles_de_otro_alumno(client):
    denied = cambiar(client, username="pablo", actor="ana", stud_access_npwd_imgs_visible=5)
    assert denied.status_code == 403
    assert visibles_publicados(client, "pablo") == 10

def test_pictogramas_visibles_se_conservan_al_renombrar_usuario(client):
    assert cambiar(client, username="pablo", actor="pablo", stud_access_npwd_imgs_visible=6).status_code == 200
    renamed = client.put(
        "/users/student/pablo",
        headers=as_user("admin"),
        json={"username": "pablo_renombrado"},
    )
    assert renamed.status_code == 200
    assert visibles_publicados(client, "pablo_renombrado") == 6


@pytest.mark.parametrize("username,role", [("no_existe", "student"), ("lucia", "staff"), ("admin", "admin")])
def test_login_mode_pictogramas_visibles_da_diez_por_defecto_para_otras_cuentas(client, username, role):
    assert visibles_publicados(client, username, role) == 10


@pytest.mark.parametrize("cantidad", [0, 11])
def test_la_base_de_datos_rechaza_pictogramas_visibles_fuera_de_rango(engine, cantidad):
    with pytest.raises(IntegrityError):
        with engine.begin() as conn:
            conn.execute(
                text("UPDATE Student SET stud_access_npwd_imgs_visible = :n WHERE stud_usr = 'pablo'"),
                {"n": cantidad},
            )

