"""Pruebas de integración al iniciar una tarea del alumno: primer paso y temporizador.

Pruebas de aceptación cubiertas:
1. Al iniciar la tarea se obtiene el primer paso de la lista de pasos ordenados.
2. Junto al paso actual se devuelve el temporizador (duración, segundos restantes e inicio).
3. Todas las tareas requieren duración positiva obligatoria, por lo que toda tarea iniciada
   dispone de temporizador (`has_timer = True`).
"""
import pytest
from sqlalchemy import text

from conftest import LUNES, as_user, error_code

FECHA_FUTURA = "2099-01-01"


def _crear_tarea_familia(client, titulo="Rutina", duracion=25, hora="17:00", fecha=LUNES):
    body = {"task_title": titulo, "task_date": fecha, "task_duration": duracion}
    if hora is not None:
        body["task_start_hour"] = hora
    respuesta = client.post(
        "/student-tasks/students/pablo",
        json=body,
        headers=as_user("madre"),
    )
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()["task_id"]


def _crear_paso(client, usuario, task_id, descripcion, pictograma=None):
    body = {"step_description": descripcion}
    if pictograma is not None:
        body["step_pictogram_id"] = pictograma
    respuesta = client.post(
        f"/student-tasks/{task_id}/steps",
        json=body,
        headers=as_user(usuario),
    )
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()


def test_iniciar_tarea_devuelve_primer_paso_y_temporizador(client, engine):
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE Student SET stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'")
        )
    task_id = _crear_tarea_familia(client, titulo="Lavarse las manos", duracion=15)
    p1 = _crear_paso(client, "madre", task_id, "Abrir el grifo", pictograma=101)
    p2 = _crear_paso(client, "madre", task_id, "Echar jabón", pictograma=102)
    p3 = _crear_paso(client, "madre", task_id, "Secarse con la toalla")

    iniciada = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert iniciada.status_code == 200, iniciada.json()
    datos = iniciada.json()

    assert datos["task_id"] == task_id
    assert datos["task_status"] == "in_progress"
    assert datos["skipped"] is False
    assert datos["task_duration"] == 15
    assert datos["has_timer"] is True
    assert datos["remaining_seconds"] == 15 * 60
    assert datos["task_started_at"] is not None

    # Primer paso y paso actual coinciden con el paso de índice 0.
    expected_first_step = {
        "step_id": p1["step_id"],
        "step_description": "Abrir el grifo",
        "step_pictogram_id": 101,
        "step_finished": False,
        "step_index": 0,
    }
    # La respuesta puede añadir metadatos, como el texto alternativo del pictograma.
    assert expected_first_step.items() <= datos["first_step"].items()
    assert datos["current_step"] == datos["first_step"]
    assert [s["step_id"] for s in datos["steps"]] == [p1["step_id"], p2["step_id"], p3["step_id"]]

    # La agenda del alumno también expone has_timer, first_step y el estado del temporizador.
    agenda = client.get("/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo"))
    assert agenda.status_code == 200
    tarea = agenda.json()["tasks"][0]
    assert tarea["has_timer"] is True
    assert tarea["task_duration"] == 15
    assert tarea["task_remaining_seconds"] == 15 * 60
    assert tarea["task_started_at"] is not None
    assert tarea["first_step"]["step_id"] == p1["step_id"]


def test_iniciar_tarea_respeta_el_orden_actual_de_los_pasos_tras_reordenar(client):
    task_id = _crear_tarea_familia(client, titulo="Recoger mesa", duracion=20)
    p1 = _crear_paso(client, "madre", task_id, "Quitar platos")
    p2 = _crear_paso(client, "madre", task_id, "Pasar bayeta")

    movido = client.put(
        f"/student-tasks/{task_id}/steps/{p2['step_id']}",
        json={"step_index": 0},
        headers=as_user("madre"),
    )
    assert movido.status_code == 200, movido.json()

    iniciada = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert iniciada.status_code == 200, iniciada.json()
    datos = iniciada.json()
    assert datos["first_step"]["step_id"] == p2["step_id"]
    assert datos["first_step"]["step_index"] == 0
    assert datos["current_step"]["step_id"] == p2["step_id"]
    assert [s["step_id"] for s in datos["steps"]] == [p2["step_id"], p1["step_id"]]


