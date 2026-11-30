"""Pruebas de integración para marcar tareas como completadas o no completadas por el alumno.

Cubren las seis pruebas de aceptación:
1. El alumno selecciona marcar la tarea como completada o no completada.
2. Al completarla, queda reflejado en la vista del tutor y del personal.
3. Una tarea completada se marca en la vista del alumno y desaparece de su lista al día siguiente.
4. Una tarea no completada se marca en la vista del alumno y se traslada a su agenda al día siguiente.
5. Solo puede marcarse como completada cuando todos los pasos asociados están completados.
6. El indicador de disponibilidad del botón de completar (`can_complete` / `last_step_completed`)
   solo se activa al completarse el último paso (junto con el resto de pasos).
"""
from datetime import date
from importlib import import_module

import pytest
from sqlalchemy import text

from conftest import LUNES, as_user, error_code

tasks_db = import_module("proyectFastAPI.tareas alumnos.studs_tasks_db")

MARTES = "2026-11-17"
MIERCOLES = "2026-11-18"
FECHA_LUNES = date(2026, 11, 16)
FECHA_MARTES = date(2026, 11, 17)


def _crear_tarea_individual(client, usuario, alumno="pablo", fecha=LUNES, hora="17:00", titulo="Tarea"):
    body = {"task_title": titulo, "task_date": fecha, "task_duration": 30}
    if hora is not None:
        body["task_start_hour"] = hora
    respuesta = client.post(
        f"/student-tasks/students/{alumno}",
        json=body,
        headers=as_user(usuario),
    )
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()["task_id"]


def _crear_tarea_de_clase(client, fecha=LUNES, hora="11:00", titulo="Plástica"):
    body = {"task_title": titulo, "task_date": fecha, "task_start_hour": hora, "task_duration": 45}
    respuesta = client.post("/classes/1A/tasks", json=body, headers=as_user("lucia"))
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()["task_id"]


def _crear_paso_individual(client, usuario, task_id, descripcion):
    respuesta = client.post(
        f"/student-tasks/{task_id}/steps",
        json={"step_description": descripcion},
        headers=as_user(usuario),
    )
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()["step_id"]


def _crear_paso_clase(client, task_id, descripcion, clase="1A"):
    respuesta = client.post(
        f"/classes/{clase}/tasks/{task_id}/steps",
        json={"step_description": descripcion},
        headers=as_user("lucia"),
    )
    assert respuesta.status_code == 201, respuesta.json()
    return respuesta.json()["step_id"]


def _progreso(client, alumno, task_id, payload, fecha=LUNES):
    return client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": fecha},
        json=payload,
        headers=as_user(alumno),
    )


def _agenda_alumno(client, alumno, fecha=LUNES):
    respuesta = client.get(
        "/student-tasks/me",
        params={"task_date": fecha},
        headers=as_user(alumno),
    )
    assert respuesta.status_code == 200, respuesta.json()
    return respuesta.json()["tasks"]


def _agenda_como_adulto(client, adulto, alumno="pablo", fecha=LUNES, **filtros):
    respuesta = client.get(
        f"/student-tasks/students/{alumno}",
        params={"task_date": fecha, **filtros},
        headers=as_user(adulto),
    )
    assert respuesta.status_code == 200, respuesta.json()
    return respuesta.json()["tasks"]


# ----------------------------------------- PA 1: completar o marcar como no completada

def test_el_alumno_puede_marcar_una_tarea_como_completada_sin_permiso_de_modificacion(
    client, engine, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE Student SET stud_access_task_mod = FALSE WHERE stud_usr = 'pablo'")
        )
    task_id = _crear_tarea_individual(client, "madre", titulo="Hacer la cama")

    r = _progreso(client, "pablo", task_id, {"complete": True})
    assert r.status_code == 200, r.json()
    datos = r.json()
    assert datos["task_id"] == task_id
    assert datos["task_finished"] is True
    assert datos["task_status"] == "completed"
    assert datos["moved_to_date"] is None
    assert datos["can_complete"] is True

    tareas = _agenda_alumno(client, "pablo", LUNES)
    assert len(tareas) == 1
    assert tareas[0]["task_finished"] is True
    assert tareas[0]["task_status"] == "completed"


