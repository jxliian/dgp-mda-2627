"""Editar una tarea individual no debe borrar lo que el alumno llevaba hecho."""
from conftest import LUNES, as_user

MARTES = "2026-11-17"
FECHA = {"task_date": LUNES}


def _tarea_en_pausa(client):
    body = {"task_title": "Leer", "task_date": LUNES, "task_start_hour": "17:00", "task_duration": 60}
    task_id = client.post("/student-tasks/students/pablo", json=body, headers=as_user("madre")).json()["task_id"]
    for accion in ("resume", "pause"):
        r = client.post(f"/student-tasks/me/{task_id}/{accion}", params=FECHA, headers=as_user("pablo"))
        assert r.status_code == 200, r.json()
    return task_id, body


def _editar(client, task_id, body):
    r = client.put(f"/student-tasks/students/pablo/{task_id}", params=FECHA, json=body, headers=as_user("madre"))
    assert r.status_code == 200, r.json()


def _tarea(client, task_id, fecha=LUNES):
    tareas = client.get("/student-tasks/me", params={"task_date": fecha}, headers=as_user("pablo")).json()["tasks"]
    return next(t for t in tareas if t["task_id"] == task_id)


def test_cambiar_el_titulo_conserva_la_pausa(client):
    task_id, body = _tarea_en_pausa(client)
    antes = _tarea(client, task_id)
    _editar(client, task_id, {**body, "task_title": "Leer un cuento"})
    despues = _tarea(client, task_id)
    assert despues["task_title"] == "Leer un cuento"
    assert despues["task_status"] == "paused"
    assert despues["task_remaining_seconds"] == antes["task_remaining_seconds"]


def test_tras_editar_se_puede_reanudar_donde_se_quedo(client):
    task_id, body = _tarea_en_pausa(client)
    restante = _tarea(client, task_id)["task_remaining_seconds"]
    _editar(client, task_id, {**body, "task_title": "Leer un cuento"})
    r = client.post(f"/student-tasks/me/{task_id}/resume", params=FECHA, headers=as_user("pablo"))
    assert r.status_code == 200, r.json()
    assert r.json()["remaining_seconds"] == restante


def test_cambiar_la_hora_conserva_la_pausa_y_usa_la_hora_nueva(client):
    task_id, body = _tarea_en_pausa(client)
    _editar(client, task_id, {**body, "task_start_hour": "18:30"})
    tarea = _tarea(client, task_id)
    assert tarea["task_status"] == "paused"
    assert tarea["task_start_hour"] == "18:30:00"


def test_mover_a_otro_dia_empieza_de_cero(client):
    task_id, body = _tarea_en_pausa(client)
    _editar(client, task_id, {**body, "task_date": MARTES})
    tarea = _tarea(client, task_id, MARTES)
    assert tarea["task_status"] == "pending"
    assert tarea["task_remaining_seconds"] is None
    assert tarea["task_started_at"] is None
