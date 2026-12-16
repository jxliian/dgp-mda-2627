"""Pruebas de aceptación para imágenes en los pasos de tareas."""
import base64
from urllib.parse import unquote

import pytest
from sqlalchemy import text

from conftest import LUNES, as_user, error_code


PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)
JPEG_SAMPLE = b"\xff\xd8\xffjpegdata\xff\xd9"
WEBP_SAMPLE = b"RIFF" + (12).to_bytes(4, "little") + b"WEBPVP8 " + b"data"


def create_individual_task(client, user="madre", hora="17:00"):
    return client.post(
        "/student-tasks/students/pablo",
        json={
            "task_title": "Preparar la mochila",
            "task_date": LUNES,
            "task_start_hour": hora,
            "task_duration": 20,
        },
        headers=as_user(user),
    )


def create_own_student_task(client, user="pablo"):
    return client.post(
        "/student-tasks/me",
        json={
            "task_title": "Ordenar mis libros",
            "task_date": LUNES,
            "task_start_hour": "18:00",
            "task_duration": 15,
        },
        headers=as_user(user),
    )


def create_class_task(client, user="lucia"):
    return client.post(
        "/classes/1A/tasks",
        json={
            "task_title": "Taller de lectura",
            "task_date": LUNES,
            "task_start_hour": "10:00",
            "task_duration": 30,
        },
        headers=as_user(user),
    )


def create_step(client, task_id, description, user="madre", class_name=None):
    path = (
        f"/classes/{class_name}/tasks/{task_id}/steps"
        if class_name
        else f"/student-tasks/{task_id}/steps"
    )
    return client.post(
        path,
        json={"step_description": description},
        headers=as_user(user),
    )


def upload_step_image(
    client,
    task_id,
    step_id,
    image=PNG_1X1,
    user="madre",
    alt_text=None,
    class_name=None,
    filename="paso.png",
    content_type="image/png",
):
    path = (
        f"/classes/{class_name}/tasks/{task_id}/steps/{step_id}/image"
        if class_name
        else f"/student-tasks/{task_id}/steps/{step_id}/image"
    )
    return client.put(
        path,
        headers=as_user(user),
        files={"file": (filename, image, content_type)},
        data={"alt_text": alt_text} if alt_text is not None else None,
    )


# --------------------------------------------------------- CA-1 y CA-2: alumno ve imágenes solo donde son necesarias

def test_alumno_ve_imagenes_en_pasos_con_imagen_y_null_en_pasos_sin_imagen(client):
    task_id = create_individual_task(client, user="madre").json()["task_id"]
    step_con_imagen = create_step(client, task_id, "Coger la mochila azul").json()["step_id"]
    step_sin_imagen = create_step(client, task_id, "Comprobar la cremallera").json()["step_id"]

    uploaded = upload_step_image(
        client,
        task_id,
        step_con_imagen,
        image=PNG_1X1,
        user="madre",
        alt_text="Foto de la mochila azul sobre la silla",
    )
    assert uploaded.status_code == 200
    assert uploaded.json()["image_url"] == f"/student-tasks/{task_id}/steps/{step_con_imagen}/image"
    assert uploaded.json()["step_image_alt_text"] == "Foto de la mochila azul sobre la silla"
    assert uploaded.json()["media_type"] == "image/png"

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert agenda.status_code == 200
    task = next(item for item in agenda.json()["tasks"] if item["task_id"] == task_id)
    steps = task["steps"]
    assert len(steps) == 2

    # Paso 1 con imagen y texto alternativo; también reflejado en first_step.
    assert steps[0]["image_url"] == f"/student-tasks/{task_id}/steps/{step_con_imagen}/image"
    assert steps[0]["step_image_alt_text"] == "Foto de la mochila azul sobre la silla"
    assert task["first_step"]["image_url"] == steps[0]["image_url"]

    # Paso 2 sin imagen: campos nulos y 404 si se solicita su binario.
    assert steps[1]["image_url"] is None
    assert steps[1]["step_image_alt_text"] is None

    downloaded = client.get(steps[0]["image_url"], headers=as_user("pablo"))
    assert downloaded.status_code == 200
    assert downloaded.content == PNG_1X1
    assert downloaded.headers["content-type"] == "image/png"
    assert downloaded.headers["cache-control"] == "no-store"
    assert unquote(downloaded.headers["x-alt-text"]) == "Foto de la mochila azul sobre la silla"

    missing = client.get(
        f"/student-tasks/{task_id}/steps/{step_sin_imagen}/image",
        headers=as_user("pablo"),
    )
    assert missing.status_code == 404
    assert error_code(missing) == 1021


