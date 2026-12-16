"""Pruebas de aceptación para imágenes en las tareas."""
import base64
from urllib.parse import unquote

from sqlalchemy import text

from conftest import LUNES, as_user, error_code


PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)
JPEG_SAMPLE = b"\xff\xd8\xffjpegdata\xff\xd9"
WEBP_SAMPLE = b"RIFF" + (12).to_bytes(4, "little") + b"WEBPVP8 " + b"data"


def create_individual_task(client, user="madre", title="Preparar la mochila", hora="17:00"):
    return client.post(
        "/student-tasks/students/pablo",
        json={
            "task_title": title,
            "task_date": LUNES,
            "task_start_hour": hora,
            "task_duration": 20,
        },
        headers=as_user(user),
    )


def create_own_student_task(client, user="pablo", title="Ordenar mis libros"):
    return client.post(
        "/student-tasks/me",
        json={
            "task_title": title,
            "task_date": LUNES,
            "task_start_hour": "18:00",
            "task_duration": 15,
        },
        headers=as_user(user),
    )


def create_class_task(client, user="lucia", title="Taller de lectura"):
    return client.post(
        "/classes/1A/tasks",
        json={
            "task_title": title,
            "task_date": LUNES,
            "task_start_hour": "10:00",
            "task_duration": 30,
        },
        headers=as_user(user),
    )


def upload_task_image(
    client,
    task_id,
    image=PNG_1X1,
    user="madre",
    alt_text=None,
    class_name=None,
    filename="tarea.png",
    content_type="image/png",
):
    path = (
        f"/classes/{class_name}/tasks/{task_id}/image"
        if class_name
        else f"/student-tasks/{task_id}/image"
    )
    return client.put(
        path,
        headers=as_user(user),
        files={"file": (filename, image, content_type)},
        data={"alt_text": alt_text} if alt_text is not None else None,
    )


# --------------------------------------------------------- CA-1 y CA-2: alumno ve imagen solo en tareas con imagen

def test_alumno_ve_imagen_en_tarea_con_imagen_y_null_en_tarea_sin_imagen(client):
    task_con_imagen = create_individual_task(
        client, user="madre", title="Preparar la mochila", hora="17:00"
    ).json()["task_id"]
    task_sin_imagen = create_individual_task(
        client, user="madre", title="Recoger la mesa", hora="18:00"
    ).json()["task_id"]

    uploaded = upload_task_image(
        client,
        task_con_imagen,
        image=PNG_1X1,
        user="madre",
        alt_text="Foto de la mochila lista junto a la puerta",
    )
    assert uploaded.status_code == 200
    assert uploaded.json()["image_url"] == f"/student-tasks/{task_con_imagen}/image"
    assert uploaded.json()["task_image_alt_text"] == "Foto de la mochila lista junto a la puerta"
    assert uploaded.json()["media_type"] == "image/png"

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert agenda.status_code == 200
    tasks = {item["task_id"]: item for item in agenda.json()["tasks"]}

    assert tasks[task_con_imagen]["image_url"] == f"/student-tasks/{task_con_imagen}/image"
    assert tasks[task_con_imagen]["task_image_alt_text"] == "Foto de la mochila lista junto a la puerta"
    assert tasks[task_sin_imagen]["image_url"] is None
    assert tasks[task_sin_imagen]["task_image_alt_text"] is None

    downloaded = client.get(tasks[task_con_imagen]["image_url"], headers=as_user("pablo"))
    assert downloaded.status_code == 200
    assert downloaded.content == PNG_1X1
    assert downloaded.headers["content-type"] == "image/png"
    assert downloaded.headers["cache-control"] == "no-store"
    assert unquote(downloaded.headers["x-alt-text"]) == "Foto de la mochila lista junto a la puerta"

    missing = client.get(
        f"/student-tasks/{task_sin_imagen}/image", headers=as_user("pablo")
    )
    assert missing.status_code == 404
    assert error_code(missing) == 1021


