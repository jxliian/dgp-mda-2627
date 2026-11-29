"""Al reanudar una tarea de hoy se usa la hora de España, no la de la base de datos (UTC)."""
from datetime import datetime, time, timedelta

from sqlalchemy import text

from conftest import as_user


def _ahora_en_espana(engine) -> datetime:
    with engine.connect() as conn:
        return conn.execute(text("SELECT now() AT TIME ZONE 'Europe/Madrid'")).scalar_one()


def _empezar_tarea_de_hoy(client, engine):
    hoy = _ahora_en_espana(engine).date().isoformat()
    creada = client.post(
        "/student-tasks/me",
        json={"task_title": "Leer", "task_date": hoy, "task_start_hour": "20:00", "task_duration": 30},
        headers=as_user("pablo"),
    )
    assert creada.status_code == 201, creada.json()
    task_id = creada.json()["task_id"]
    antes = _ahora_en_espana(engine)
    empezada = client.post(
        f"/student-tasks/me/{task_id}/resume", params={"task_date": hoy}, headers=as_user("pablo")
    )
    assert empezada.status_code == 200, empezada.json()
    despues = _ahora_en_espana(engine)
    agenda = client.get("/student-tasks/me", params={"task_date": hoy}, headers=as_user("pablo"))
    tarea = next(t for t in agenda.json()["tasks"] if t["task_id"] == task_id)
    return tarea["task_start_hour"], antes, despues


def test_la_nueva_hora_de_inicio_es_la_hora_de_espana(client, engine):
    hora, antes, despues = _empezar_tarea_de_hoy(client, engine)
    guardada = datetime.combine(antes.date(), time.fromisoformat(hora))
    # Margen de un segundo por el redondeo; con UTC habría una o dos horas de diferencia.
    assert antes - timedelta(seconds=1) <= guardada <= despues + timedelta(seconds=1)


def test_la_nueva_hora_de_inicio_no_lleva_microsegundos(client, engine):
    hora, _, _ = _empezar_tarea_de_hoy(client, engine)
    assert "." not in hora