def test_alumno_ve_imagen_de_paso_en_tarea_de_clase(client):
    task_id = create_class_task(client, user="lucia").json()["task_id"]
    step_id = create_step(
        client, task_id, "Abrir el libro en la página 10", user="lucia", class_name="1A"
    ).json()["step_id"]

    uploaded = upload_step_image(
        client,
        task_id,
        step_id,
        image=JPEG_SAMPLE,
        user="lucia",
        alt_text="Libro abierto por la página 10",
        class_name="1A",
        filename="libro.jpg",
        content_type="image/jpeg",
    )
    assert uploaded.status_code == 200
    assert uploaded.json()["class_name"] == "1A"
    assert uploaded.json()["image_url"] == f"/student-tasks/{task_id}/steps/{step_id}/image"

    # El listado de clase y la agenda del alumno exponen la misma URL de imagen.
    class_listing = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"]
    class_task = next(item for item in class_listing if item["task_id"] == task_id)
    assert class_task["steps"][0]["image_url"] == f"/student-tasks/{task_id}/steps/{step_id}/image"

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    student_task = next(item for item in agenda if item["task_id"] == task_id)
    assert student_task["steps"][0]["image_url"] == f"/student-tasks/{task_id}/steps/{step_id}/image"

    downloaded = client.get(student_task["steps"][0]["image_url"], headers=as_user("pablo"))
    assert downloaded.status_code == 200
    assert downloaded.content == JPEG_SAMPLE
    assert downloaded.headers["content-type"] == "image/jpeg"


# --------------------------------------------------------- CA-3 y CA-5: formatos, reemplazo, borrado y alt_text por defecto

def test_soporta_png_jpeg_webp_reemplazo_alt_por_defecto_y_borrado(client, engine):
    task_id = create_own_student_task(client, user="pablo").json()["task_id"]
    step_id = create_step(client, task_id, "Colocar los cuadernos", user="pablo").json()["step_id"]

    # Sin alt_text explícito genera texto alternativo descriptivo por defecto.
    r_png = upload_step_image(client, task_id, step_id, image=PNG_1X1, user="pablo")
    assert r_png.status_code == 200
    assert r_png.json()["step_image_alt_text"] == "Imagen del paso: Colocar los cuadernos"

    # Reemplazar por WebP actualiza binario, media_type y texto alternativo.
    r_webp = upload_step_image(
        client,
        task_id,
        step_id,
        image=WEBP_SAMPLE,
        user="pablo",
        alt_text="Cuadernos apilados",
        filename="paso.webp",
        content_type="image/webp",
    )
    assert r_webp.status_code == 200
    assert r_webp.json()["media_type"] == "image/webp"
    assert r_webp.json()["step_image_alt_text"] == "Cuadernos apilados"

    downloaded = client.get(
        f"/student-tasks/{task_id}/steps/{step_id}/image", headers=as_user("pablo")
    )
    assert downloaded.status_code == 200
    assert downloaded.content == WEBP_SAMPLE
    assert downloaded.headers["content-type"] == "image/webp"

    # Eliminar la imagen conserva el paso intacto.
    removed = client.delete(
        f"/student-tasks/{task_id}/steps/{step_id}/image", headers=as_user("pablo")
    )
    assert removed.status_code == 200
    assert removed.json()["image_url"] is None
    assert removed.json()["step_image_alt_text"] is None
    assert removed.json()["step_description"] == "Colocar los cuadernos"

    with engine.connect() as conn:
        row = conn.execute(
            text("SELECT step_image, step_image_alt_text FROM Steps WHERE step_id = :s"),
            {"s": step_id},
        ).one()
    assert row.step_image is None
    assert row.step_image_alt_text is None


# --------------------------------------------------------- CA-4: validación de formato y tamaño

def test_rechaza_archivo_invalido_y_archivo_mayor_de_5mb(client, engine):
    task_id = create_individual_task(client, user="madre").json()["task_id"]
    step_id = create_step(client, task_id, "Guardar el estuche", user="madre").json()["step_id"]

    invalid = upload_step_image(client, task_id, step_id, image=b"no soy una imagen", user="madre")
    assert invalid.status_code == 422
    assert error_code(invalid) == 1036

    oversized = PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024) + PNG_1X1[-12:]
    too_large = upload_step_image(client, task_id, step_id, image=oversized, user="madre")
    assert too_large.status_code == 413
    assert error_code(too_large) == 1037

    with engine.connect() as conn:
        stored = conn.execute(
            text("SELECT step_image FROM Steps WHERE step_id = :s"), {"s": step_id}
        ).scalar_one()
    assert stored is None

    # Exactamente 5 MB sí se admite.
    exact_limit = PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024 - len(PNG_1X1)) + PNG_1X1[-12:]
    ok = upload_step_image(client, task_id, step_id, image=exact_limit, user="madre")
    assert ok.status_code == 200