def test_alumno_ve_imagen_en_tarea_de_clase(client):
    task_id = create_class_task(client, user="lucia").json()["task_id"]

    uploaded = upload_task_image(
        client,
        task_id,
        image=JPEG_SAMPLE,
        user="lucia",
        alt_text="Biblioteca del aula",
        class_name="1A",
        filename="taller.jpg",
        content_type="image/jpeg",
    )
    assert uploaded.status_code == 200
    assert uploaded.json()["class_name"] == "1A"
    assert uploaded.json()["image_url"] == f"/student-tasks/{task_id}/image"

    class_listing = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"]
    class_task = next(item for item in class_listing if item["task_id"] == task_id)
    assert class_task["image_url"] == f"/student-tasks/{task_id}/image"
    assert class_task["task_image_alt_text"] == "Biblioteca del aula"

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    student_task = next(item for item in agenda if item["task_id"] == task_id)
    assert student_task["image_url"] == f"/student-tasks/{task_id}/image"

    downloaded = client.get(student_task["image_url"], headers=as_user("pablo"))
    assert downloaded.status_code == 200
    assert downloaded.content == JPEG_SAMPLE
    assert downloaded.headers["content-type"] == "image/jpeg"


# --------------------------------------------------------- CA-3 y CA-5: formatos, reemplazo, alt por defecto y borrado

def test_soporta_png_jpeg_webp_reemplazo_alt_por_defecto_y_borrado(client, engine):
    task_id = create_own_student_task(client, user="pablo").json()["task_id"]

    r_png = upload_task_image(client, task_id, image=PNG_1X1, user="pablo")
    assert r_png.status_code == 200
    assert r_png.json()["task_image_alt_text"] == "Imagen de la tarea: Ordenar mis libros"

    r_webp = upload_task_image(
        client,
        task_id,
        image=WEBP_SAMPLE,
        user="pablo",
        alt_text="Estantería ordenada",
        filename="libros.webp",
        content_type="image/webp",
    )
    assert r_webp.status_code == 200
    assert r_webp.json()["media_type"] == "image/webp"
    assert r_webp.json()["task_image_alt_text"] == "Estantería ordenada"

    downloaded = client.get(f"/student-tasks/{task_id}/image", headers=as_user("pablo"))
    assert downloaded.status_code == 200
    assert downloaded.content == WEBP_SAMPLE
    assert downloaded.headers["content-type"] == "image/webp"

    removed = client.delete(f"/student-tasks/{task_id}/image", headers=as_user("pablo"))
    assert removed.status_code == 200
    assert removed.json()["image_url"] is None
    assert removed.json()["task_image_alt_text"] is None
    assert removed.json()["task_title"] == "Ordenar mis libros"

    with engine.connect() as conn:
        row = conn.execute(
            text("SELECT task_image, task_image_alt_text FROM Tasks WHERE task_id = :t"),
            {"t": task_id},
        ).one()
    assert row.task_image is None
    assert row.task_image_alt_text is None


# --------------------------------------------------------- CA-4: validación de formato y tamaño

def test_rechaza_archivo_invalido_y_archivo_mayor_de_5mb(client, engine):
    task_id = create_individual_task(client, user="madre").json()["task_id"]

    invalid = upload_task_image(client, task_id, image=b"no soy una imagen", user="madre")
    assert invalid.status_code == 422
    assert error_code(invalid) == 1036

    oversized = PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024) + PNG_1X1[-12:]
    too_large = upload_task_image(client, task_id, image=oversized, user="madre")
    assert too_large.status_code == 413
    assert error_code(too_large) == 1037

    with engine.connect() as conn:
        stored = conn.execute(
            text("SELECT task_image FROM Tasks WHERE task_id = :t"), {"t": task_id}
        ).scalar_one()
    assert stored is None

    exact_limit = PNG_1X1[:-12] + b"x" * (5 * 1024 * 1024 - len(PNG_1X1)) + PNG_1X1[-12:]
    ok = upload_task_image(client, task_id, image=exact_limit, user="madre")
    assert ok.status_code == 200


# --------------------------------------------------------- CA-6: control de acceso y privacidad

