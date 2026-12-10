"""Pruebas de regresión de seguridad para autenticación, permisos y acceso a datos.

Se apoyan en los usuarios ficticios del fixture de integración. No prueban
limitación de intentos ni caducidad de sesión: esos comportamientos aún no
forman parte del contrato implementado.
"""
import pytest
from sqlalchemy import text

from conftest import LUNES, PASSWORD, as_user, pwd_context


ROLE_PASSWORDS = [
    ("admin", "admin", PASSWORD),
    ("lucia", "staff", PASSWORD),
    ("madre", "parent", PASSWORD),
    ("pablo", "student", "1234"),
]


def create_parent_task(client) -> int:
    """Crea una tarea legítima de la madre para Pablo y devuelve su ID."""
    response = client.post(
        "/student-tasks/students/pablo",
        headers=as_user("madre"),
        json={
            "task_title": "Tarea privada de prueba",
            "task_date": LUNES,
            "task_start_hour": "17:00",
            "task_duration": 30,
        },
    )
    assert response.status_code == 201, response.json()
    return response.json()["task_id"]


@pytest.mark.parametrize("username,role,password", ROLE_PASSWORDS)
def test_ficha_propia_no_expone_hash_ni_token(client, username, role, password):
    response = client.get("/users/me", headers=as_user(username))

    assert response.status_code == 200
    body = response.json()
    assert body["username"] == username
    assert body["role"] == role
    assert "password" not in body
    assert "token" not in body


@pytest.mark.parametrize("username,role,password", ROLE_PASSWORDS)
def test_todas_las_contrasenas_se_guardan_como_hash(client, engine, username, role, password):
    with engine.connect() as conn:
        stored = conn.execute(
            text("SELECT password FROM users WHERE username = :username"),
            {"username": username},
        ).scalar_one()

    assert stored != password
    assert pwd_context.verify(password, stored)


@pytest.mark.parametrize("username,role,password", ROLE_PASSWORDS)
def test_un_token_de_otro_usuario_no_autentica(client, username, role, password):
    response = client.get(
        "/users/me", headers={"Authorization": "Bearer token-de-otra-cuenta"}
    )

    assert response.status_code == 401


@pytest.mark.parametrize(
    "username,role",
    [("lucia", "staff"), ("pedro", "staff"), ("madre", "parent"), ("pablo", "student")],
)
def test_un_usuario_no_admin_no_puede_elevar_su_rol(client, engine, username, role):
    response = client.put(
        f"/users/{role}/{username}",
        headers=as_user(username),
        json={"role": "admin"},
    )

    assert response.status_code == 403
    assert client.get("/users/me", headers=as_user(username)).json()["role"] == role
    with engine.connect() as conn:
        assert conn.execute(
            text("SELECT COUNT(*) FROM Admn WHERE admn_usr = :username"),
            {"username": username},
        ).scalar_one() == 0


@pytest.mark.parametrize(
    "actor,target_role,target_username",
    [
        ("lucia", "student", "pablo"),
        ("madre", "student", "pablo"),
        ("pablo", "student", "ana"),
        ("otra_madre", "student", "pablo"),
    ],
)
def test_no_admin_no_puede_editar_perfil_ajeno(
    client, engine, actor, target_role, target_username
):
    response = client.put(
        f"/users/{target_role}/{target_username}",
        headers=as_user(actor),
        json={"full_name": "Nombre cambiado sin permiso"},
    )

    assert response.status_code == 403
    with engine.connect() as conn:
        full_name = conn.execute(
            text("SELECT full_name FROM users WHERE username = :username"),
            {"username": target_username},
        ).scalar_one()
    assert full_name != "Nombre cambiado sin permiso"


def test_alumno_no_puede_editar_ajustes_de_otro_alumno(client, engine):
    response = client.put(
        "/users/student/ana",
        headers=as_user("pablo"),
        json={"stud_access_task_mod": False},
    )

    assert response.status_code == 403
    with engine.connect() as conn:
        permission = conn.execute(
            text("SELECT stud_access_task_mod FROM Student WHERE stud_usr = 'ana'")
        ).scalar_one()
    assert permission is True


def test_alumno_sin_permiso_de_perfil_no_puede_cambiar_su_avatar(client, engine):
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE Student SET stud_access_profile_mod = FALSE WHERE stud_usr = 'pablo'")
        )
        original_avatar_id = conn.execute(
            text("SELECT avatar_id_fk FROM users WHERE username = 'pablo'")
        ).scalar_one()

    response = client.put(
        "/users/me/avatar",
        headers=as_user("pablo"),
        files={"file": ("profile.jpg", b"\xff\xd8\xffimage\xff\xd9", "image/jpeg")},
    )

    assert response.status_code == 403
    with engine.connect() as conn:
        current_avatar_id = conn.execute(
            text("SELECT avatar_id_fk FROM users WHERE username = 'pablo'")
        ).scalar_one()
    assert current_avatar_id == original_avatar_id


def test_tutor_sin_vinculo_no_puede_borrar_tarea_ajena(client, engine):
    task_id = create_parent_task(client)

    response = client.delete(
        f"/student-tasks/students/pablo/{task_id}",
        params={"task_date": LUNES},
        headers=as_user("otra_madre"),
    )

    assert response.status_code == 403
    with engine.connect() as conn:
        remaining = conn.execute(
            text("SELECT COUNT(*) FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert remaining == 1


def test_sin_sesion_no_se_puede_borrar_tarea(client, engine):
    task_id = create_parent_task(client)

    response = client.delete(
        f"/student-tasks/students/pablo/{task_id}", params={"task_date": LUNES}
    )

    assert response.status_code == 401
    with engine.connect() as conn:
        remaining = conn.execute(
            text("SELECT COUNT(*) FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
    assert remaining == 1


def test_username_con_sintaxis_sql_no_altera_ni_expone_cuentas(client, count):
    response = client.get(
        "/users/student/%27OR1%3D1--", headers=as_user("admin")
    )

    assert response.status_code == 404
    assert count("users") == 7

