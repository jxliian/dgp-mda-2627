# Pautas de calidad: prioriza accesibilidad, responsive, coherencia, reutilización, mínimo
# hardcodeo, ARASAAC compartido y revisión; comprueba permisos y agenda separada.
"""Pruebas de API del banco de tareas y pasos predefinidos."""

import base64
from urllib.parse import unquote

import pytest
from sqlalchemy import text

from conftest import LUNES, _add_student, as_user, error_code


PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/"
    "4N8AAAAASUVORK5CYII="
)


def create_template_task(client, user="lucia", title="Preparar la mochila", start_hour="17:00"):
    return client.post(
        "/student-tasks/predefined-tasks",
        json={
            "task_title": title,
            "task_start_hour": start_hour,
            "task_duration": 20,
            "task_category": "rutinas",
        },
        headers=as_user(user),
    )


def create_template_step(client, user="lucia", description="Guardar los libros"):
    return client.post(
        "/student-tasks/predefined-steps",
        json={"step_description": description, "step_category": "rutinas"},
        headers=as_user(user),
    )


def set_student_access(engine, username="pablo", *, predefined=True, task_mod=False):
    with engine.begin() as conn:
        conn.execute(
            text(
                "UPDATE Student SET stud_access_predefined_tasks = :predefined, "
                "stud_access_task_mod = :task_mod WHERE stud_usr = :username"
            ),
            {"predefined": predefined, "task_mod": task_mod, "username": username},
        )


def test_parent_y_staff_gestionan_y_todos_los_roles_consultan_el_banco(client):
    task = create_template_task(client, user="lucia")
    step = create_template_step(client, user="madre")
    assert task.status_code == 201
    assert task.json()["task_is_predefined"] is True
    assert task.json()["task_category"] == "rutinas"
    assert step.status_code == 201
    assert step.json()["step_is_predefined"] is True
    assert step.json()["step_category"] == "rutinas"

    task_id = task.json()["task_id"]
    step_id = step.json()["step_id"]
    for role in ("pablo", "madre", "lucia"):
        headers = as_user(role)
        tasks = client.get("/student-tasks/predefined-tasks", headers=headers)
        steps = client.get("/student-tasks/predefined-steps", headers=headers)
        assert tasks.status_code == 200
        assert steps.status_code == 200
        assert task_id in [item["task_id"] for item in tasks.json()["tasks"]]
        assert step_id in [item["step_id"] for item in steps.json()["steps"]]

    updated_task = client.put(
        f"/student-tasks/predefined-tasks/{task_id}",
        json={"task_category": "mañana"},
        headers=as_user("madre"),
    )
    updated_step = client.put(
        f"/student-tasks/predefined-steps/{step_id}",
        json={"step_category": "noche"},
        headers=as_user("lucia"),
    )
    assert updated_task.status_code == 200
    assert updated_task.json()["task_category"] == "mañana"
    assert updated_step.status_code == 200
    assert updated_step.json()["step_category"] == "noche"

    assert client.delete(
        f"/student-tasks/predefined-tasks/{task_id}", headers=as_user("lucia")
    ).status_code == 200
    assert client.delete(
        f"/student-tasks/predefined-steps/{step_id}", headers=as_user("madre")
    ).status_code == 200


@pytest.mark.parametrize("username", ["admin", "pablo"])
def test_admin_y_alumno_sin_permiso_no_pueden_crear_plantillas(client, engine, username):
    set_student_access(engine, username="pablo", predefined=False)
    task = create_template_task(client, user=username)
    step = create_template_step(client, user=username)
    assert task.status_code == step.status_code == 403
    assert error_code(task) == error_code(step) == 1017


def test_alumno_no_puede_crear_plantillas_del_banco(client, engine):
    set_student_access(engine, username="pablo", predefined=True, task_mod=False)
    task = client.post(
        "/student-tasks/predefined-tasks",
        json={
            "task_title": "Preparar la mesa",
            "task_duration": 15,
        },
        headers=as_user("pablo"),
    )
    step = client.post(
        "/student-tasks/predefined-steps",
        json={
            "step_description": "Poner los cubiertos",
        },
        headers=as_user("pablo"),
    )

    assert task.status_code == step.status_code == 403
    assert error_code(task) == error_code(step) == 1017
    assert client.get(task_entry["image_url"], headers=as_user("lucia")).status_code == 200
    assert client.get(step_entry["image_url"], headers=as_user("madre")).status_code == 200

    with engine.connect() as conn:
        assigned = conn.execute(
            text("SELECT COUNT(*) FROM stud_task WHERE stud_usr_fk = 'pablo' AND task_id_fk = :id"),
            {"id": task.json()["task_id"]},
        ).scalar_one()
    assert assigned == 0