def test_control_de_acceso_en_lectura_y_escritura_de_imagenes_de_tareas(client, engine):
    task_id = create_individual_task(client, user="madre").json()["task_id"]
    assert upload_task_image(client, task_id, user="madre").status_code == 200

    image_path = f"/student-tasks/{task_id}/image"

    # Sin sesión -> 401.
    assert client.get(image_path).status_code == 401

    # Alumno asignado, madre y profesora de su clase -> 200.
    for allowed_user in ("pablo", "madre", "lucia"):
        res = client.get(image_path, headers=as_user(allowed_user))
        assert res.status_code == 200
        assert res.content == PNG_1X1

    # Usuarios sin relación -> 403.
    for forbidden_user in ("ana", "otra_madre", "pedro"):
        res = client.get(image_path, headers=as_user(forbidden_user))
        assert res.status_code == 403
        assert error_code(res) == 1004

    # Admin en /student-tasks -> 403.
    admin_res = client.get(image_path, headers=as_user("admin"))
    assert admin_res.status_code == 403
    assert error_code(admin_res) == 1017

    # Nadie que no sea el creador autorizado puede modificar/eliminar la imagen.
    for unauthorized_editor in ("otra_madre", "lucia", "pablo", "ana"):
        assert upload_task_image(client, task_id, user=unauthorized_editor).status_code in (403, 404)
        assert client.delete(image_path, headers=as_user(unauthorized_editor)).status_code in (403, 404)

    # Tutor no puede cambiar imagen de una tarea creada por personal.
    staff_task = create_individual_task(client, user="lucia", hora="10:00").json()["task_id"]
    assert upload_task_image(client, staff_task, user="madre").status_code in (403, 404)

    # Alumno sin permiso stud_access_task_mod no puede subir imagen ni a su propia tarea.
    own_task = create_own_student_task(client, user="pablo").json()["task_id"]
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE Student SET stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'")
        )
    denied = upload_task_image(client, own_task, user="pablo")
    assert denied.status_code == 403
    assert error_code(denied) == 1039


# --------------------------------------------------------- CA-7: consistencia con edición, pictograma y progreso

def test_imagen_se_conserva_al_editar_tarea_cambiar_pictograma_y_registrar_progreso(client):
    task_id = create_individual_task(client, user="madre", title="Leer cuento").json()["task_id"]
    assert upload_task_image(
        client,
        task_id,
        image=PNG_1X1,
        user="madre",
        alt_text="Portada del cuento",
    ).status_code == 200

    # Editar datos de la tarea y añadir pictograma ARASAAC conserva la imagen propia.
    edited = client.put(
        f"/student-tasks/students/pablo/{task_id}",
        params={"task_date": LUNES},
        json={
            "task_title": "Leer cuento antes de cenar",
            "task_date": LUNES,
            "task_start_hour": "18:30",
            "task_duration": 25,
            "task_pictogram_id": 7314,
        },
        headers=as_user("madre"),
    )
    assert edited.status_code == 200
    assert edited.json()["task_pictogram_id"] == 7314
    assert edited.json()["image_url"] == f"/student-tasks/{task_id}/image"
    assert edited.json()["task_image_alt_text"] == "Portada del cuento"

    # Registrar progreso por el alumno mantiene image_url y task_image_alt_text.
    completed = client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": LUNES},
        json={"complete": True},
        headers=as_user("pablo"),
    )
    assert completed.status_code == 200
    assert completed.json()["image_url"] == f"/student-tasks/{task_id}/image"
    assert completed.json()["task_image_alt_text"] == "Portada del cuento"

    # En tareas de clase, editar la tarea también conserva su imagen y borrarla la limpia.
    class_task_id = create_class_task(client, user="lucia", title="Plástica").json()["task_id"]
    assert upload_task_image(
        client,
        class_task_id,
        image=JPEG_SAMPLE,
        user="lucia",
        alt_text="Mesa de pintura",
        class_name="1A",
        filename="plastica.jpg",
        content_type="image/jpeg",
    ).status_code == 200

    edited_class = client.put(
        f"/classes/1A/tasks/{class_task_id}",
        json={
            "task_title": "Plástica con acuarelas",
            "task_date": LUNES,
            "task_start_hour": "11:00",
            "task_duration": 45,
        },
        headers=as_user("lucia"),
    )
    assert edited_class.status_code == 200
    assert edited_class.json()["image_url"] == f"/student-tasks/{class_task_id}/image"
    assert edited_class.json()["task_image_alt_text"] == "Mesa de pintura"

    cleared = client.delete(
        f"/classes/1A/tasks/{class_task_id}/image", headers=as_user("lucia")
    )
    assert cleared.status_code == 200
    assert cleared.json()["image_url"] is None
    assert client.get(
        f"/student-tasks/{class_task_id}/image", headers=as_user("pablo")
    ).status_code == 404
