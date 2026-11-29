"""Integración de IDs de pictogramas ARASAAC con tareas y pasos."""
import pytest
from sqlalchemy import text

from conftest import LUNES, as_user, error_code


def create_individual_task(client, user="madre", pictogram_id=None):
    body = {
        "task_title": "Actividad con pictograma",
        "task_date": LUNES,
        "task_start_hour": "17:00",
        "task_duration": 30,
    }
    if pictogram_id is not None:
        body["task_pictogram_id"] = pictogram_id
    return client.post(
        "/student-tasks/students/pablo", json=body, headers=as_user(user)
    )


def create_class_task(client, pictogram_id=None):
    body = {
        "task_title": "Actividad de clase",
        "task_date": LUNES,
        "task_start_hour": "10:00",
        "task_duration": 30,
    }
    if pictogram_id is not None:
        body["task_pictogram_id"] = pictogram_id
    return client.post("/classes/1A/tasks", json=body, headers=as_user("lucia"))


def create_individual_step(client, task_id, pictogram_id=None):
    body = {"step_description": "Leer las instrucciones"}
    if pictogram_id is not None:
        body["step_pictogram_id"] = pictogram_id
    return client.post(
        f"/student-tasks/{task_id}/steps", json=body, headers=as_user("madre")
    )


def create_class_step(client, task_id, pictogram_id=None):
    body = {"step_description": "Abrir el cuaderno"}
    if pictogram_id is not None:
        body["step_pictogram_id"] = pictogram_id
    return client.post(
        f"/classes/1A/tasks/{task_id}/steps", json=body, headers=as_user("lucia")
    )


def test_tarea_individual_guarda_y_expone_el_id_al_alumno(client, engine):
    pictogram_id = 7314
    created = create_individual_task(client, pictogram_id=pictogram_id)
    assert created.status_code == 201
    task_id = created.json()["task_id"]
    assert created.json()["task_pictogram_id"] == pictogram_id

    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT task_pictogram_id FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert saved_id == pictogram_id

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert agenda.status_code == 200
    task = next(item for item in agenda.json()["tasks"] if item["task_id"] == task_id)
    assert task["task_pictogram_id"] == pictogram_id


def test_tarea_de_clase_guarda_y_expone_el_id_en_la_consulta_de_clase(client, engine):
    pictogram_id = 8426
    created = create_class_task(client, pictogram_id)
    assert created.status_code == 201
    task_id = created.json()["task_id"]
    assert created.json()["task_pictogram_id"] == pictogram_id

    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT task_pictogram_id FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert saved_id == pictogram_id

    listing = client.get("/classes/1A/tasks", headers=as_user("lucia"))
    task = next(item for item in listing.json()["tasks"] if item["task_id"] == task_id)
    assert task["task_pictogram_id"] == pictogram_id


def test_paso_individual_guarda_y_expone_el_id_al_alumno(client, engine):
    task_id = create_individual_task(client).json()["task_id"]
    pictogram_id = 9567
    created = create_individual_step(client, task_id, pictogram_id)
    assert created.status_code == 201
    step_id = created.json()["step_id"]
    assert created.json()["step_pictogram_id"] == pictogram_id

    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT step_pictogram_id FROM Steps WHERE step_id = :step_id"),
            {"step_id": step_id},
        ).scalar_one()
    assert saved_id == pictogram_id

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    task = next(item for item in agenda.json()["tasks"] if item["task_id"] == task_id)
    assert task["steps"][0]["step_pictogram_id"] == pictogram_id


def test_paso_de_clase_guarda_y_expone_el_id_en_la_consulta_de_clase(client, engine):
    task_id = create_class_task(client).json()["task_id"]
    pictogram_id = 1068
    created = create_class_step(client, task_id, pictogram_id)
    assert created.status_code == 201
    step_id = created.json()["step_id"]
    assert created.json()["step_pictogram_id"] == pictogram_id

    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT step_pictogram_id FROM Steps WHERE step_id = :step_id"),
            {"step_id": step_id},
        ).scalar_one()
    assert saved_id == pictogram_id

    listing = client.get("/classes/1A/tasks", headers=as_user("lucia"))
    task = next(item for item in listing.json()["tasks"] if item["task_id"] == task_id)
    assert task["steps"][0]["step_pictogram_id"] == pictogram_id