def test_consultar_bancos_sin_sesion_se_rechaza(client):
    assert client.get("/student-tasks/predefined-tasks").status_code == 401
    assert client.get("/student-tasks/predefined-steps").status_code == 401


def test_imagenes_de_plantillas_se_cargan_consultan_y_eliminan(client):
    task_id = create_template_task(client).json()["task_id"]
    step_id = create_template_step(client).json()["step_id"]

    task_upload = client.put(
        f"/student-tasks/predefined-tasks/{task_id}/image",
        headers=as_user("lucia"),
        files={"file": ("tarea.png", PNG_1X1, "image/png")},
    )
    step_upload = client.put(
        f"/student-tasks/predefined-steps/{step_id}/image",
        headers=as_user("madre"),
        files={"file": ("paso.png", PNG_1X1, "image/png")},
    )
    assert task_upload.status_code == 200
    assert task_upload.json()["task_image_alt_text"] == "Imagen de la tarea predefinida"
    assert step_upload.status_code == 200
    assert step_upload.json()["step_image_alt_text"] == "Imagen del paso predefinido"

    task_download = client.get(
        f"/student-tasks/predefined-tasks/{task_id}/image", headers=as_user("pablo")
    )
    step_download = client.get(
        f"/student-tasks/predefined-steps/{step_id}/image", headers=as_user("pablo")
    )
    assert task_download.status_code == step_download.status_code == 200
    assert task_download.content == step_download.content == PNG_1X1
    assert unquote(task_download.headers["x-alt-text"]) == "Imagen de la tarea predefinida"
    assert unquote(step_download.headers["x-alt-text"]) == "Imagen del paso predefinido"

    assert client.delete(
        f"/student-tasks/predefined-tasks/{task_id}/image", headers=as_user("lucia")
    ).status_code == 200
    assert client.delete(
        f"/student-tasks/predefined-steps/{step_id}/image", headers=as_user("madre")
    ).status_code == 200
    assert client.get(
        f"/student-tasks/predefined-tasks/{task_id}/image", headers=as_user("pablo")
    ).status_code == 404


