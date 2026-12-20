"""Pausa, reanudación, inicio anticipado, visibilidad por solape y avisos."""
from datetime import date, time
from importlib import import_module

from sqlalchemy import bindparam, text

from conftest import LUNES, as_user, error_code

tasks_db = import_module("proyectFastAPI.tareas alumnos.studs_tasks_db")

FECHA_FUTURA = "2099-01-01"
MARTES = "2026-11-17"


def _crear_tarea(client, title, start_hour, duration, task_date=LUNES):
    response = client.post(
        "/student-tasks/me",
        json={
            "task_title": title,
            "task_date": task_date,
            "task_start_hour": start_hour,
            "task_duration": duration,
        },
        headers=as_user("pablo"),
    )
    assert response.status_code == 201, response.json()
    return response.json()["task_id"]


def _crear_tarea_tutor(client, title, start_hour, duration, task_date=LUNES):
    response = client.post(
        "/student-tasks/students/pablo",
        json={
            "task_title": title,
            "task_date": task_date,
            "task_start_hour": start_hour,
            "task_duration": duration,
        },
        headers=as_user("madre"),
    )
    assert response.status_code == 201, response.json()
    return response.json()["task_id"]


def _crear_tarea_personal(client, title, start_hour, duration, task_date=FECHA_FUTURA):
    response = client.post(
        "/student-tasks/students/pablo",
        json={
            "task_title": title,
            "task_date": task_date,
            "task_start_hour": start_hour,
            "task_duration": duration,
        },
        headers=as_user("lucia"),
    )
    assert response.status_code == 201, response.json()
    return response.json()["task_id"]


def test_pausar_y_reanudar_conserva_tiempo_y_estado(client, engine):
    task_id = _crear_tarea(client, "Lectura", "17:00", 60)
    started = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert started.status_code == 200, started.json()
    assert started.json()["task_status"] == "in_progress"
    assert started.json()["task_started_at"] is not None

    paused = client.post(
        f"/student-tasks/me/{task_id}/pause", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert paused.status_code == 200, paused.json()
    assert paused.json()["task_status"] == "paused"
    assert 0 <= paused.json()["remaining_seconds"] <= 3600

    resumed = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert resumed.status_code == 200, resumed.json()
    assert resumed.json()["skipped"] is False
    assert resumed.json()["remaining_seconds"] == paused.json()["remaining_seconds"]

    with engine.connect() as conn:
        state = conn.execute(
            text(
                "SELECT task_status, task_remaining_seconds, task_started_at FROM stud_task "
                "WHERE stud_usr_fk = 'pablo' AND task_id_fk = :task_id AND task_date = :task_date"
            ),
            {"task_id": task_id, "task_date": LUNES},
        ).one()
    assert state.task_status == "in_progress"
    assert state.task_remaining_seconds == paused.json()["remaining_seconds"]
    assert state.task_started_at is not None


def test_conflicto_tarea_de_tutor_oculta_al_alumno_y_notifica_al_tutor(client, engine):
    task_id = _crear_tarea_tutor(client, "Lectura", "17:00", 60)
    assert client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    ).status_code == 200
    assert client.post(
        f"/student-tasks/me/{task_id}/pause", params={"task_date": LUNES}, headers=as_user("pablo")
    ).status_code == 200
    next_id = _crear_tarea_tutor(client, "Deberes", "17:30", 30)

    resumed = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert resumed.status_code == 200, resumed.json()
    assert resumed.json()["skipped"] is True
    assert resumed.json()["task_finished"] is False
    assert resumed.json()["task_visible"] is False
    assert resumed.json()["moved_to_date"] is None
    assert resumed.json()["tutor_notified"] is True
    assert resumed.json()["staff_notified"] is False

    # La tarea desaparece de la vista del alumno y no se traslada al día siguiente.
    agenda_alumno = client.get("/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo"))
    assert [t["task_id"] for t in agenda_alumno.json()["tasks"]] == [next_id]
    assert client.get(
        "/student-tasks/me", params={"task_date": MARTES}, headers=as_user("pablo")
    ).json()["tasks"] == []

    # El alumno tampoco puede volver a iniciarla mientras siga oculta.
    reintento = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert reintento.status_code == 404
    assert error_code(reintento) == 1021

    # El tutor sigue viéndola marcada como no visible y recibe el aviso.
    agenda_tutor = client.get(
        "/student-tasks/students/pablo", params={"task_date": LUNES}, headers=as_user("madre")
    ).json()["tasks"]
    by_id = {t["task_id"]: t for t in agenda_tutor}
    assert by_id[task_id]["task_visible"] is False
    assert by_id[next_id]["task_visible"] is True

    notifications = client.get("/student-tasks/parents/me/task-notifications", headers=as_user("madre"))
    assert notifications.status_code == 200, notifications.json()
    assert len(notifications.json()["notifications"]) == 1
    assert notifications.json()["notifications"][0]["task_id_fk"] == task_id
    notification_id = notifications.json()["notifications"][0]["notification_id"]
    read = client.patch(
        f"/student-tasks/parents/me/task-notifications/{notification_id}/read",
        headers=as_user("madre"),
    )
    assert read.status_code == 200, read.json()
    assert client.get(
        "/student-tasks/parents/me/task-notifications", headers=as_user("madre")
    ).json()["notifications"] == []

    with engine.connect() as conn:
        state = conn.execute(
            text(
                "SELECT task_finished, task_visible, task_status, task_remaining_seconds FROM stud_task "
                "WHERE stud_usr_fk = 'pablo' AND task_id_fk = :task_id AND task_date = :task_date"
            ),
            {"task_id": task_id, "task_date": LUNES},
        ).one()
    assert state.task_finished is False
    assert state.task_visible is False
    assert state.task_status == "pending"
    assert state.task_remaining_seconds == resumed.json()["remaining_seconds"]
    assert 0 <= state.task_remaining_seconds <= 3600

    # Si el tutor reprograma la hora, la tarea vuelve a ser visible para el alumno.
    reprogramada = client.put(
        f"/student-tasks/students/pablo/{task_id}",
        params={"task_date": LUNES},
        json={
            "task_title": "Lectura",
            "task_date": LUNES,
            "task_start_hour": "18:30",
            "task_duration": 30,
        },
        headers=as_user("madre"),
    )
    assert reprogramada.status_code == 200, reprogramada.json()
    assert reprogramada.json()["task_visible"] is True
    agenda_tras_reprogramar = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    assert [t["task_id"] for t in agenda_tras_reprogramar] == [next_id, task_id]