def test_editar_tarea_individual_reemplaza_y_quita_el_pictograma(client, engine):
    task_id = create_individual_task(client, pictogram_id=1111).json()["task_id"]
    body = {
        "task_title": "Actividad actualizada",
        "task_date": LUNES,
        "task_start_hour": "18:00",
        "task_duration": 35,
        "task_pictogram_id": 2222,
    }
    updated = client.put(
        f"/student-tasks/students/pablo/{task_id}",
        params={"task_date": LUNES},
        json=body,
        headers=as_user("madre"),
    )
    assert updated.status_code == 200
    assert updated.json()["task_pictogram_id"] == 2222

    body["task_pictogram_id"] = None
    cleared = client.put(
        f"/student-tasks/students/pablo/{task_id}",
        params={"task_date": LUNES},
        json=body,
        headers=as_user("madre"),
    )
    assert cleared.status_code == 200
    assert cleared.json()["task_pictogram_id"] is None
    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT task_pictogram_id FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert saved_id is None


def test_editar_tarea_de_clase_reemplaza_y_quita_el_pictograma(client, engine):
    task_id = create_class_task(client, 3333).json()["task_id"]
    body = {
        "task_title": "Actividad de clase actualizada",
        "task_date": LUNES,
        "task_start_hour": "11:00",
        "task_duration": 35,
        "task_pictogram_id": 4444,
    }
    updated = client.put(
        f"/classes/1A/tasks/{task_id}", json=body, headers=as_user("lucia")
    )
    assert updated.status_code == 200
    assert updated.json()["task_pictogram_id"] == 4444

    body.pop("task_pictogram_id")
    cleared = client.put(
        f"/classes/1A/tasks/{task_id}", json=body, headers=as_user("lucia")
    )
    assert cleared.status_code == 200
    assert cleared.json()["task_pictogram_id"] is None
    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT task_pictogram_id FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert saved_id is None


def test_editar_paso_individual_conserva_si_se_omite_y_limpia_con_null(client, engine):
    task_id = create_individual_task(client).json()["task_id"]
    step_id = create_individual_step(client, task_id, 5555).json()["step_id"]
    path = f"/student-tasks/{task_id}/steps/{step_id}"

    kept = client.put(
        path,
        json={"step_description": "Descripción modificada"},
        headers=as_user("madre"),
    )
    assert kept.status_code == 200
    assert kept.json()["step_pictogram_id"] == 5555

    cleared = client.put(
        path,
        json={"step_pictogram_id": None},
        headers=as_user("madre"),
    )
    assert cleared.status_code == 200
    assert cleared.json()["step_pictogram_id"] is None
    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT step_pictogram_id FROM Steps WHERE step_id = :step_id"),
            {"step_id": step_id},
        ).scalar_one()
    assert saved_id is None


def test_editar_paso_de_clase_conserva_si_se_omite_y_limpia_con_null(client, engine):
    task_id = create_class_task(client).json()["task_id"]
    step_id = create_class_step(client, task_id, 6666).json()["step_id"]
    path = f"/classes/1A/tasks/{task_id}/steps/{step_id}"

    kept = client.put(
        path,
        json={"step_description": "Descripción de clase modificada"},
        headers=as_user("lucia"),
    )
    assert kept.status_code == 200
    assert kept.json()["step_pictogram_id"] == 6666

    cleared = client.put(
        path,
        json={"step_pictogram_id": None},
        headers=as_user("lucia"),
    )
    assert cleared.status_code == 200
    assert cleared.json()["step_pictogram_id"] is None
    with engine.connect() as conn:
        saved_id = conn.execute(
            text("SELECT step_pictogram_id FROM Steps WHERE step_id = :step_id"),
            {"step_id": step_id},
        ).scalar_one()
    assert saved_id is None


