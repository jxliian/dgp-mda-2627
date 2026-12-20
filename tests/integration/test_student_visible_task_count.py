"""Pruebas del rango y semántica de stud_access_ntasks_visible."""
import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from conftest import LUNES, as_user


STUDENT_PAYLOAD = {
    "username": "nuevo",
    "full_name": "Nueva Persona",
    "password": "1234",
    "role": "student",
    "stud_access_main_col": "#ffffff",
    "stud_access_sec_col": "#000000",
    "stud_access_pictograms": True,
    "stud_access_contrast": False,
    "stud_access_fontsize": 18,
    "stud_access_filters": True,
    "stud_access_ndays_visible": 7,
    "stud_access_prof_mod": False,
    "stud_access_timebar": True,
    "stud_access_talkback": False,
    "stud_access_profile_mod": True,
    "stud_access_task_mod": True,
    "stud_access_img_pwd": False,
}


@pytest.mark.parametrize("count", [1, 4])
def test_alta_de_alumno_acepta_los_limites_del_ajuste(client, count):
    response = client.post(
        "/users",
        json={**STUDENT_PAYLOAD, "stud_access_ntasks_visible": count},
        headers=as_user("admin"),
    )
    # El endpoint conserva su respuesta estándar 200; el ajuste se consulta
    # en la ficha pública del alumno, no en la respuesta de creación.
    assert response.status_code == 200
    student = client.get("/users/student/nuevo", headers=as_user("admin"))
    assert student.status_code == 200
    assert student.json()["stud_access_ntasks_visible"] == count


@pytest.mark.parametrize("count", [0, 5, None, True])
def test_alta_de_alumno_rechaza_cantidades_fuera_de_uno_a_cuatro(client, count):
    response = client.post(
        "/users",
        json={**STUDENT_PAYLOAD, "stud_access_ntasks_visible": count},
        headers=as_user("admin"),
    )
    assert response.status_code == 422


@pytest.mark.parametrize("count", [1, 4])
def test_modificacion_de_ajuste_acepta_los_limites(client, count):
    response = client.put(
        "/users/student/pablo",
        json={"stud_access_ntasks_visible": count},
        headers=as_user("admin"),
    )
    assert response.status_code == 200
    student = client.get("/users/student/pablo", headers=as_user("admin"))
    assert student.status_code == 200
    assert student.json()["stud_access_ntasks_visible"] == count


@pytest.mark.parametrize("count", [0, 5, None, True])
def test_modificacion_de_ajuste_rechaza_valores_invalidos(client, count):
    response = client.put(
        "/users/student/pablo",
        json={"stud_access_ntasks_visible": count},
        headers=as_user("admin"),
    )
    assert response.status_code == 422


@pytest.mark.parametrize("count", [0, 5])
def test_esquema_sql_rechaza_valores_fuera_de_uno_a_cuatro(engine, count):
    with pytest.raises(IntegrityError):
        with engine.begin() as conn:
            conn.execute(
                text("UPDATE Student SET stud_access_ntasks_visible = :count WHERE stud_usr = 'pablo'"),
                {"count": count},
            )


@pytest.mark.parametrize("visible_count", [1, 4])
def test_la_api_devuelve_todas_las_tareas_aunque_la_paginacion_sea_menor(
    client, visible_count
):
    setting = client.put(
        "/users/student/pablo",
        json={"stud_access_ntasks_visible": visible_count},
        headers=as_user("admin"),
    )
    assert setting.status_code == 200

    created = []
    for number in range(7):
        response = client.post(
            "/student-tasks/students/pablo",
            json={
                "task_title": f"Actividad {number}",
                "task_date": LUNES,
                "task_start_hour": f"{16 + number // 2:02d}:{(number % 2) * 30:02d}",
                "task_duration": 20,
            },
            headers=as_user("madre"),
        )
        assert response.status_code == 201
        created.append(response.json()["task_id"])

    agenda = client.get(
        "/student-tasks/me", params={"task_date": LUNES}, headers=as_user("pablo")
    )
    assert agenda.status_code == 200
    tasks = agenda.json()["tasks"]
    assert len(tasks) == 7
    assert [task["task_id"] for task in tasks] == created
    assert all("task_index" not in task for task in tasks)