def test_conflicto_tarea_de_alumno_no_inicia_y_pasa_al_dia_siguiente_a_la_misma_hora(client, monkeypatch):
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(17, 10)},
    )
    task_id = _crear_tarea(client, "Dibujar", "17:00", 30)
    next_id = _crear_tarea(client, "Recoger", "17:30", 20)

    # A las 17:10 dura 30 min (acabaría a las 17:40) -> se solapa con la de las 17:30.
    respuesta = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert respuesta.status_code == 200, respuesta.json()
    datos = respuesta.json()
    assert datos["skipped"] is True
    assert datos["task_status"] == "not_completed"
    assert datos["task_visible"] is True
    assert datos["moved_to_date"] == MARTES
    assert datos["tutor_notified"] is False
    assert datos["staff_notified"] is False

    # Hoy sigue visible para mostrarla destacada (p. ej. en rojo) y marcada como no completada.
    agenda_lunes = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    by_id = {t["task_id"]: t for t in agenda_lunes}
    assert by_id[task_id]["task_status"] == "not_completed"
    assert by_id[task_id]["task_visible"] is True
    assert by_id[task_id]["moved_to_date"] == MARTES
    assert by_id[next_id]["task_status"] == "pending"

    # Al día siguiente aparece pendiente a la misma hora original (17:00:00).
    agenda_martes = client.get(
        "/student-tasks/me", params={"task_date": MARTES}, headers=as_user("pablo")
    ).json()["tasks"]
    assert len(agenda_martes) == 1
    assert agenda_martes[0]["task_id"] == task_id
    assert agenda_martes[0]["task_status"] == "pending"
    assert agenda_martes[0]["task_visible"] is True
    assert agenda_martes[0]["task_start_hour"] == "17:00:00"
    assert agenda_martes[0]["carried_from_date"] == LUNES

    # No genera avisos para tutor ni personal.
    assert client.get(
        "/student-tasks/parents/me/task-notifications", headers=as_user("madre")
    ).json()["notifications"] == []
    assert client.get(
        "/student-tasks/staff/me/task-notifications", headers=as_user("lucia")
    ).json()["notifications"] == []


def test_iniciar_sin_solape_con_la_siguiente_arranca_correctamente(client, monkeypatch):
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(17, 10)},
    )
    task_id = _crear_tarea(client, "Leer", "17:00", 30)
    next_id = _crear_tarea(client, "Cenar", "18:00", 30)

    # 17:10 + 30 min = 17:40 <= 18:00 -> hay margen suficiente.
    respuesta = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert respuesta.status_code == 200, respuesta.json()
    assert respuesta.json()["skipped"] is False
    assert respuesta.json()["task_status"] == "in_progress"
    assert respuesta.json()["task_visible"] is True

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    by_id = {t["task_id"]: t for t in agenda}
    assert by_id[task_id]["task_start_hour"] == "17:10:00"
    assert by_id[next_id]["task_start_hour"] == "18:00:00"