def test_reanudar_tras_completar_primer_paso_apunta_al_siguiente_pendiente_y_mantiene_temporizador(
    client,
):
    task_id = _crear_tarea_familia(client, titulo="Deberes", duracion=30)
    p1 = _crear_paso(client, "madre", task_id, "Leer enunciado")
    p2 = _crear_paso(client, "madre", task_id, "Resolver ejercicio")

    assert client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    ).status_code == 200
    assert client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": LUNES},
        json={"step_id": p1["step_id"], "step_finished": True},
        headers=as_user("pablo"),
    ).status_code == 200
    pausada = client.post(
        f"/student-tasks/me/{task_id}/pause", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert pausada.status_code == 200

    reanudada = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert reanudada.status_code == 200, reanudada.json()
    datos = reanudada.json()
    assert datos["first_step"]["step_id"] == p1["step_id"]
    assert datos["first_step"]["step_finished"] is True
    assert datos["current_step"]["step_id"] == p2["step_id"]
    assert datos["current_step"]["step_finished"] is False
    assert datos["has_timer"] is True
    assert datos["remaining_seconds"] == pausada.json()["remaining_seconds"]


def test_iniciar_tarea_sin_pasos_devuelve_temporizador_y_pasos_vacios(client):
    task_id = _crear_tarea_familia(client, titulo="Descanso", duracion=10)

    iniciada = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert iniciada.status_code == 200, iniciada.json()
    datos = iniciada.json()
    assert datos["steps"] == []
    assert datos["first_step"] is None
    assert datos["current_step"] is None
    assert datos["has_timer"] is True
    assert datos["task_duration"] == 10
    assert datos["remaining_seconds"] == 600


def test_iniciar_tarea_de_clase_mantiene_pasos_independientes_por_alumno(client):
    assert client.post("/classes/1A/students/ana", headers=as_user("lucia")).status_code == 201
    creada = client.post(
        "/classes/1A/tasks",
        json={
            "task_title": "Plástica",
            "task_date": FECHA_FUTURA,
            "task_start_hour": "10:00",
            "task_duration": 45,
        },
        headers=as_user("lucia"),
    )
    assert creada.status_code == 201, creada.json()
    task_id = creada.json()["task_id"]
    p1 = client.post(
        f"/classes/1A/tasks/{task_id}/steps",
        json={"step_description": "Preparar pinturas"},
        headers=as_user("lucia"),
    ).json()
    p2 = client.post(
        f"/classes/1A/tasks/{task_id}/steps",
        json={"step_description": "Pintar lámina"},
        headers=as_user("lucia"),
    ).json()

    # Pablo completa el primer paso; Ana inicia la tarea desde cero.
    assert client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": FECHA_FUTURA},
        json={"step_id": p1["step_id"], "step_finished": True},
        headers=as_user("pablo"),
    ).status_code == 200

    inicio_ana = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": FECHA_FUTURA},
        headers=as_user("ana"),
    )
    assert inicio_ana.status_code == 200, inicio_ana.json()
    datos_ana = inicio_ana.json()
    assert datos_ana["first_step"]["step_id"] == p1["step_id"]
    assert datos_ana["first_step"]["step_finished"] is False
    assert datos_ana["current_step"]["step_id"] == p1["step_id"]
    assert datos_ana["has_timer"] is True
    assert datos_ana["remaining_seconds"] == 45 * 60

    inicio_pablo = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": FECHA_FUTURA},
        headers=as_user("pablo"),
    )
    assert inicio_pablo.status_code == 200, inicio_pablo.json()
    assert inicio_pablo.json()["current_step"]["step_id"] == p2["step_id"]


@pytest.mark.parametrize(
    "ruta, usuario, hora, extra",
    [
        ("/student-tasks/students/pablo", "madre", "17:00", {"task_date": LUNES}),
        ("/student-tasks/me", "pablo", "17:00", {"task_date": LUNES}),
        ("/classes/1A/tasks", "lucia", "10:00", {"task_date": LUNES}),
        ("/student-tasks/predefined-tasks", "lucia", "17:00", {}),
    ],
)
@pytest.mark.parametrize("duracion", ["OMITIR", None, 0, -15])
def test_todas_las_tareas_requieren_duracion_positiva_obligatoria(
    client, ruta, usuario, hora, extra, duracion
):
    body = {"task_title": "Actividad", "task_start_hour": hora, **extra}
    if duracion != "OMITIR":
        body["task_duration"] = duracion
    respuesta = client.post(ruta, json=body, headers=as_user(usuario))
    assert respuesta.status_code == 422
    assert error_code(respuesta) == 1005


@pytest.mark.parametrize(
    "ruta, usuario, extra",
    [
        ("/student-tasks/students/pablo", "madre", {"task_date": LUNES}),
        ("/student-tasks/students/pablo", "lucia", {"task_date": LUNES}),
        ("/student-tasks/me", "pablo", {"task_date": LUNES}),
        ("/classes/1A/tasks", "lucia", {"task_date": LUNES}),
        ("/student-tasks/predefined-tasks", "lucia", {}),
    ],
)
@pytest.mark.parametrize("hora", ["OMITIR", None])
def test_todas_las_tareas_requieren_hora_de_inicio_obligatoria(
    client, count, ruta, usuario, extra, hora
):
    body = {"task_title": "Actividad", "task_duration": 20, **extra}
    if hora != "OMITIR":
        body["task_start_hour"] = hora
    respuesta = client.post(ruta, json=body, headers=as_user(usuario))
    assert respuesta.status_code == 422
    assert error_code(respuesta) == 1005
    assert count("Tasks") == 0


def test_no_se_puede_iniciar_una_tarea_marcada_como_no_completada(client):
    task_id = _crear_tarea_familia(client, titulo="Ordenar", duracion=20)
    assert client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": LUNES},
        json={"complete": False},
        headers=as_user("pablo"),
    ).status_code == 200

    respuesta = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": LUNES},
        headers=as_user("pablo"),
    )
    assert respuesta.status_code == 422
    assert error_code(respuesta) == 1005
