"""Pruebas de aceptación del formato fijo de contraseña del alumnado."""
import base64

import pytest
from sqlalchemy import text

from conftest import as_user, error_code, pwd_context

# PNG 1x1 válido para comprobar el modo gráfico con un único ID repetido.
PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)

AJUSTES_ALUMNO = {
    "stud_access_main_col": "#ffffff",
    "stud_access_sec_col": "#000000",
    "stud_access_ntasks_visible": 5,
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


@pytest.mark.parametrize("password", ["123", "12345", "12a4", "１２３４"])
def test_crear_alumno_rechaza_contrasenas_que_no_son_cuatro_digitos_ascii(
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


@pytest.mark.parametrize("password", ["123", "12345", "12a4", "１２３４"])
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
