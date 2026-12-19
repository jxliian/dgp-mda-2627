"""Ajustes del aviso «tu tarea empieza pronto» (SCRUM-740).

- stud_access_notifications: aviso ON/OFF (por defecto true).
- stud_access_notice_minutes: minutos de antelación (de 1 a 30, por defecto 5).

Se guardan con la edición de usuario (PUT /users/student/{u}). El aviso lo calcula
la app con la hora de inicio de la agenda.
"""
import pytest

from conftest import as_user, error_code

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


def cambiar(client, actor="admin", alumno="pablo", **campos):
    return client.put(f"/users/student/{alumno}", headers=as_user(actor), json=campos)


def ajustes(client, alumno="pablo"):
    ficha = client.get(f"/users/student/{alumno}", headers=as_user("admin")).json()
    return ficha["stud_access_notifications"], ficha["stud_access_notice_minutes"]


def test_por_defecto_aviso_activado_y_cinco_minutos(client):
    me = client.get("/users/me", headers=as_user("pablo"))
    assert me.status_code == 200
    assert me.json()["stud_access_notifications"] is True
    assert me.json()["stud_access_notice_minutes"] == 5
    assert ajustes(client) == (True, 5)

    listado = client.get("/users", params={"role": "student"}, headers=as_user("admin")).json()
    pablo = next(u for u in listado["users"] if u["username"] == "pablo")
    assert (pablo["stud_access_notifications"], pablo["stud_access_notice_minutes"]) == (True, 5)


def test_admin_cambia_los_ajustes_del_aviso(client):
    response = cambiar(client, stud_access_notifications=False, stud_access_notice_minutes=10)
    assert response.status_code == 200
    assert ajustes(client) == (False, 10)
    # El alumno los ve en su perfil.
    me = client.get("/users/me", headers=as_user("pablo")).json()
    assert (me["stud_access_notifications"], me["stud_access_notice_minutes"]) == (False, 10)
    # Los demás alumnos no cambian.
    assert ajustes(client, "ana") == (True, 5)


def test_admin_cambia_el_aviso_junto_con_otros_ajustes(client):
    response = cambiar(client, stud_access_fontsize=22, stud_access_notice_minutes=2)
    assert response.status_code == 200
    ficha = client.get("/users/student/pablo", headers=as_user("admin")).json()
    assert (ficha["stud_access_fontsize"], ficha["stud_access_notice_minutes"]) == (22, 2)


@pytest.mark.parametrize("actor", ["madre", "lucia"])
def test_tutor_y_personal_cambian_ajustes_de_un_alumno_asociado(client, actor):
    response = cambiar(
        client,
        actor=actor,
        stud_access_predefined_tasks=True,
        stud_access_fontsize=22,
    )
    assert response.status_code == 200
    ficha = client.get("/users/student/pablo", headers=as_user("admin")).json()
    assert ficha["stud_access_predefined_tasks"] is True
    assert ficha["stud_access_fontsize"] == 22


@pytest.mark.parametrize("campo", ["full_name", "password"])
def test_tutor_y_personal_no_cambian_datos_de_cuenta_del_alumno(client, campo):
    for actor in ("madre", "lucia"):
        value = "1234" if campo == "password" else "Otro valor"
        response = cambiar(client, actor=actor, **{campo: value})
        assert response.status_code == 403


@pytest.mark.parametrize("campo,valor", [("stud_access_notifications", False), ("stud_access_notice_minutes", 2)])
def test_el_alumno_no_puede_cambiar_sus_ajustes_de_aviso(client, campo, valor):
    response = cambiar(client, actor="pablo", **{campo: valor})
    assert response.status_code == 403
    assert ajustes(client) == (True, 5)


def test_el_alumno_sigue_pudiendo_cambiar_sus_ajustes_visuales(client):
    assert cambiar(client, actor="pablo", stud_access_fontsize=20).status_code == 200


@pytest.mark.parametrize("actor", ["pedro", "otra_madre", "ana"])
def test_otros_usuarios_no_cambian_los_ajustes_de_aviso(client, actor):
    response = cambiar(client, actor=actor, stud_access_notice_minutes=10)
    assert response.status_code == 403
    assert ajustes(client) == (True, 5)


@pytest.mark.parametrize("minutos", [1, 30])
def test_acepta_los_limites_de_minutos(client, minutos):
    assert cambiar(client, stud_access_notice_minutes=minutos).status_code == 200
    assert ajustes(client) == (True, minutos)


@pytest.mark.parametrize("minutos", [0, 31, -5, True, "5", 2.5, None])
def test_rechaza_minutos_no_validos(client, minutos):
    response = cambiar(client, stud_access_notice_minutes=minutos)
    assert response.status_code in (400, 422)
    if response.status_code == 422:
        assert error_code(response) == 1005
    assert ajustes(client) == (True, 5)


@pytest.mark.parametrize("valor", ["true", 1, None])
def test_rechaza_on_off_no_booleano(client, valor):
    response = cambiar(client, stud_access_notifications=valor)
    assert response.status_code in (400, 422)
    assert ajustes(client) == (True, 5)


def test_crear_alumno_sin_los_campos_usa_los_valores_por_defecto(client):
    # Así crea alumnos la app actual: no envía los campos nuevos.
    response = client.post(
        "/users",
        headers=as_user("admin"),
        json={"username": "sin_campos", "full_name": "Alumno", "password": "1234", "role": "student", **AJUSTES_ALUMNO},
    )
    assert response.status_code == 200
    assert ajustes(client, "sin_campos") == (True, 5)


def test_crear_alumno_con_los_campos(client):
    response = client.post(
        "/users",
        headers=as_user("admin"),
        json={
            "username": "con_campos", "full_name": "Alumno", "password": "1234", "role": "student",
            **AJUSTES_ALUMNO, "stud_access_notifications": False, "stud_access_notice_minutes": 15,
        },
    )
    assert response.status_code == 200
    assert ajustes(client, "con_campos") == (False, 15)


def test_crear_alumno_con_minutos_fuera_de_rango_falla(client, count):
    response = client.post(
        "/users",
        headers=as_user("admin"),
        json={
            "username": "mal", "full_name": "Alumno", "password": "1234", "role": "student",
            **AJUSTES_ALUMNO, "stud_access_notice_minutes": 0,
        },
    )
    assert response.status_code == 422
    assert count("users WHERE username = :u", u="mal") == 0


def test_los_ajustes_se_conservan_al_renombrar(client):
    assert cambiar(client, stud_access_notifications=False, stud_access_notice_minutes=7).status_code == 200
    assert cambiar(client, username="pablo_nuevo").status_code == 200
    assert ajustes(client, "pablo_nuevo") == (False, 7)