# --------------------------------------------------------- CA-6: control de acceso y privacidad

def test_control_de_acceso_en_lectura_y_escritura_de_imagenes_de_pasos(client, engine):
    task_id = create_individual_task(client, user="madre").json()["task_id"]
    step_id = create_step(client, task_id, "Lavar las manos", user="madre").json()["step_id"]
    assert upload_step_image(client, task_id, step_id, user="madre").status_code == 200

    image_path = f"/student-tasks/{task_id}/steps/{step_id}/image"

    # Sin sesión -> 401.
    assert client.get(image_path).status_code == 401

    # Usuarios autorizados sobre Pablo (alumno, madre y profesora de su clase 1A) -> 200.
    for allowed_user in ("pablo", "madre", "lucia"):
        res = client.get(image_path, headers=as_user(allowed_user))
        assert res.status_code == 200
        assert res.content == PNG_1X1

    # Alumno ajeno (ana), tutor ajeno (otra_madre) y personal ajeno (pedro) -> 403.
    for forbidden_user in ("ana", "otra_madre", "pedro"):
        res = client.get(image_path, headers=as_user(forbidden_user))
        assert res.status_code == 403
        assert error_code(res) == 1004

    # Admin no tiene acceso en /student-tasks -> 403.
    admin_res = client.get(image_path, headers=as_user("admin"))
    assert admin_res.status_code == 403
    assert error_code(admin_res) == 1017

    # Ni otro tutor, ni personal, ni el alumno pueden sobrescribir la imagen de una tarea de la madre.
    for unauthorized_editor in ("otra_madre", "lucia", "pablo", "ana"):
        res = upload_step_image(client, task_id, step_id, user=unauthorized_editor)
        assert res.status_code in (403, 404)

    # Alumno sin permiso stud_access_task_mod no puede subir imagen ni a su propia tarea.
    own_task = create_own_student_task(client, user="pablo").json()["task_id"]
    own_step = create_step(client, own_task, "Paso propio", user="pablo").json()["step_id"]
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE Student SET stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'")
        )
    denied = upload_step_image(client, own_task, own_step, user="pablo")
    assert denied.status_code == 403
    assert error_code(denied) == 1039


# --------------------------------------------------------- CA-7: consistencia con edición, reordenación y progreso

def test_imagen_se_conserva_al_editar_reordenar_y_completar_pasos(client):
    task_id = create_class_task(client, user="lucia").json()["task_id"]
    first_step = create_step(client, task_id, "Paso uno", user="lucia", class_name="1A").json()["step_id"]
    second_step = create_step(client, task_id, "Paso dos", user="lucia", class_name="1A").json()["step_id"]

    assert upload_step_image(
        client,
        task_id,
        second_step,
        image=PNG_1X1,
        user="lucia",
        alt_text="Guía del paso dos",
        class_name="1A",
    ).status_code == 200

    # Editar texto del paso conserva la imagen.
    edited = client.put(
        f"/classes/1A/tasks/{task_id}/steps/{second_step}",
        json={"step_description": "Paso dos actualizado"},
        headers=as_user("lucia"),
    )
    assert edited.status_code == 200
    assert edited.json()["image_url"] == f"/student-tasks/{task_id}/steps/{second_step}/image"
    assert edited.json()["step_image_alt_text"] == "Guía del paso dos"

    # Reordenar pasos conserva la imagen en el paso correspondiente.
    reordered = client.put(
        f"/classes/1A/tasks/{task_id}/steps/order",
        json={"step_ids": [second_step, first_step]},
        headers=as_user("lucia"),
    )
    assert reordered.status_code == 200
    assert [s["image_url"] for s in reordered.json()["steps"]] == [
        f"/student-tasks/{task_id}/steps/{second_step}/image",
        None,
    ]

    # Marcar progreso del paso por el alumno sigue exponiendo la imagen en la respuesta.
    progress = client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": LUNES},
        json={"step_id": second_step, "step_finished": True},
        headers=as_user("pablo"),
    )
    assert progress.status_code == 200
    assert progress.json()["steps"][0]["step_id"] == second_step
    assert progress.json()["steps"][0]["image_url"] == f"/student-tasks/{task_id}/steps/{second_step}/image"
    assert progress.json()["steps"][1]["image_url"] is None

    # Retirar imagen de tarea de clase deja el paso intacto sin imagen.
    cleared = client.delete(
        f"/classes/1A/tasks/{task_id}/steps/{second_step}/image",
        headers=as_user("lucia"),
    )
    assert cleared.status_code == 200
    assert cleared.json()["image_url"] is None
    assert client.get(
        f"/student-tasks/{task_id}/steps/{second_step}/image", headers=as_user("pablo")
    ).status_code == 404