def test_alumno_anade_tareas_y_pasos_predefinidos_a_su_agenda(client, engine):
    # La modalidad predefinida permite usar el banco aunque la creación libre
    # esté desactivada por stud_access_task_mod.
    set_student_access(engine, predefined=True, task_mod=False)
    task_template_id = create_template_task(client).json()["task_id"]
    step_template_id = create_template_step(client).json()["step_id"]

    added_task = client.post(
        f"/student-tasks/me/predefined-tasks/{task_template_id}",
        json={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert added_task.status_code == 201
    task_id = added_task.json()["task_id"]
    assert added_task.json()["task_is_predefined"] is False

    added_step = client.post(
        f"/student-tasks/me/{task_id}/predefined-steps/{step_template_id}",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert added_step.status_code == 201
    assert added_step.json()["step_index"] == 0
    assert added_step.json()["step_description"] == "Guardar los libros"

    with engine.connect() as conn:
        source = conn.execute(
            text("SELECT task_is_predefined, task_category FROM Tasks WHERE task_id = :id"),
            {"id": task_template_id},
        ).one()
        copy = conn.execute(
            text("SELECT task_is_predefined, task_category FROM Tasks WHERE task_id = :id"),
            {"id": task_id},
        ).one()
        copied_step = conn.execute(
            text(
                "SELECT step_is_predefined, step_category, step_finished, step_index "
                "FROM Steps WHERE step_id = :id"
            ),
            {"id": added_step.json()["step_id"]},
        ).one()
        assignment = conn.execute(
            text(
                "SELECT 1 FROM stud_task WHERE stud_usr_fk = 'pablo' "
                "AND task_id_fk = :task_id AND task_date = :date"
            ),
            {"task_id": task_id, "date": LUNES},
        ).scalar_one_or_none()
    assert tuple(source) == (True, "rutinas")
    assert tuple(copy) == (False, None)
    assert tuple(copied_step) == (False, None, False, 0)
    assert assignment is not None


def test_alumno_no_puede_anadir_pasos_a_la_agenda_de_otro_alumno(client):
    task = client.post(
        "/student-tasks/students/pablo",
        json={
            "task_title": "Tarea de Pablo",
            "task_date": LUNES,
            "task_start_hour": "17:00",
            "task_duration": 20,
        },
        headers=as_user("madre"),
    )
    step_template_id = create_template_step(client).json()["step_id"]
    response = client.post(
        f"/student-tasks/me/{task.json()['task_id']}/predefined-steps/{step_template_id}",
        params={"task_date": LUNES},
        headers=as_user("ana"),
    )
    assert response.status_code == 404
    assert error_code(response) == 1021


def test_anadir_paso_predefinido_a_tarea_de_clase_separa_la_copia_por_alumno(client, engine):
    with engine.begin() as conn:
        _add_student(conn, "sofia")
        conn.execute(text("INSERT INTO class_stud (class_name_fk, stud_usr_fk) VALUES ('1A', 'sofia')"))
        conn.execute(
            text(
                "UPDATE Student SET stud_access_predefined_tasks = TRUE, "
                "stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'"
            )
        )
    class_task = client.post(
        "/classes/1A/tasks",
        json={
            "task_title": "Actividad de clase",
            "task_date": LUNES,
            "task_start_hour": "10:00",
            "task_duration": 30,
        },
        headers=as_user("lucia"),
    )
    step_template_id = create_template_step(client).json()["step_id"]
    original_id = class_task.json()["task_id"]

    added = client.post(
        f"/student-tasks/me/{original_id}/predefined-steps/{step_template_id}",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert added.status_code == 201
    assert added.json()["copied_for_student"] is True
    copied_id = added.json()["task_id"]
    assert copied_id != original_id

    with engine.connect() as conn:
        original_class_link = conn.execute(
            text("SELECT 1 FROM class_task WHERE class_name_fk = '1A' AND task_id_fk = :id"),
            {"id": original_id},
        ).scalar_one_or_none()
        pablo_task = conn.execute(
            text(
                "SELECT task_id_fk, class_name_fk FROM stud_task "
                "WHERE stud_usr_fk = 'pablo' AND task_date = :date"
            ),
            {"date": LUNES},
        ).one()
        sofia_task = conn.execute(
            text(
                "SELECT task_id_fk, class_name_fk FROM stud_task "
                "WHERE stud_usr_fk = 'sofia' AND task_date = :date"
            ),
            {"date": LUNES},
        ).one()
        original_steps = conn.execute(
            text("SELECT COUNT(*) FROM Steps WHERE generic_task_id_fk = :id"),
            {"id": original_id},
        ).scalar_one()
        copied_steps = conn.execute(
            text("SELECT COUNT(*) FROM Steps WHERE generic_task_id_fk = :id"),
            {"id": copied_id},
        ).scalar_one()
    assert original_class_link is not None
    assert tuple(pablo_task) == (copied_id, None)
    assert tuple(sofia_task) == (original_id, "1A")
    assert original_steps == 0
    assert copied_steps == 1


def test_ajuste_banco_limita_tareas_y_pasos_directos_con_task_mod(client, engine):
    task = client.post(
        "/student-tasks/me",
        json={
            "task_title": "Tarea libre",
            "task_date": LUNES,
            "task_start_hour": "17:00",
            "task_duration": 20,
        },
        headers=as_user("pablo"),
    )
    assert task.status_code == 201
    set_student_access(engine, predefined=True, task_mod=True)

    allowed_task = client.post(
        "/student-tasks/me",
        json={
            "task_title": "Otra tarea",
            "task_date": LUNES,
            "task_start_hour": "18:00",
            "task_duration": 20,
        },
        headers=as_user("pablo"),
    )
    allowed_step = client.post(
        f"/student-tasks/{task.json()['task_id']}/steps",
        json={"step_description": "Paso libre"},
        headers=as_user("pablo"),
    )
    assert allowed_task.status_code == allowed_step.status_code == 403
    assert error_code(allowed_task) == error_code(allowed_step) == 1046


def test_plantillas_predefinidas_exigen_hora_de_inicio_y_duracion(client):
    sin_hora = client.post(
        "/student-tasks/predefined-tasks",
        json={"task_title": "Sin hora", "task_duration": 15},
        headers=as_user("lucia"),
    )
    assert sin_hora.status_code == 422
    assert error_code(sin_hora) == 1005

    creada = create_template_task(client)
    assert creada.status_code == 201
    task_id = creada.json()["task_id"]

    for payload in ({"task_start_hour": None}, {"task_duration": None}):
        r = client.put(
            f"/student-tasks/predefined-tasks/{task_id}",
            json=payload,
            headers=as_user("lucia"),
        )
        assert r.status_code == 422
        assert error_code(r) == 1005