def test_conflicto_tarea_de_clase_oculta_solo_al_alumno_afectado_y_notifica_al_personal(
    client, monkeypatch
):
    assert client.post("/classes/1A/students/ana", headers=as_user("lucia")).status_code == 201
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(10, 15)},
    )
    grupal = client.post(
        "/classes/1A/tasks",
        json={
            "task_title": "Taller",
            "task_date": LUNES,
            "task_start_hour": "10:00",
            "task_duration": 30,
        },
        headers=as_user("lucia"),
    ).json()["task_id"]
    siguiente_pablo = _crear_tarea_personal(client, "Lectura", "10:30", 30, task_date=LUNES)

    # Para Pablo, 10:15 + 30 = 10:45 > 10:30 -> se oculta solo a Pablo y se avisa a Lucía.
    r_pablo = client.post(
        f"/student-tasks/me/{grupal}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert r_pablo.status_code == 200, r_pablo.json()
    assert r_pablo.json()["skipped"] is True
    assert r_pablo.json()["task_visible"] is False
    assert r_pablo.json()["staff_notified"] is True
    assert r_pablo.json()["tutor_notified"] is False

    agenda_pablo = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    ).json()["tasks"]
    assert [t["task_id"] for t in agenda_pablo] == [siguiente_pablo]

    # Ana no tenía tarea solapada y sigue viendo e iniciando la tarea de clase.
    agenda_ana = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("ana")
    ).json()["tasks"]
    assert [t["task_id"] for t in agenda_ana] == [grupal]
    r_ana = client.post(
        f"/student-tasks/me/{grupal}/resume", params={"task_date": LUNES}, headers=as_user("ana")
    )
    assert r_ana.status_code == 200
    assert r_ana.json()["skipped"] is False
    assert r_ana.json()["task_status"] == "in_progress"

    avisos = client.get(
        "/student-tasks/staff/me/task-notifications", headers=as_user("lucia")
    ).json()["notifications"]
    assert len(avisos) == 1
    assert avisos[0]["task_id_fk"] == grupal
    assert avisos[0]["stud_usr_fk"] == "pablo"