def test_el_alumno_puede_seleccionar_completada_o_no_completada_con_task_status(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    task_id = _crear_tarea_individual(client, "madre", titulo="Ordenar juguetes")

    r_no = _progreso(client, "pablo", task_id, {"task_status": "not_completed"})
    assert r_no.status_code == 200, r_no.json()
    assert r_no.json()["task_finished"] is False
    assert r_no.json()["task_status"] == "not_completed"
    assert r_no.json()["moved_to_date"] == MARTES
    assert [t["task_id"] for t in _agenda_alumno(client, "pablo", MARTES)] == [task_id]

    r_si = _progreso(client, "pablo", task_id, {"task_status": "completed"})
    assert r_si.status_code == 200, r_si.json()
    assert r_si.json()["task_finished"] is True
    assert r_si.json()["task_status"] == "completed"
    assert r_si.json()["moved_to_date"] is None
    # Al rectificar y completarla en el mismo día, se retira el traslado automático del día siguiente.
    assert _agenda_alumno(client, "pablo", MARTES) == []


def test_cambiar_de_completada_a_no_completada_el_mismo_dia_traslada_al_dia_siguiente(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    task_id = _crear_tarea_individual(client, "madre", titulo="Leer cuento")

    assert _progreso(client, "pablo", task_id, {"complete": True}).status_code == 200
    assert _agenda_alumno(client, "pablo", MARTES) == []

    r = _progreso(client, "pablo", task_id, {"complete": False})
    assert r.status_code == 200, r.json()
    assert r.json()["task_finished"] is False
    assert r.json()["task_status"] == "not_completed"
    assert r.json()["moved_to_date"] == MARTES

    martes = _agenda_alumno(client, "pablo", MARTES)
    assert len(martes) == 1
    assert martes[0]["task_id"] == task_id
    assert martes[0]["task_status"] == "pending"
    assert martes[0]["carried_from_date"] == LUNES


# ------------------------- PA 2: reflejo en la vista del tutor y del personal asignador

def test_completar_tarea_individual_se_refleja_en_tutor_y_personal(client, monkeypatch):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    tarea_madre = _crear_tarea_individual(client, "madre", hora="17:00", titulo="Merienda")
    tarea_profe = _crear_tarea_individual(client, "lucia", hora="10:00", titulo="Lectura")

    assert _progreso(client, "pablo", tarea_madre, {"complete": True}).status_code == 200
    assert _progreso(client, "pablo", tarea_profe, {"complete": True}).status_code == 200

    for adulto in ("madre", "lucia"):
        completadas = _agenda_como_adulto(client, adulto, finished="true")
        assert {t["task_id"]: t["task_status"] for t in completadas} == {
            tarea_madre: "completed",
            tarea_profe: "completed",
        }
        assert _agenda_como_adulto(client, adulto, finished="false") == []


def test_completar_tarea_de_clase_se_refleja_por_alumno_en_la_vista_del_personal(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    assert client.post("/classes/1A/students/ana", headers=as_user("lucia")).status_code == 201
    task_id = _crear_tarea_de_clase(client)

    assert _progreso(client, "pablo", task_id, {"complete": True}).status_code == 200

    clase = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"][0]
    assert clase["students"] == ["ana", "pablo"]
    assert clase["students_finished"] == ["pablo"]
    assert clase["task_finished"] is False

    assert _agenda_como_adulto(client, "lucia", "pablo")[0]["task_finished"] is True
    assert _agenda_como_adulto(client, "lucia", "ana")[0]["task_finished"] is False

    assert _progreso(client, "ana", task_id, {"complete": True}).status_code == 200
    clase = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"][0]
    assert clase["students_finished"] == ["ana", "pablo"]
    assert clase["task_finished"] is True


# ------------ PA 3: marcada visualmente el día actual y eliminada de la lista al día siguiente

def test_tarea_completada_es_visible_hoy_y_eliminada_de_la_lista_del_alumno_al_dia_siguiente(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    completada = _crear_tarea_individual(client, "madre", hora="16:00", titulo="Completada")
    pendiente = _crear_tarea_individual(client, "madre", hora="18:00", titulo="Pendiente")

    assert _progreso(client, "pablo", completada, {"complete": True}).status_code == 200

    # El mismo día: el alumno la ve marcada visualmente como completada.
    hoy_alumno = _agenda_alumno(client, "pablo", LUNES)
    assert {t["task_id"]: (t["task_finished"], t["task_status"]) for t in hoy_alumno} == {
        completada: (True, "completed"),
        pendiente: (False, "pending"),
    }

    # Al día siguiente: desaparece de la lista del alumno (tanto del lunes como del martes),
    # pero sigue reflejada para tutor y personal.
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_MARTES)
    lunes_alumno_dia_siguiente = _agenda_alumno(client, "pablo", LUNES)
    assert [t["task_id"] for t in lunes_alumno_dia_siguiente] == [pendiente]
    assert _agenda_alumno(client, "pablo", MARTES) == []

    # Tampoco puede volver a modificar esa tarea completada ya eliminada de su lista.
    r_expirada = _progreso(client, "pablo", completada, {"complete": False}, fecha=LUNES)
    assert r_expirada.status_code == 404
    assert error_code(r_expirada) == 1021

    # Tutor y personal siguen viendo el histórico de la tarea completada.
    for adulto in ("madre", "lucia"):
        vista_adulto = _agenda_como_adulto(client, adulto, "pablo", LUNES)
        assert {t["task_id"]: (t["task_finished"], t["task_status"]) for t in vista_adulto} == {
            completada: (True, "completed"),
            pendiente: (False, "pending"),
        }


# --------------- PA 4: tarea no completada marcada visualmente y trasladada al día siguiente

def test_tarea_no_completada_se_marca_visualmente_y_se_traslada_al_dia_siguiente_ordenada(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    t_lunes = _crear_tarea_individual(client, "madre", fecha=LUNES, hora="17:00", titulo="Deberes")
    paso_1 = _crear_paso_individual(client, "madre", t_lunes, "Sacar cuaderno")
    _crear_paso_individual(client, "madre", t_lunes, "Hacer ejercicios")
    # Ya existe una tarea posterior el martes para comprobar el orden cronológico al trasladar.
    t_martes_tarde = _crear_tarea_individual(
        client, "madre", fecha=MARTES, hora="19:00", titulo="Cenar"
    )
    t_martes_antes = _crear_tarea_individual(
        client, "madre", fecha=MARTES, hora="16:00", titulo="Merendar"
    )

    # El alumno marca el primer paso, pero no termina la tarea y la marca como no completada.
    assert _progreso(
        client, "pablo", t_lunes, {"step_id": paso_1, "step_finished": True}
    ).status_code == 200
    r = _progreso(client, "pablo", t_lunes, {"complete": False})
    assert r.status_code == 200, r.json()
    assert r.json()["task_finished"] is False
    assert r.json()["task_status"] == "not_completed"
    assert r.json()["moved_to_date"] == MARTES

    # En el lunes sigue visible marcada como no completada.
    lunes = _agenda_alumno(client, "pablo", LUNES)
    assert len(lunes) == 1
    assert lunes[0]["task_status"] == "not_completed"
    assert lunes[0]["task_finished"] is False
    assert lunes[0]["moved_to_date"] == MARTES

    # En el martes queda trasladada en su posición cronológica (16:00, 17:00, 19:00) y pendiente.
    martes = _agenda_alumno(client, "pablo", MARTES)
    assert [t["task_id"] for t in martes] == [t_martes_antes, t_lunes, t_martes_tarde]
    trasladada = martes[1]
    assert trasladada["task_status"] == "pending"
    assert trasladada["task_finished"] is False
    assert trasladada["carried_from_date"] == LUNES
    assert [s["step_finished"] for s in trasladada["steps"]] == [False, False]

    # Repetir «no completada» no duplica la tarea en el martes.
    assert _progreso(client, "pablo", t_lunes, {"complete": False}).status_code == 200
    assert [t["task_id"] for t in _agenda_alumno(client, "pablo", MARTES)] == [
        t_martes_antes,
        t_lunes,
        t_martes_tarde,
    ]


def test_tarea_de_clase_no_completada_solo_se_traslada_al_alumno_y_no_duplica_clase(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    assert client.post("/classes/1A/students/ana", headers=as_user("lucia")).status_code == 201
    task_id = _crear_tarea_de_clase(client)

    r = _progreso(client, "pablo", task_id, {"complete": False})
    assert r.status_code == 200, r.json()
    assert [t["task_id"] for t in _agenda_alumno(client, "pablo", MARTES)] == [task_id]
    assert _agenda_alumno(client, "ana", MARTES) == []

    # La vista de clase no duplica a pablo.
    clase = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"][0]
    assert clase["students"] == ["ana", "pablo"]
    assert clase["students_finished"] == []
    assert clase["task_finished"] is False

    # Si pablo la completa el martes y ana el lunes, la clase queda completada.
    assert _progreso(client, "ana", task_id, {"complete": True}, fecha=LUNES).status_code == 200
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_MARTES)
    assert _progreso(client, "pablo", task_id, {"complete": True}, fecha=MARTES).status_code == 200

    clase = client.get("/classes/1A/tasks", headers=as_user("lucia")).json()["tasks"][0]
    assert clase["students"] == ["ana", "pablo"]
    assert clase["students_finished"] == ["ana", "pablo"]
    assert clase["task_finished"] is True


# --- PA 5 y PA 6: todos los pasos obligatorios y botón de completar tras último paso

def test_no_se_puede_completar_hasta_cumplir_todos_los_pasos_y_ultimo_paso_habilita_boton(
    client, monkeypatch
):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    task_id = _crear_tarea_individual(client, "madre", titulo="Lavarse los dientes")
    s1 = _crear_paso_individual(client, "madre", task_id, "Echar pasta")
    s2 = _crear_paso_individual(client, "madre", task_id, "Cepillar")
    s3 = _crear_paso_individual(client, "madre", task_id, "Enjuagar")

    # Estado inicial: ningún paso completado -> botón de completar oculto (can_complete=False).
    inicial = _agenda_alumno(client, "pablo", LUNES)[0]
    assert inicial["all_steps_completed"] is False
    assert inicial["last_step_completed"] is False
    assert inicial["can_complete"] is False

    # Intentar completar sin pasos hechos -> 400 (TASK_STEPS_INCOMPLETE).
    r_fail_0 = _progreso(client, "pablo", task_id, {"complete": True})
    assert r_fail_0.status_code == 400
    assert error_code(r_fail_0) == 1045

    # Marcar paso 1 (enviando complete=False como hace el cliente): NO traslada la tarea.
    r_s1 = _progreso(client, "pablo", task_id, {"step_id": s1, "step_finished": True, "complete": False})
    assert r_s1.status_code == 200, r_s1.json()
    assert r_s1.json()["task_status"] == "pending"
    assert r_s1.json()["all_steps_completed"] is False
    assert r_s1.json()["last_step_completed"] is False
    assert r_s1.json()["can_complete"] is False
    assert _agenda_alumno(client, "pablo", MARTES) == []

    # Marcar el último paso (s3) saltándose s2: last_step_completed es True, pero faltan pasos ->
    # can_complete sigue False y completar devuelve 400.
    r_s3 = _progreso(client, "pablo", task_id, {"step_id": s3, "step_finished": True})
    assert r_s3.status_code == 200
    assert r_s3.json()["last_step_completed"] is True
    assert r_s3.json()["all_steps_completed"] is False
    assert r_s3.json()["can_complete"] is False

    r_fail_mid = _progreso(client, "pablo", task_id, {"complete": True})
    assert r_fail_mid.status_code == 400
    assert error_code(r_fail_mid) == 1045

    # Desmarcar s3 y marcar s2 -> todavía falta el último paso (s3).
    assert _progreso(client, "pablo", task_id, {"step_id": s3, "step_finished": False}).status_code == 200
    r_s2 = _progreso(client, "pablo", task_id, {"step_id": s2, "step_finished": True})
    assert r_s2.status_code == 200
    assert r_s2.json()["last_step_completed"] is False
    assert r_s2.json()["can_complete"] is False

    # Completar el último paso (s3) habilita can_complete=True y last_step_completed=True.
    r_s3_ok = _progreso(client, "pablo", task_id, {"step_id": s3, "step_finished": True})
    assert r_s3_ok.status_code == 200
    assert r_s3_ok.json()["all_steps_completed"] is True
    assert r_s3_ok.json()["last_step_completed"] is True
    assert r_s3_ok.json()["can_complete"] is True
    assert r_s3_ok.json()["task_finished"] is False

    # Ahora sí se puede marcar como completada.
    r_done = _progreso(client, "pablo", task_id, {"complete": True})
    assert r_done.status_code == 200
    assert r_done.json()["task_finished"] is True
    assert r_done.json()["task_status"] == "completed"

    # Si se desmarca un paso de una tarea ya completada, vuelve a pendiente.
    r_undo = _progreso(client, "pablo", task_id, {"step_id": s2, "step_finished": False})
    assert r_undo.status_code == 200
    assert r_undo.json()["task_finished"] is False
    assert r_undo.json()["task_status"] == "pending"
    assert r_undo.json()["can_complete"] is False


def test_marcar_ultimo_paso_y_completar_en_una_sola_peticion_es_atomico(client, monkeypatch):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    task_id = _crear_tarea_individual(client, "madre", titulo="Preparar mochila")
    s1 = _crear_paso_individual(client, "madre", task_id, "Meter cuaderno")
    s2 = _crear_paso_individual(client, "madre", task_id, "Cerrar cremallera")

    # Si falta s1, intentar marcar s2 y completar a la vez falla y hace rollback de s2.
    r_fail = _progreso(
        client, "pablo", task_id, {"step_id": s2, "step_finished": True, "complete": True}
    )
    assert r_fail.status_code == 400
    assert error_code(r_fail) == 1045
    pasos = _agenda_alumno(client, "pablo", LUNES)[0]["steps"]
    assert [p["step_finished"] for p in pasos] == [False, False]

    # Una vez hecho s1, marcar s2 y completar a la vez funciona atómicamente.
    assert _progreso(client, "pablo", task_id, {"step_id": s1, "step_finished": True}).status_code == 200
    r_ok = _progreso(
        client, "pablo", task_id, {"step_id": s2, "step_finished": True, "complete": True}
    )
    assert r_ok.status_code == 200
    assert r_ok.json()["task_finished"] is True
    assert r_ok.json()["task_status"] == "completed"
    assert [p["step_finished"] for p in r_ok.json()["steps"]] == [True, True]


def test_el_progreso_de_pasos_en_tarea_de_clase_es_independiente_por_alumno(client, monkeypatch):
    monkeypatch.setattr(tasks_db, "_today", lambda: FECHA_LUNES)
    assert client.post("/classes/1A/students/ana", headers=as_user("lucia")).status_code == 201
    task_id = _crear_tarea_de_clase(client)
    s1 = _crear_paso_clase(client, task_id, "Coger pincel")
    s2 = _crear_paso_clase(client, task_id, "Pintar dibujo")

    assert _progreso(client, "pablo", task_id, {"step_id": s1, "step_finished": True}).status_code == 200
    assert _progreso(client, "pablo", task_id, {"step_id": s2, "step_finished": True}).status_code == 200
    assert _progreso(client, "pablo", task_id, {"complete": True}).status_code == 200

    # Ana sigue teniendo sus pasos pendientes y no puede completar todavía.
    tarea_ana = _agenda_alumno(client, "ana", LUNES)[0]
    assert [p["step_finished"] for p in tarea_ana["steps"]] == [False, False]
    assert tarea_ana["can_complete"] is False
    r_ana_fail = _progreso(client, "ana", task_id, {"complete": True})
    assert r_ana_fail.status_code == 400
    assert error_code(r_ana_fail) == 1045

    # El personal ve el progreso real de pasos de cada alumno por separado.
    vista_pablo = _agenda_como_adulto(client, "lucia", "pablo")[0]
    vista_ana = _agenda_como_adulto(client, "lucia", "ana")[0]
    assert [p["step_finished"] for p in vista_pablo["steps"]] == [True, True]
    assert [p["step_finished"] for p in vista_ana["steps"]] == [False, False]


# ----------------------------------------- Seguridad, permisos y validación de entrada

def test_progreso_requiere_sesion(client):
    task_id = _crear_tarea_individual(client, "madre")
    r = client.patch(
        f"/student-tasks/me/{task_id}/progress",
        params={"task_date": LUNES},
        json={"complete": True},
    )
    assert r.status_code == 401
    assert error_code(r) == 1002


@pytest.mark.parametrize("usuario", ["admin", "lucia", "madre"])
def test_solo_el_alumno_puede_registrar_progreso(client, usuario):
    task_id = _crear_tarea_individual(client, "madre")
    r = _progreso(client, usuario, task_id, {"complete": True})
    assert r.status_code == 403
    assert error_code(r) == 1017


def test_el_alumno_no_puede_registrar_progreso_en_tareas_ajenas_o_pasos_ajenos(client):
    task_pablo = _crear_tarea_individual(client, "madre", alumno="pablo", titulo="De pablo")
    otra_tarea = _crear_tarea_individual(client, "madre", alumno="pablo", titulo="Otra")
    paso_ajeno = _crear_paso_individual(client, "madre", otra_tarea, "Paso de otra tarea")

    # Ana no tiene asignada task_pablo.
    r_ajena = _progreso(client, "ana", task_pablo, {"complete": True})
    assert r_ajena.status_code == 404
    assert error_code(r_ajena) == 1021

    # Fecha distinta a la de la tarea.
    r_fecha = _progreso(client, "pablo", task_pablo, {"complete": True}, fecha=MARTES)
    assert r_fecha.status_code == 404
    assert error_code(r_fecha) == 1021

    # Paso que pertenece a otra tarea.
    r_paso = _progreso(client, "pablo", task_pablo, {"step_id": paso_ajeno, "step_finished": True})
    assert r_paso.status_code == 404
    assert error_code(r_paso) == 1021


@pytest.mark.parametrize(
    "payload, estado_esperado, codigo_esperado",
    [
        ({}, 400, 1012),
        ({"step_id": 1}, 422, 1005),
        ({"step_finished": True}, 422, 1005),
        ({"complete": True, "task_status": "not_completed"}, 422, 1005),
        ({"complete": False, "task_status": "completed"}, 422, 1005),
        ({"complete": "si"}, 422, 1005),
        ({"task_status": "inventado"}, 422, 1005),
        ({"campo_extra": 1}, 422, 1005),
    ],
)
def test_progreso_rechaza_cuerpos_invalidos(client, payload, estado_esperado, codigo_esperado):
    task_id = _crear_tarea_individual(client, "madre")
    r = _progreso(client, "pablo", task_id, payload)
    assert r.status_code == estado_esperado
    assert error_code(r) == codigo_esperado
