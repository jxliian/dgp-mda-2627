"""Pruebas de aceptación de las contraseñas gráficas (SCRUM-707 a 710)."""
import base64

import pytest
from sqlalchemy import text

from conftest import as_user, error_code, pwd_context


# PNG 1x1 válido. En los casos de tamaño límite se inserta relleno antes del IEND.
PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)


def upload(client, image=PNG_1X1, user="admin", alt_text=None):
    return client.post(
        "/auth/password-images",
        headers=as_user(user),
        files={"file": ("pictograma.png", image, "image/png")},
        data={"alt_text": alt_text} if alt_text is not None else None,
    )


def reset_catalog(engine):
    with engine.begin() as conn:
        conn.execute(text("TRUNCATE passwords RESTART IDENTITY CASCADE"))


def test_admin_subir_png_jpg_y_webp_de_hasta_5mb(client, engine):
    reset_catalog(engine)
    png = upload(client)
    assert png.status_code == 201

    jpeg = upload(client, b"\xff\xd8\xff" + b"jpeg" + b"\xff\xd9")
    assert jpeg.status_code == 201

    webp = upload(client, b"RIFF" + (12).to_bytes(4, "little") + b"WEBPVP8 " + b"data")
    assert webp.status_code == 201

    # El validador reconoce cabecera y pie PNG; el relleno queda dentro del límite.
    exact_limit = PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024 - len(PNG_1X1)) + PNG_1X1[-12:]
    limit = upload(client, exact_limit)
    assert limit.status_code == 201

    with engine.connect() as conn:
        rows = [
            bytes(image)
            for image in conn.execute(
                text("SELECT pwd_bin FROM passwords ORDER BY pwd_id")
            ).scalars().all()
        ]
    assert rows == [PNG_1X1, b"\xff\xd8\xffjpeg\xff\xd9", b"RIFF" + (12).to_bytes(4, "little") + b"WEBPVP8 data", exact_limit]


def test_rechaza_archivo_no_imagen_y_archivo_mayor_de_5mb(client, engine):
    reset_catalog(engine)
    invalid = upload(client, b"esto no es una imagen")
    assert invalid.status_code == 422
    assert error_code(invalid) == 1036

    too_large = upload(client, PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024) + PNG_1X1[-12:])
    assert too_large.status_code == 413
    assert error_code(too_large) == 1037

    with engine.connect() as conn:
        assert conn.execute(text("SELECT COUNT(*) FROM passwords")).scalar_one() == 0


@pytest.mark.parametrize("user", ["lucia", "madre", "pablo"])
def test_solo_administrador_puede_anadir_modificar_y_eliminar_imagenes(client, engine, user):
    reset_catalog(engine)
    assert upload(client, user=user).status_code == 403
    image_id = upload(client).json()["pwd_id"]
    assert client.put(
        f"/auth/password-images/{image_id}",
        headers=as_user(user),
        files={"file": ("nueva.png", PNG_1X1, "image/png")},
    ).status_code == 403
    assert client.delete(f"/auth/password-images/{image_id}", headers=as_user(user)).status_code == 403


def test_el_catalogo_no_supera_10_imagenes_activas(client, engine):
    reset_catalog(engine)
    for _ in range(10):
        assert upload(client).status_code == 201

    once = upload(client)
    assert once.status_code in (400, 409, 422)
    with engine.connect() as conn:
        assert conn.execute(text("SELECT COUNT(*) FROM passwords WHERE pwd_active")).scalar_one() == 10


def test_borrar_desactiva_conserva_imagen_y_no_rompe_login_existente(client, engine):
    reset_catalog(engine)
    ids = [upload(client).json()["pwd_id"] for _ in range(4)]
    # La implementación actual representa cada imagen con un ID de un dígito.
    password = "".join(str(image_id) for image_id in ids)
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE users SET password = :password WHERE username = 'pablo'"),
            {"password": pwd_context.hash(password)},
        )
        conn.execute(text("UPDATE Student SET stud_access_img_pwd = TRUE WHERE stud_usr = 'pablo'"))

    removed = client.delete(f"/auth/password-images/{ids[0]}", headers=as_user("admin"))
    assert removed.status_code == 200
    with engine.connect() as conn:
        row = conn.execute(
            text("SELECT pwd_bin, pwd_active, alt_text FROM passwords WHERE pwd_id = :id"), {"id": ids[0]}
        ).one()
    assert bytes(row.pwd_bin) == PNG_1X1
    assert row.pwd_active is False
    assert row.alt_text == "Imagen de contraseña"

    login = client.post(
        "/auth/login", json={"username": "pablo", "password": password, "role": "student"}
    )
    assert login.status_code == 200


def test_solo_se_modifica_imagen_activa_y_el_catalogo_informa_binario_estado_e_id(client, engine):
    reset_catalog(engine)
    created = upload(client, alt_text="Pictograma de un gato").json()
    image_id = created["pwd_id"]
    assert created["alt_text"] == "Pictograma de un gato"
    response = client.get("/auth/password-images", headers=as_user("admin"))
    assert response.status_code == 200
    item = response.json()["images"][0]
    assert item == {"pwd_id": image_id, "pwd_bin": base64.b64encode(PNG_1X1).decode(), "pwd_active": True, "alt_text": "Pictograma de un gato"}

    replacement = b"\xff\xd8\xffupdated\xff\xd9"
    assert client.put(
        f"/auth/password-images/{image_id}",
        headers=as_user("admin"),
        files={"file": ("actualizada.jpg", replacement, "image/jpeg")},
        data={"alt_text": "Imagen alternativa"},
    ).status_code == 200
    with engine.connect() as conn:
        stored_image = conn.execute(
            text("SELECT pwd_bin, alt_text FROM passwords WHERE pwd_id = :id"), {"id": image_id}
        ).one()
        assert bytes(stored_image.pwd_bin) == replacement
        assert stored_image.alt_text == "Imagen alternativa"
    preserved = client.put(
        f"/auth/password-images/{image_id}",
        headers=as_user("admin"),
        files={"file": ("otra.jpg", replacement, "image/jpeg")},
    )
    assert preserved.status_code == 200
    assert preserved.json()["alt_text"] == "Imagen alternativa"
    deleted = client.delete(f"/auth/password-images/{image_id}", headers=as_user("admin"))
    assert deleted.status_code == 200
    assert deleted.json()["alt_text"] == "Imagen alternativa"
    inactive = client.put(
        f"/auth/password-images/{image_id}",
        headers=as_user("admin"),
        files={"file": ("actualizada.png", PNG_1X1, "image/png")},
    )
    assert inactive.status_code == 404


def test_consultar_catalogo_para_acceso_y_administracion(client, engine):
    reset_catalog(engine)
    image_id = upload(client).json()["pwd_id"]

    # El catálogo debe poder mostrarse antes de iniciar sesión para que el
    # alumnado pueda seleccionar las imágenes de su contraseña gráfica.
    for headers in ({}, as_user("lucia"), as_user("madre"), as_user("pablo"), as_user("admin")):
        response = client.get("/auth/password-images", headers=headers)
        assert response.status_code == 200
        image = response.json()["images"][0]
        assert image["pwd_id"] == image_id
        assert image["pwd_active"] is True
        assert base64.b64decode(image["pwd_bin"]) == PNG_1X1

