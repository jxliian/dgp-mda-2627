import pytest

from conftest import as_user
from proyectFastAPI.gestion_usuarios.users_mng_db import STUDENT_ACCESS_FIELDS


@pytest.mark.parametrize(
    "path,actor",
    [
        ("/student-links/parents/madre/students", "madre"),
        ("/student-links/staff/lucia/students", "lucia"),
    ],
)
def test_consulta_ajustes_de_alumnos_asociados(client, path, actor):
    response = client.get(path, params={"include_accessibility": "true"}, headers=as_user(actor))
    assert response.status_code == 200
    students = response.json()["students"]
    assert [student["username"] for student in students] == ["pablo"]
    profile = client.get("/users/student/pablo", headers=as_user("admin")).json()
    assert students[0]["accessibility"] == {field: profile[field] for field in STUDENT_ACCESS_FIELDS}

    default_response = client.get(path, headers=as_user(actor))
    assert default_response.status_code == 200
    assert "accessibility" not in default_response.json()["students"][0]


def test_lista_sin_alumnos_con_ajustes(client):
    response = client.get(
        "/student-links/parents/otra_madre/students",
        params={"include_accessibility": "true"},
        headers=as_user("otra_madre"),
    )
    assert response.status_code == 200
    assert response.json()["students"] == []