def test_reordenar_pasos_de_clase_devuelve_y_conserva_sus_ids(client):
    task_id = create_class_task(client).json()["task_id"]
    first_id = create_class_step(client, task_id, 7777).json()["step_id"]
    second_id = create_class_step(client, task_id, 8888).json()["step_id"]

    reordered = client.put(
        f"/classes/1A/tasks/{task_id}/steps/order",
        json={"step_ids": [second_id, first_id]},
        headers=as_user("lucia"),
    )

    assert reordered.status_code == 200
    assert [step["step_pictogram_id"] for step in reordered.json()["steps"]] == [8888, 7777]
    listing = client.get("/classes/1A/tasks", headers=as_user("lucia"))
    task = next(item for item in listing.json()["tasks"] if item["task_id"] == task_id)
    assert [step["step_pictogram_id"] for step in task["steps"]] == [8888, 7777]


@pytest.mark.parametrize("kind", ["individual_task", "class_task", "individual_step", "class_step"])
def test_modificacion_rechaza_id_de_pictograma_no_positivo(client, engine, kind):
    if kind == "individual_task":
        task_id = create_individual_task(client).json()["task_id"]
        response = client.put(
            f"/student-tasks/students/pablo/{task_id}",
            params={"task_date": LUNES},
            json={
                "task_title": "Actualizada",
                "task_date": LUNES,
                "task_start_hour": "18:00",
                "task_duration": 30,
                "task_pictogram_id": 0,
            },
            headers=as_user("madre"),
        )
        query = "SELECT task_pictogram_id FROM Tasks WHERE task_id = :entity_id"
    elif kind == "class_task":
        task_id = create_class_task(client).json()["task_id"]
        response = client.put(
            f"/classes/1A/tasks/{task_id}",
            json={
                "task_title": "Actualizada",
                "task_date": LUNES,
                "task_start_hour": "11:00",
                "task_duration": 30,
                "task_pictogram_id": 0,
            },
            headers=as_user("lucia"),
        )
        query = "SELECT task_pictogram_id FROM Tasks WHERE task_id = :entity_id"
    elif kind == "individual_step":
        task_id = create_individual_task(client).json()["task_id"]
        step_id = create_individual_step(client, task_id).json()["step_id"]
        response = client.put(
            f"/student-tasks/{task_id}/steps/{step_id}",
            json={"step_pictogram_id": 0},
            headers=as_user("madre"),
        )
        task_id = step_id
        query = "SELECT step_pictogram_id FROM Steps WHERE step_id = :entity_id"
    else:
        task_id = create_class_task(client).json()["task_id"]
        step_id = create_class_step(client, task_id).json()["step_id"]
        response = client.put(
            f"/classes/1A/tasks/{task_id}/steps/{step_id}",
            json={"step_pictogram_id": 0},
            headers=as_user("lucia"),
        )
        task_id = step_id
        query = "SELECT step_pictogram_id FROM Steps WHERE step_id = :entity_id"

    assert response.status_code == 422
    assert error_code(response) == 1005
    with engine.connect() as conn:
        saved_id = conn.execute(text(query), {"entity_id": task_id}).scalar_one()
    assert saved_id is None


@pytest.mark.parametrize("kind", ["individual_task", "class_task", "individual_step", "class_step"])
@pytest.mark.parametrize("pictogram_id", [0, -1, "123", 1.5, True])
def test_creacion_rechaza_ids_que_no_son_enteros_positivos(
    client, count, kind, pictogram_id
):
    if kind == "individual_task":
        response = create_individual_task(client, pictogram_id=pictogram_id)
        assert count("Tasks") == 0
    elif kind == "class_task":
        response = create_class_task(client, pictogram_id)
        assert count("Tasks") == 0
    elif kind == "individual_step":
        task_id = create_individual_task(client).json()["task_id"]
        response = create_individual_step(client, task_id, pictogram_id)
        assert count("Steps") == 0
    else:
        task_id = create_class_task(client).json()["task_id"]
        response = create_class_step(client, task_id, pictogram_id)
        assert count("Steps") == 0

    assert response.status_code == 422
    assert error_code(response) == 1005