def test_iniciar_antes_de_hora_de_inicio_solo_si_la_inmediatamente_anterior_esta_completada(
    client, monkeypatch
):
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(16, 30)},
    )
    t1 = _crear_tarea(client, "Primera", "17:00", 30)
    t2 = _crear_tarea(client, "Segunda", "18:00", 30)

    # Intentar iniciar t2 antes de las 18:00 con t1 pendiente -> bloqueado (400 / 1047).
    bloqueada = client.post(
        f"/student-tasks/me/{t2}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert bloqueada.status_code == 400
    assert error_code(bloqueada) == 1047

    # La primera tarea no tiene anterior -> se puede iniciar antes de su hora y completar.
    iniciada_t1 = client.post(
        f"/student-tasks/me/{t1}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert iniciada_t1.status_code == 200
    assert iniciada_t1.json()["task_status"] == "in_progress"
    assert client.patch(
        f"/student-tasks/me/{t1}/progress",
        params={"task_date": LUNES},
        json={"complete": True},
        headers=as_user("pablo"),
    ).status_code == 200

    # Una vez completada t1, ya puede iniciar t2 antes de las 18:00.
    iniciada_t2 = client.post(
        f"/student-tasks/me/{t2}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert iniciada_t2.status_code == 200, iniciada_t2.json()
    assert iniciada_t2.json()["skipped"] is False
    assert iniciada_t2.json()["task_status"] == "in_progress"


def test_iniciar_antes_de_fecha_de_inicio_exige_completar_la_anterior_y_a_su_hora_no_bloquea(
    client, monkeypatch
):
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(16, 30)},
    )
    t_hoy = _crear_tarea(client, "De hoy", "17:00", 30, task_date=LUNES)
    t_manana = _crear_tarea(client, "De mañana", "17:00", 30, task_date=MARTES)

    # Antes de la fecha de inicio con la tarea de hoy pendiente -> 400 / 1047.
    bloqueada = client.post(
        f"/student-tasks/me/{t_manana}/resume", params={"task_date": MARTES}, headers=as_user("pablo")
    )
    assert bloqueada.status_code == 400
    assert error_code(bloqueada) == 1047

    # Al completar la tarea inmediatamente anterior (la de hoy), puede iniciar la de mañana.
    assert client.patch(
        f"/student-tasks/me/{t_hoy}/progress",
        params={"task_date": LUNES},
        json={"complete": True},
        headers=as_user("pablo"),
    ).status_code == 200
    permitida = client.post(
        f"/student-tasks/me/{t_manana}/resume", params={"task_date": MARTES}, headers=as_user("pablo")
    )
    assert permitida.status_code == 200, permitida.json()
    assert permitida.json()["skipped"] is False
    assert permitida.json()["task_status"] == "in_progress"

    # Y si ya es la hora programada de una tarea posterior, se puede iniciar aunque la anterior siga pendiente.
    t_tarde = _crear_tarea(client, "De tarde", "18:00", 20, task_date=LUNES)
    t_noche = _crear_tarea(client, "De noche", "19:00", 20, task_date=LUNES)
    monkeypatch.setattr(
        tasks_db,
        "_current_school_clock",
        lambda db: {"today": date(2026, 11, 16), "now_time": time(19, 0)},
    )
    en_hora = client.post(
        f"/student-tasks/me/{t_noche}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert t_tarde != t_noche
    assert en_hora.status_code == 200, en_hora.json()
    assert en_hora.json()["task_status"] == "in_progress"


def test_reanudar_no_admite_tareas_sin_hora_y_reprograma_solapes_posteriores(client):
    sin_hora = client.post(
        "/student-tasks/me",
        json={"task_title": "Sin hora", "task_date": LUNES, "task_duration": 20},
        headers=as_user("pablo"),
    )
    assert sin_hora.status_code == 422

    task_id = _crear_tarea(client, "Lectura", "17:00", 30)
    client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    client.post(
        f"/student-tasks/me/{task_id}/pause", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    next_id = _crear_tarea(client, "Deberes", "17:30", 30)
    later_id = _crear_tarea(client, "Preparar mochila", "17:45", 15)

    resumed = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert resumed.status_code == 200, resumed.json()
    assert resumed.json()["skipped"] is False

    agenda = client.get("/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo"))
    assert agenda.status_code == 200, agenda.json()
    by_id = {task["task_id"]: task for task in agenda.json()["tasks"]}
    assert by_id[task_id]["task_start_hour"] == "17:00:00"
    assert by_id[next_id]["task_start_hour"] == "17:30:00"
    assert by_id[later_id]["task_start_hour"] == "18:00:00"


def test_reanudar_no_desplaza_tareas_del_personal_fuera_del_horario_escolar(client, engine):
    task_id = _crear_tarea_personal(client, "Actividad inicial", "09:00", 30)
    started = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": FECHA_FUTURA},
        headers=as_user("pablo"),
    )
    assert started.status_code == 200, started.json()
    paused = client.post(
        f"/student-tasks/me/{task_id}/pause",
        params={"task_date": FECHA_FUTURA},
        headers=as_user("pablo"),
    )
    assert paused.status_code == 200, paused.json()

    siguiente_id = _crear_tarea_personal(client, "Actividad larga", "09:30", 330)
    ultima_id = _crear_tarea_personal(client, "Actividad final", "09:45", 315)
    resumed = client.post(
        f"/student-tasks/me/{task_id}/resume",
        params={"task_date": FECHA_FUTURA},
        headers=as_user("pablo"),
    )

    assert resumed.status_code == 200, resumed.json()
    assert resumed.json()["skipped"] is True
    assert resumed.json()["task_status"] == "pending"
    assert resumed.json()["task_visible"] is False
    assert resumed.json()["staff_notified"] is True
    assert resumed.json()["tutor_notified"] is False

    staff_notices = client.get(
        "/student-tasks/staff/me/task-notifications", headers=as_user("lucia")
    )
    assert staff_notices.status_code == 200, staff_notices.json()
    assert len(staff_notices.json()["notifications"]) == 1
    assert staff_notices.json()["notifications"][0]["task_id_fk"] == task_id
    staff_notification_id = staff_notices.json()["notifications"][0]["notification_id"]
    assert client.patch(
        f"/student-tasks/staff/me/task-notifications/{staff_notification_id}/read",
        headers=as_user("lucia"),
    ).status_code == 200
    assert client.get(
        "/student-tasks/staff/me/task-notifications", headers=as_user("lucia")
    ).json()["notifications"] == []
    assert client.get(
        "/student-tasks/parents/me/task-notifications", headers=as_user("madre")
    ).json()["notifications"] == []

    with engine.connect() as conn:
        schedule = conn.execute(
            text(
                "SELECT task.task_id, COALESCE(assigned.task_scheduled_start_hour, task.task_start_hour) AS start_hour "
                "FROM stud_task assigned JOIN Tasks task ON task.task_id = assigned.task_id_fk "
                "WHERE assigned.stud_usr_fk = 'pablo' AND assigned.task_date = :task_date "
                "AND task.task_id IN :task_ids"
            ).bindparams(bindparam("task_ids", expanding=True)),
            {"task_date": FECHA_FUTURA, "task_ids": [task_id, siguiente_id, ultima_id]},
        ).mappings().all()
    starts = {row["task_id"]: str(row["start_hour"]) for row in schedule}
    assert starts == {task_id: "09:00:00", siguiente_id: "09:30:00", ultima_id: "09:45:00"}
