from datetime import date, datetime, time, timedelta

from sqlalchemy import bindparam, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..errors import CatalogError, ErrorCode, success_response
from ..task_schedule import (
    ensure_no_task_overlap,
    lock_student_agendas,
    validate_task_schedule,
)

SCHOOL_START = time(9, 0)
SCHOOL_END = time(15, 0)
# Zona horaria del centro. La base de datos trabaja en UTC, así que la hora
# actual se pide siempre convertida a la hora de España.
SCHOOL_TIMEZONE = "Europe/Madrid"

# Una tarea cuenta como terminada cuando la han completado todos los alumnos que la tienen.
# El estado de cada alumno está en stud_task.task_finished.
TASK_FINISHED_SQL = (
    "COALESCE((SELECT bool_and(per_student.done) FROM ("
    "SELECT bool_or(progress.task_finished) AS done "
    "FROM stud_task progress "
    "WHERE progress.task_id_fk = Tasks.task_id "
    "GROUP BY progress.stud_usr_fk"
    ") AS per_student), FALSE)"
)

# Estado efectivo de una asignación de alumno, compatible con actualizaciones directas de task_finished
# y con los estados de ejecución/pausa (pending, in_progress, paused, completed, not_completed).
EFFECTIVE_TASK_STATUS_SQL = (
    "CASE "
    "WHEN assigned.task_finished THEN 'completed' "
    "ELSE assigned.task_status "
    "END"
)


def _today() -> date:
    """Devuelve la fecha actual; se encapsula para facilitar pruebas deterministas."""
    return date.today()


def _current_school_clock(db: Session) -> dict:
    """Devuelve la fecha y hora actuales del centro en la zona horaria de España."""
    return dict(
        db.execute(
            text(
                "SELECT local_now::date AS today, local_now::time AS now_time FROM "
                "(SELECT date_trunc('second', now() AT TIME ZONE :timezone) AS local_now) AS clock"
            ),
            {"timezone": SCHOOL_TIMEZONE},
        ).mappings().one()
    )


def _task_image_url(task_id: int, has_image: bool) -> str | None:
    """Construye la ruta de descarga cuando la tarea tiene una imagen guardada."""
    return f"/student-tasks/{task_id}/image" if has_image else None


def _attach_task_image_fields(task: dict) -> dict:
    """Reemplaza la bandera interna has_image por image_url manteniendo task_image_alt_text."""
    has_image = bool(task.pop("has_image", False))
    task["image_url"] = _task_image_url(task["task_id"], has_image)
    task.setdefault("task_image_alt_text", None)
    task.setdefault("task_is_predefined", False)
    task.setdefault("task_category", None)
    return task


def _step_image_url(task_id: int, step_id: int, has_image: bool) -> str | None:
    """Construye la ruta de descarga cuando el paso tiene una imagen guardada."""
    return f"/student-tasks/{task_id}/steps/{step_id}/image" if has_image else None


def _serialize_step_row(row: dict, task_id: int | None = None) -> dict:
    """Normaliza los metadatos públicos de un paso incluyendo su imagen si existe."""
    resolved_task_id = task_id if task_id is not None else row["generic_task_id_fk"]
    step_id = row["step_id"]
    payload = {
        "step_id": step_id,
        "step_description": row["step_description"],
        "step_pictogram_id": row["step_pictogram_id"],
        "step_pictogram_alt_text": row["step_pictogram_alt_text"],
        "image_url": _step_image_url(resolved_task_id, step_id, bool(row["has_image"])),
        "step_image_alt_text": row["step_image_alt_text"],
        "step_finished": bool(row["step_finished"]),
        "step_index": row["step_index"],
        "step_is_predefined": bool(row.get("step_is_predefined", False)),
        "step_category": row.get("step_category"),
    }
    if "generic_task_id_fk" in row and task_id is None:
        payload["generic_task_id_fk"] = row["generic_task_id_fk"]
    return payload


def _load_steps_for_student(
    db: Session,
    student_username: str,
    task_date: date,
    task_ids: list[int],
) -> dict[int, list[dict]]:
    """Carga los pasos ordenados con el progreso individual del alumno para esa fecha."""
    if not task_ids:
        return {}
    step_rows = db.execute(
        text(
            "SELECT step.step_id, step.step_description, step.step_pictogram_id, step.step_pictogram_alt_text, "
            "(step.step_image IS NOT NULL) AS has_image, step.step_image_alt_text, "
            "COALESCE(progress.step_finished, step.step_finished, FALSE) AS step_finished, "
            "step.step_index, step.generic_task_id_fk "
            "FROM Steps step "
            "LEFT JOIN stud_step progress "
            "ON progress.step_id_fk = step.step_id "
            "AND progress.stud_usr_fk = :student_username "
            "AND progress.task_date = :task_date "
            "WHERE step.generic_task_id_fk IN :task_ids "
            "ORDER BY step.generic_task_id_fk, step.step_index NULLS LAST, step.step_id"
        ).bindparams(bindparam("task_ids", expanding=True)),
        {
            "task_ids": task_ids,
            "student_username": student_username,
            "task_date": task_date,
        },
    ).mappings().all()
    steps_by_task: dict[int, list[dict]] = {task_id: [] for task_id in task_ids}
    for step in step_rows:
        task_id = step["generic_task_id_fk"]
        steps_by_task[task_id].append(_serialize_step_row(dict(step), task_id=task_id))
    return steps_by_task


def _enrich_task_progress_fields(task: dict, steps: list[dict]) -> dict:
    """Añade pasos e indicadores de progreso, temporizador y traslado a una tarea."""
    all_steps_completed = all(step["step_finished"] for step in steps)
    last_step_completed = True if not steps else bool(steps[-1]["step_finished"])
    task["steps"] = steps
    task["first_step"] = steps[0] if steps else None
    task["has_timer"] = bool(
        task.get("task_duration") is not None and task["task_duration"] > 0
    )
    task["all_steps_completed"] = all_steps_completed
    task["last_step_completed"] = last_step_completed
    task["can_complete"] = all_steps_completed and last_step_completed
    task["moved_to_date"] = (
        task["task_date"] + timedelta(days=1)
        if task["task_status"] == "not_completed"
        else None
    )
    return task

# Rol de quien creó la tarea, deducido de la tabla de especialización en la que está.
# Si la cuenta ya no existe, el rol queda vacío (NULL).
CREATOR_ROLE_SQL = (
    "CASE "
    "WHEN EXISTS (SELECT 1 FROM Staff WHERE staff_usr = task.task_creator) THEN 'staff' "
    "WHEN EXISTS (SELECT 1 FROM Parents WHERE par_usr = task.task_creator) THEN 'parent' "
    "WHEN EXISTS (SELECT 1 FROM Student WHERE stud_usr = task.task_creator) THEN 'student' "
    "WHEN EXISTS (SELECT 1 FROM Admn WHERE admn_usr = task.task_creator) THEN 'admin' "
    "END"
)


def _has_student_relationship(
    db: Session, creator_role: str, creator_username: str, student_username: str
) -> bool:
    """Comprueba relación parent directa o relación staff por una clase compartida."""
    if creator_role == "parent":
        query = text(
            "SELECT 1 FROM par_stud "
            "WHERE par_usr_fk = :creator_username AND stud_usr_fk = :student_username"
        )
    elif creator_role == "staff":
        query = text(
            "SELECT 1 FROM class_staff teaching "
            "JOIN class_stud enrollment "
            "ON enrollment.class_name_fk = teaching.class_name_fk "
            "WHERE teaching.staff_usr_fk = :creator_username "
            "AND enrollment.stud_usr_fk = :student_username"
        )
    else:
        return False
    return db.execute(
        query,
        {"creator_username": creator_username, "student_username": student_username},
    ).scalar_one_or_none() is not None


def _assigned_student_relationship_sql(creator_role: str) -> str:
    """Devuelve la subconsulta que valida la relación con una tarea asignada."""
    if creator_role == "parent":
        return (
            "EXISTS (SELECT 1 FROM par_stud links "
            "WHERE links.par_usr_fk = :creator_username "
            "AND links.stud_usr_fk = assigned.stud_usr_fk)"
        )
    if creator_role == "staff":
        return (
            "EXISTS (SELECT 1 FROM class_stud enrollment "
            "JOIN class_staff teaching "
            "ON teaching.class_name_fk = enrollment.class_name_fk "
            "WHERE enrollment.stud_usr_fk = assigned.stud_usr_fk "
            "AND teaching.staff_usr_fk = :creator_username)"
        )
    raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)


def list_student_tasks(
    db: Session,
    requester_role: str,
    requester_username: str,
    student_username: str,
    task_date: date,
    class_name: str | None = None,
    finished: bool | None = None,
    creator_role: str | None = None,
) -> dict:
    """Lista por fecha las tareas del alumno, con filtros opcionales por clase,
    estado y rol del creador."""
    if requester_role == "student":
        if requester_username != student_username:
            raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)
        student_exists = db.execute(
            text("SELECT 1 FROM Student WHERE stud_usr = :username"),
            {"username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
    elif requester_role in {"staff", "parent"}:
        student_exists = db.execute(
            text(
                "SELECT 1 FROM users account JOIN Student profile "
                "ON profile.stud_usr = account.username "
                "WHERE account.username = :student_username"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
        if not _has_student_relationship(
            db, requester_role, requester_username, student_username
        ):
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_ASSOCIATED)
    else:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)

    # La agenda necesita conocer el recreo de la clase incluso si ese día no
    # hay tareas, para que el frontend pueda ubicar el marcador temporal.
    class_info = db.execute(
        text(
            "SELECT school_class.class_name, school_class.class_break_time "
            "FROM class_stud enrollment JOIN Class school_class "
            "ON school_class.class_name = enrollment.class_name_fk "
            "WHERE enrollment.stud_usr_fk = :student_username"
        ),
        {"student_username": student_username},
    ).mappings().first()

    # Filtros opcionales (SCRUM-692). Solo se añaden a la consulta los que se piden.
    conditions = []
    parameters: dict = {"student_username": student_username, "task_date": task_date}
    student_visibility_filter = ""
    if requester_role == "student":
        student_visibility_filter = " AND assigned.task_visible IS TRUE"
    if class_name is not None:
        conditions.append("listed.class_name_fk = :class_name")
        parameters["class_name"] = class_name
    if finished is not None:
        conditions.append("listed.task_finished = :finished")
        parameters["finished"] = finished
    if creator_role is not None:
        conditions.append("listed.creator_role = :creator_role")
        parameters["creator_role"] = creator_role
    filters = "".join(f" AND {condition}" for condition in conditions)

    rows = db.execute(
        text(
            "SELECT * FROM ("
            "SELECT task.task_id, task.task_title, "
            "task.task_pictogram_id, task.task_pictogram_alt_text, "
            "(task.task_image IS NOT NULL) AS has_image, task.task_image_alt_text, "
            "COALESCE(assigned.task_scheduled_start_hour, task.task_start_hour) AS task_start_hour, "
            "task.task_duration, task.task_creator, assigned.task_finished, assigned.task_visible, "
            f"{EFFECTIVE_TASK_STATUS_SQL} AS task_status, "
            "assigned.task_remaining_seconds, assigned.task_started_at, "
            "assigned.carried_from_date, "
            "task.alt_task_id_fk, assigned.task_date, "
            "assigned.class_name_fk, "
            f"{CREATOR_ROLE_SQL} AS creator_role "
            "FROM stud_task assigned JOIN Tasks task "
            "ON task.task_id = assigned.task_id_fk "
            "WHERE assigned.stud_usr_fk = :student_username "
            "AND assigned.task_date = :task_date"
            f"{student_visibility_filter}"
            ") AS listed "
            f"WHERE TRUE{filters} "
            "ORDER BY listed.task_start_hour, listed.task_id"
        ),
        parameters,
    ).mappings().all()
    tasks = [_attach_task_image_fields(dict(row)) for row in rows]
    task_ids = [task["task_id"] for task in tasks]
    steps_by_task = _load_steps_for_student(db, student_username, task_date, task_ids)
    for task in tasks:
        _enrich_task_progress_fields(task, steps_by_task.get(task["task_id"], []))
    return success_response(
        stud_usr_fk=student_username,
        task_date=task_date,
        class_name=class_info["class_name"] if class_info else None,
        class_break_time=class_info["class_break_time"] if class_info else None,
        tasks=tasks,
    )


def update_student_task_progress(
    db: Session,
    student_username: str,
    task_id: int,
    task_date: date,
    step_id: int | None = None,
    step_finished: bool | None = None,
    complete: bool | None = None,
    task_status: str | None = None,
) -> dict:
    """Actualiza el progreso de pasos y el estado completada/no completada del alumno."""
    if (step_id is None) != (step_finished is None):
        raise CatalogError(ErrorCode.INVALID_REQUEST)
    if complete is not None and task_status is not None:
        if (complete is True and task_status != "completed") or (
            complete is False and task_status != "not_completed"
        ):
            raise CatalogError(ErrorCode.INVALID_REQUEST)

    target_status: str | None
    if task_status is not None:
        target_status = task_status
    elif complete is True:
        target_status = "completed"
    elif complete is False and step_id is None:
        target_status = "not_completed"
    else:
        target_status = None

    if step_id is None and target_status is None:
        raise CatalogError(ErrorCode.NO_UPDATE_FIELDS)

    try:
        student_exists = db.execute(
            text("SELECT stud_usr FROM Student WHERE stud_usr = :username FOR UPDATE"),
            {"username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)

        existing = db.execute(
            text(
                "SELECT task.task_id, task.task_title, task.task_pictogram_id, task.task_pictogram_alt_text, "
                "(task.task_image IS NOT NULL) AS has_image, task.task_image_alt_text, "
                "COALESCE(assigned.task_scheduled_start_hour, task.task_start_hour) AS task_start_hour, "
                "task.task_start_hour AS base_start_hour, "
                "task.task_duration, task.task_creator, task.alt_task_id_fk, "
                "assigned.task_date, assigned.class_name_fk, "
                "assigned.task_finished, assigned.task_visible, "
                f"{EFFECTIVE_TASK_STATUS_SQL} AS task_status, "
                "assigned.task_remaining_seconds, assigned.task_started_at, "
                "assigned.completed_date, assigned.carried_from_date, "
                f"{CREATOR_ROLE_SQL} AS creator_role "
                "FROM stud_task assigned "
                "JOIN Tasks task ON task.task_id = assigned.task_id_fk "
                "WHERE assigned.stud_usr_fk = :student_username "
                "AND assigned.task_id_fk = :task_id "
                "AND assigned.task_date = :task_date "
                "FOR UPDATE OF assigned, task"
            ),
            {
                "student_username": student_username,
                "task_id": task_id,
                "task_date": task_date,
            },
        ).mappings().first()
        if existing is None or not existing["task_visible"]:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        today = _today()

        if step_id is not None:
            step_exists = db.execute(
                text(
                    "SELECT step_id FROM Steps "
                    "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                ),
                {"step_id": step_id, "task_id": task_id},
            ).scalar_one_or_none()
            if step_exists is None:
                raise CatalogError(ErrorCode.TASK_NOT_FOUND)
            db.execute(
                text(
                    "INSERT INTO stud_step (stud_usr_fk, step_id_fk, task_date, step_finished) "
                    "VALUES (:student_username, :step_id, :task_date, :step_finished) "
                    "ON CONFLICT (stud_usr_fk, step_id_fk, task_date) "
                    "DO UPDATE SET step_finished = EXCLUDED.step_finished"
                ),
                {
                    "student_username": student_username,
                    "step_id": step_id,
                    "task_date": task_date,
                    "step_finished": step_finished,
                },
            )

        steps = _load_steps_for_student(db, student_username, task_date, [task_id]).get(
            task_id, []
        )
        all_steps_completed = all(step["step_finished"] for step in steps)

        new_finished = bool(existing["task_finished"])
        new_status = existing["task_status"]
        new_completed_date = existing["completed_date"]
        new_started_at = existing["task_started_at"]
        next_date = task_date + timedelta(days=1)

        if target_status == "completed":
            if not all_steps_completed:
                raise CatalogError(ErrorCode.TASK_STEPS_INCOMPLETE)
            new_finished = True
            new_status = "completed"
            new_completed_date = today
            new_started_at = None
            db.execute(
                text(
                    "UPDATE stud_task "
                    "SET task_finished = TRUE, task_status = 'completed', "
                    "task_started_at = NULL, completed_date = :completed_date "
                    "WHERE stud_usr_fk = :student_username "
                    "AND task_id_fk = :task_id "
                    "AND task_date = :task_date"
                ),
                {
                    "completed_date": new_completed_date,
                    "student_username": student_username,
                    "task_id": task_id,
                    "task_date": task_date,
                },
            )
            removed_rollover = db.execute(
                text(
                    "DELETE FROM stud_task "
                    "WHERE stud_usr_fk = :student_username "
                    "AND task_id_fk = :task_id "
                    "AND task_date = :next_date "
                    "AND carried_from_date = :task_date "
                    "AND task_finished IS FALSE"
                ),
                {
                    "student_username": student_username,
                    "task_id": task_id,
                    "next_date": next_date,
                    "task_date": task_date,
                },
            )
            if removed_rollover.rowcount:
                db.execute(
                    text(
                        "DELETE FROM stud_step "
                        "WHERE stud_usr_fk = :student_username "
                        "AND task_date = :next_date "
                        "AND step_id_fk IN ("
                        "SELECT step_id FROM Steps WHERE generic_task_id_fk = :task_id"
                        ")"
                    ),
                    {
                        "student_username": student_username,
                        "next_date": next_date,
                        "task_id": task_id,
                    },
                )
        elif target_status == "not_completed":
            new_finished = False
            new_status = "not_completed"
            new_completed_date = None
            new_started_at = None
            db.execute(
                text(
                    "UPDATE stud_task "
                    "SET task_finished = FALSE, task_status = 'not_completed', "
                    "task_started_at = NULL, completed_date = NULL "
                    "WHERE stud_usr_fk = :student_username "
                    "AND task_id_fk = :task_id "
                    "AND task_date = :task_date"
                ),
                {
                    "student_username": student_username,
                    "task_id": task_id,
                    "task_date": task_date,
                },
            )
            already_scheduled = db.execute(
                text(
                    "SELECT 1 FROM stud_task "
                    "WHERE stud_usr_fk = :student_username "
                    "AND task_id_fk = :task_id "
                    "AND task_date = :next_date "
                    "LIMIT 1"
                ),
                {
                    "student_username": student_username,
                    "task_id": task_id,
                    "next_date": next_date,
                },
            ).scalar_one_or_none()
            if already_scheduled is None:
                db.execute(
                    text(
                        "INSERT INTO stud_task "
                        "(stud_usr_fk, task_id_fk, task_date, "
                        "class_name_fk, task_finished, task_status, completed_date, carried_from_date) "
                        "VALUES (:student_username, :task_id, :task_date, "
                        ":class_name_fk, FALSE, 'pending', NULL, :carried_from_date)"
                    ),
                    {
                        "student_username": student_username,
                        "task_id": task_id,
                        "task_date": next_date,
                        "class_name_fk": existing["class_name_fk"],
                        "carried_from_date": task_date,
                    },
                )
        elif new_finished and not all_steps_completed:
            new_finished = False
            new_status = "pending"
            new_completed_date = None
            new_started_at = None
            db.execute(
                text(
                    "UPDATE stud_task "
                    "SET task_finished = FALSE, task_status = 'pending', "
                    "task_started_at = NULL, completed_date = NULL "
                    "WHERE stud_usr_fk = :student_username "
                    "AND task_id_fk = :task_id "
                    "AND task_date = :task_date"
                ),
                {
                    "student_username": student_username,
                    "task_id": task_id,
                    "task_date": task_date,
                },
            )

        task_payload = {
            "task_id": existing["task_id"],
            "task_title": existing["task_title"],
            "task_pictogram_id": existing["task_pictogram_id"],
            "task_pictogram_alt_text": existing["task_pictogram_alt_text"],
            "image_url": _task_image_url(existing["task_id"], bool(existing["has_image"])),
            "task_image_alt_text": existing["task_image_alt_text"],
            "task_start_hour": existing["task_start_hour"],
            "task_duration": existing["task_duration"],
            "task_creator": existing["task_creator"],
            "creator_role": existing["creator_role"],
            "task_finished": new_finished,
            "task_visible": bool(existing["task_visible"]),
            "task_status": new_status,
            "task_remaining_seconds": existing["task_remaining_seconds"],
            "task_started_at": new_started_at,
            "carried_from_date": existing["carried_from_date"],
            "alt_task_id_fk": existing["alt_task_id_fk"],
            "task_date": existing["task_date"],
            "class_name_fk": existing["class_name_fk"],
        }
        _enrich_task_progress_fields(task_payload, steps)
        db.commit()
        return success_response(stud_usr_fk=student_username, **task_payload)
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def create_task(
    db: Session,
    creator_role: str,
    creator_username: str,
    student_username: str,
    task_title: str,
    task_date: date,
    task_start_hour: time,
    task_duration: int,
    alt_task_id_fk: int | None,
    task_pictogram_id: int | None = None,
    task_pictogram_alt_text: str | None = None,
) -> dict:
    """Crea una tarea asociada al usuario autorizado que la solicita."""
    if creator_role not in {"staff", "parent", "student"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)
    if creator_role == "student" and student_username != creator_username:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    validate_task_schedule(creator_role, task_start_hour, task_duration)

    if creator_role == "student":
        task_permission = db.execute(
            text(
                "SELECT stud_access_task_mod FROM Student "
                "WHERE stud_usr = :student_username FOR UPDATE"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if task_permission is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
        if task_permission is not True:
            raise CatalogError(ErrorCode.STUDENT_TASK_MODIFICATION_DENIED)
        predefined_only = db.execute(
            text("SELECT stud_access_predefined_tasks FROM Student WHERE stud_usr = :student_username"),
            {"student_username": student_username},
        ).scalar_one()
        if predefined_only:
            raise CatalogError(ErrorCode.STUDENT_PREDEFINED_ONLY)
    else:
        student_exists = db.execute(
            text(
                "SELECT 1 FROM users AS account JOIN Student AS student_profile "
                "ON student_profile.stud_usr = account.username "
                "WHERE account.username = :student_username"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)

        if not _has_student_relationship(db, creator_role, creator_username, student_username):
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_ASSOCIATED)

    if alt_task_id_fk is not None:
        alt_task_exists = db.execute(
            text("SELECT 1 FROM Alt_Tasks WHERE alt_task_id = :alt_task_id_fk"),
            {"alt_task_id_fk": alt_task_id_fk},
        ).scalar_one_or_none()
        if alt_task_exists is None:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_NOT_FOUND)
        alt_task_assigned = db.execute(
            text("SELECT 1 FROM Tasks WHERE alt_task_id_fk = :alt_task_id_fk"),
            {"alt_task_id_fk": alt_task_id_fk},
        ).scalar_one_or_none()
        if alt_task_assigned is not None:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED)

    try:
        lock_student_agendas(db, [student_username])
        task = db.execute(
            text(
                "INSERT INTO Tasks "
                "(task_title, task_pictogram_id, task_pictogram_alt_text, task_start_hour, task_duration, task_creator, alt_task_id_fk) "
                "VALUES (:task_title, :task_pictogram_id, :task_pictogram_alt_text, :task_start_hour, :task_duration, :creator_username, :alt_task_id_fk) "
                "RETURNING task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
                "(task_image IS NOT NULL) AS has_image, task_image_alt_text, "
                "task_start_hour, task_duration, task_creator, "
                "FALSE AS task_finished, alt_task_id_fk"
            ),
            {
                "task_title": task_title,
                "task_pictogram_id": task_pictogram_id,
                "task_pictogram_alt_text": task_pictogram_alt_text if task_pictogram_id is not None else None,
                "task_start_hour": task_start_hour,
                "task_duration": task_duration,
                "creator_username": creator_username,
                "alt_task_id_fk": alt_task_id_fk,
            },
        ).mappings().one()
        db.execute(
            text("INSERT INTO Generic_Task (task_id_fk) VALUES (:task_id)"),
            {"task_id": task["task_id"]},
        )
        db.execute(
            text(
                "INSERT INTO stud_task (stud_usr_fk, task_id_fk, task_date) "
                "VALUES (:student_username, :task_id, :task_date)"
            ),
            {
                "task_id": task["task_id"],
                "student_username": student_username,
                "task_date": task_date,
            },
        )
        db.commit()
        return success_response(
            **_attach_task_image_fields(dict(task)),
            task_visible=True,
            stud_usr_fk=student_username,
            task_date=task_date,
        )
    except IntegrityError as exc:
        db.rollback()
        constraint = getattr(getattr(exc.orig, "diag", None), "constraint_name", "") or ""
        if "alt_task_id_fk" in constraint:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED) from exc
        raise
    except Exception:
        db.rollback()
        raise


def set_alternative_task(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    alt_task_id_fk: int | None,
) -> dict:
    """Actualiza la alternativa de una tarea principal creada por el staff o tutor."""
    if creator_role not in {"staff", "parent"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)

    assigned_student_relationship = _assigned_student_relationship_sql(creator_role)
    task_exists = db.execute(
        text(
            "SELECT 1 FROM Tasks task "
            "WHERE task.task_id = :task_id AND task.task_creator = :creator_username "
            "AND EXISTS ("
            "SELECT 1 FROM stud_task assigned "
            "WHERE assigned.task_id_fk = task.task_id AND "
            + assigned_student_relationship
            + ")"
        ),
        {"task_id": task_id, "creator_username": creator_username},
    ).scalar_one_or_none()
    if task_exists is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    if alt_task_id_fk is not None:
        alt_task_exists = db.execute(
            text("SELECT 1 FROM Alt_Tasks WHERE alt_task_id = :alt_task_id_fk"),
            {"alt_task_id_fk": alt_task_id_fk},
        ).scalar_one_or_none()
        if alt_task_exists is None:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_NOT_FOUND)

    try:
        if alt_task_id_fk is not None:
            alt_task_assigned = db.execute(
                text(
                    "SELECT 1 FROM Tasks "
                    "WHERE alt_task_id_fk = :alt_task_id_fk AND task_id <> :task_id"
                ),
                {"alt_task_id_fk": alt_task_id_fk, "task_id": task_id},
            ).scalar_one_or_none()
            if alt_task_assigned is not None:
                raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED)

        result = db.execute(
            text(
                "UPDATE Tasks SET alt_task_id_fk = :alt_task_id_fk "
                "WHERE task_id = :task_id AND task_creator = :creator_username "
                "RETURNING task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
                "(task_image IS NOT NULL) AS has_image, task_image_alt_text, "
                "task_start_hour, task_duration, task_creator, "
                f"{TASK_FINISHED_SQL} AS task_finished, alt_task_id_fk"
            ),
            {
                "alt_task_id_fk": alt_task_id_fk,
                "task_id": task_id,
                "creator_username": creator_username,
            },
        ).mappings().one()
        db.commit()
        return success_response(**_attach_task_image_fields(dict(result)))
    except IntegrityError as exc:
        db.rollback()
        constraint = getattr(getattr(exc.orig, "diag", None), "constraint_name", "") or ""
        if "alt_task_id_fk" in constraint:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED) from exc
        raise


def _lock_task_for_step_operation(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    class_name: str | None,
) -> dict:
    """Autoriza al usuario y bloquea la tarea para serializar sus cambios de pasos."""
    if creator_role not in {"staff", "parent", "student"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)

    if creator_role == "student":
        task_permission = db.execute(
            text(
                "SELECT stud_access_task_mod FROM Student "
                "WHERE stud_usr = :creator_username"
            ),
            {"creator_username": creator_username},
        ).scalar_one_or_none()
        if task_permission is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
        if task_permission is not True:
            raise CatalogError(ErrorCode.STUDENT_TASK_MODIFICATION_DENIED)

    if creator_role == "staff" and class_name is not None:
        assigned = db.execute(
            text(
                "SELECT 1 FROM class_staff WHERE class_name_fk = :class_name "
                "AND staff_usr_fk = :creator_username"
            ),
            {"class_name": class_name, "creator_username": creator_username},
        ).scalar_one_or_none()
        if assigned is None:
            raise CatalogError(ErrorCode.CLASS_ACCESS_DENIED)
        task = db.execute(
            text(
                "SELECT task.task_id, task.task_start_hour, task.task_duration, "
                "task.task_creator FROM Tasks task "
                "JOIN Generic_Task generic ON generic.task_id_fk = task.task_id "
                "JOIN class_task linked ON linked.task_id_fk = task.task_id "
                "WHERE task.task_id = :task_id "
                "AND linked.class_name_fk = :class_name "
                "FOR UPDATE OF task"
            ),
            {"task_id": task_id, "class_name": class_name},
        ).mappings().first()
    elif creator_role == "staff":
        task = db.execute(
            text(
                "SELECT task.task_id, task.task_start_hour, task.task_duration, "
                "task.task_creator FROM Tasks task "
                "JOIN Generic_Task generic ON generic.task_id_fk = task.task_id "
                "WHERE task.task_id = :task_id "
                "AND task.task_creator = :creator_username "
                "AND EXISTS ("
                "SELECT 1 FROM stud_task assigned "
                "WHERE assigned.task_id_fk = task.task_id "
                "AND assigned.class_name_fk IS NULL "
                "AND EXISTS ("
                "SELECT 1 FROM class_stud enrollment "
                "JOIN class_staff teaching "
                "ON teaching.class_name_fk = enrollment.class_name_fk "
                "WHERE enrollment.stud_usr_fk = assigned.stud_usr_fk "
                "AND teaching.staff_usr_fk = :creator_username)) "
                "FOR UPDATE OF task"
            ),
            {"task_id": task_id, "creator_username": creator_username},
        ).mappings().first()
    elif class_name is not None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    elif creator_role == "parent":
        task = db.execute(
            text(
                "SELECT task.task_id, task.task_start_hour, task.task_duration, "
                "task.task_creator FROM Tasks task "
                "JOIN Generic_Task generic ON generic.task_id_fk = task.task_id "
                "WHERE task.task_id = :task_id "
                "AND task.task_creator = :creator_username "
                "AND EXISTS (SELECT 1 FROM stud_task assigned "
                "JOIN par_stud linked ON linked.stud_usr_fk = assigned.stud_usr_fk "
                "WHERE assigned.task_id_fk = task.task_id "
                "AND assigned.class_name_fk IS NULL "
                "AND linked.par_usr_fk = :creator_username) "
                "FOR UPDATE OF task"
            ),
            {"task_id": task_id, "creator_username": creator_username},
        ).mappings().first()
    else:
        task = db.execute(
            text(
                "SELECT task.task_id, task.task_start_hour, task.task_duration, "
                "task.task_creator FROM Tasks task "
                "JOIN Generic_Task generic ON generic.task_id_fk = task.task_id "
                "WHERE task.task_id = :task_id "
                "AND task.task_creator = :creator_username "
                "FOR UPDATE OF task"
            ),
            {"task_id": task_id, "creator_username": creator_username},
        ).mappings().first()
    if task is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    return dict(task)


def _validate_step_schedule(
    task: dict, creator_role: str, deleting: bool = False
) -> None:
    """Aplica las restricciones escolares de los pasos de tutores y personal."""
    if creator_role not in {"staff", "parent"}:
        return
    try:
        validate_task_schedule(
            creator_role, task["task_start_hour"], task["task_duration"]
        )
    except CatalogError as exc:
        if not deleting:
            raise
        delete_error = (
            ErrorCode.STAFF_DELETE_OUTSIDE_SCHOOL_HOURS
            if creator_role == "staff"
            else ErrorCode.PARENT_DELETE_DURING_SCHOOL_HOURS
        )
        raise CatalogError(delete_error) from exc


def _reindex_task_steps(db: Session, task_id: int) -> None:
    """Renombra índices existentes a una secuencia continua desde cero."""
    db.execute(
        text(
            "WITH ordered_steps AS ("
            "SELECT step_id, (ROW_NUMBER() OVER ("
            "ORDER BY step_index NULLS LAST, step_id) - 1)::INTEGER AS new_index "
            "FROM Steps WHERE generic_task_id_fk = :task_id) "
            "UPDATE Steps current_step SET step_index = ordered_steps.new_index "
            "FROM ordered_steps WHERE current_step.step_id = ordered_steps.step_id "
            "AND current_step.step_index IS DISTINCT FROM ordered_steps.new_index"
        ),
        {"task_id": task_id},
    )


def reorder_task_steps(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_ids: list[int],
    class_name: str | None = None,
) -> dict:
    """Guarda el nuevo orden si el personal creó la tarea y puede acceder a ella."""
    if creator_role != "staff":
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)

    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        current_step_ids = db.execute(
            text(
                "SELECT step_id FROM Steps WHERE generic_task_id_fk = :task_id "
                "ORDER BY step_index NULLS LAST, step_id"
            ),
            {"task_id": task_id},
        ).scalars().all()
        if len(step_ids) != len(set(step_ids)) or set(step_ids) != set(current_step_ids):
            raise CatalogError(ErrorCode.INVALID_REQUEST)

        for index, step_id in enumerate(step_ids):
            db.execute(
                text(
                    "UPDATE Steps SET step_index = :step_index "
                    "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                ),
                {"step_index": index, "step_id": step_id, "task_id": task_id},
            )
        ordered_steps = db.execute(
            text(
                "SELECT step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
                "(step_image IS NOT NULL) AS has_image, step_image_alt_text, "
                "step_finished, step_index "
                "FROM Steps WHERE generic_task_id_fk = :task_id "
                "ORDER BY step_index, step_id"
            ),
            {"task_id": task_id},
        ).mappings().all()
        db.commit()
        return success_response(
            task_id=task_id,
            steps=[_serialize_step_row(dict(step), task_id=task_id) for step in ordered_steps],
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def update_task_step(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_id: int,
    step_description: str | None,
    step_index: int | None = None,
    class_name: str | None = None,
    step_pictogram_id: int | None = None,
    update_pictogram: bool = False,
    step_pictogram_alt_text: str | None = None,
    update_pictogram_alt_text: bool = False,
) -> dict:
    """Actualiza el contenido o índice de un paso y conserva su secuencia."""
    if step_description is None and step_index is None and not update_pictogram and not update_pictogram_alt_text:
        raise CatalogError(ErrorCode.NO_UPDATE_FIELDS)

    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "staff" and task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        if step_index is not None:
            _reindex_task_steps(db, task_id)
        step = db.execute(
            text(
                "SELECT step_id, step_index FROM Steps "
                "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
            ),
            {"step_id": step_id, "task_id": task_id},
        ).mappings().first()
        if step is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        if step_index is not None:
            ordered_ids = db.execute(
                text(
                    "SELECT step_id FROM Steps WHERE generic_task_id_fk = :task_id "
                    "ORDER BY step_index, step_id"
                ),
                {"task_id": task_id},
            ).scalars().all()
            old_index = ordered_ids.index(step_id)
            maximum_index = len(ordered_ids) - 1
            new_index = min(step_index, maximum_index)
            ordered_ids.pop(old_index)
            ordered_ids.insert(new_index, step_id)

            # A temporary range prevents index collisions while the positions shift.
            temporary_base = len(ordered_ids) + maximum_index + 1
            for offset, ordered_step_id in enumerate(ordered_ids):
                db.execute(
                    text(
                        "UPDATE Steps SET step_index = :step_index "
                        "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                    ),
                    {
                        "step_index": temporary_base + offset,
                        "step_id": ordered_step_id,
                        "task_id": task_id,
                    },
                )
            for index, ordered_step_id in enumerate(ordered_ids):
                db.execute(
                    text(
                        "UPDATE Steps SET step_index = :step_index "
                        "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                    ),
                    {
                        "step_index": index,
                        "step_id": ordered_step_id,
                        "task_id": task_id,
                    },
                )

        if step_description is not None:
            db.execute(
                text(
                    "UPDATE Steps SET step_description = :description "
                    "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                ),
                {
                    "description": step_description,
                    "step_id": step_id,
                    "task_id": task_id,
                },
            )
        if update_pictogram:
            db.execute(
                text(
                    "UPDATE Steps SET step_pictogram_id = :pictogram_id, "
                    "step_pictogram_alt_text = :pictogram_alt_text "
                    "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                ),
                {
                    "pictogram_id": step_pictogram_id,
                    "pictogram_alt_text": step_pictogram_alt_text if step_pictogram_id is not None else None,
                    "step_id": step_id,
                    "task_id": task_id,
                },
            )
        elif update_pictogram_alt_text:
            db.execute(
                text(
                    "UPDATE Steps SET step_pictogram_alt_text = CASE "
                    "WHEN step_pictogram_id IS NULL THEN NULL ELSE :pictogram_alt_text END "
                    "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
                ),
                {"pictogram_alt_text": step_pictogram_alt_text, "step_id": step_id, "task_id": task_id},
            )
        updated_step = db.execute(
            text(
                "SELECT step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
                "(step_image IS NOT NULL) AS has_image, step_image_alt_text, "
                "step_finished, step_index, generic_task_id_fk FROM Steps "
                "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
            ),
            {"step_id": step_id, "task_id": task_id},
        ).mappings().one()

        db.commit()
        return success_response(
            **_serialize_step_row(dict(updated_step)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def create_task_step(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_description: str,
    class_name: str | None = None,
    step_pictogram_id: int | None = None,
    step_pictogram_alt_text: str | None = None,
) -> dict:
    """Añade un paso a una tarea autorizada y lo coloca al final de su orden."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "student":
            predefined_only = db.execute(
                text("SELECT stud_access_predefined_tasks FROM Student WHERE stud_usr = :username"),
                {"username": creator_username},
            ).scalar_one_or_none()
            if predefined_only is None:
                raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
            if predefined_only:
                raise CatalogError(ErrorCode.STUDENT_PREDEFINED_ONLY)
        _validate_step_schedule(task, creator_role)
        _reindex_task_steps(db, task_id)
        next_index = db.execute(
            text(
                "SELECT COALESCE(MAX(step_index), -1) + 1 "
                "FROM Steps WHERE generic_task_id_fk = :task_id"
            ),
            {"task_id": task_id},
        ).scalar_one()
        step = db.execute(
            text(
                "INSERT INTO Steps "
                "(step_description, step_pictogram_id, step_pictogram_alt_text, step_finished, step_index, generic_task_id_fk) "
                "VALUES (:description, :pictogram_id, :pictogram_alt_text, FALSE, :step_index, :task_id) "
                "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
                "(step_image IS NOT NULL) AS has_image, step_image_alt_text, "
                "step_finished, step_index, generic_task_id_fk"
            ),
            {
                "description": step_description,
                "pictogram_id": step_pictogram_id,
                "pictogram_alt_text": step_pictogram_alt_text if step_pictogram_id is not None else None,
                "step_index": next_index,
                "task_id": task_id,
            },
        ).mappings().one()
        db.commit()
        return success_response(
            **_serialize_step_row(dict(step)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def delete_task_step(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_id: int,
    class_name: str | None = None,
) -> dict:
    """Elimina un paso autorizado y compacta el orden de los pasos restantes."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        _validate_step_schedule(task, creator_role, deleting=True)
        step = db.execute(
            text(
                "DELETE FROM Steps WHERE step_id = :step_id "
                "AND generic_task_id_fk = :task_id "
                "RETURNING step_id, step_index"
            ),
            {"step_id": step_id, "task_id": task_id},
        ).mappings().first()
        if step is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        _reindex_task_steps(db, task_id)
        remaining = db.execute(
            text("SELECT COUNT(*) FROM Steps WHERE generic_task_id_fk = :task_id"),
            {"task_id": task_id},
        ).scalar_one()
        db.commit()
        return success_response(
            task_id=task_id,
            deleted_step_id=step_id,
            deleted_step_index=step["step_index"],
            remaining_steps=remaining,
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def set_task_step_image(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_id: int,
    image_bytes: bytes,
    alt_text: str | None = None,
    class_name: str | None = None,
) -> dict:
    """Asocia o reemplaza la imagen de apoyo visual de un paso autorizado."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "staff" and task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        existing_step = db.execute(
            text(
                "SELECT step_id, step_description FROM Steps "
                "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
            ),
            {"step_id": step_id, "task_id": task_id},
        ).mappings().first()
        if existing_step is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        cleaned_alt = alt_text.strip() if alt_text else ""
        if not cleaned_alt:
            desc = (existing_step["step_description"] or "").strip()
            cleaned_alt = f"Imagen del paso: {desc[:200]}" if desc else "Imagen del paso"

        updated_step = db.execute(
            text(
                "UPDATE Steps SET step_image = :step_image, "
                "step_image_alt_text = :step_image_alt_text "
                "WHERE step_id = :step_id AND generic_task_id_fk = :task_id "
                "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
                "(step_image IS NOT NULL) AS has_image, step_image_alt_text, "
                "step_finished, step_index, generic_task_id_fk"
            ),
            {
                "step_image": image_bytes,
                "step_image_alt_text": cleaned_alt[:255],
                "step_id": step_id,
                "task_id": task_id,
            },
        ).mappings().one()
        db.commit()
        return success_response(
            **_serialize_step_row(dict(updated_step)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def delete_task_step_image(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    step_id: int,
    class_name: str | None = None,
) -> dict:
    """Retira la imagen de un paso sin eliminar el paso ni alterar el orden."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "staff" and task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        updated_step = db.execute(
            text(
                "UPDATE Steps SET step_image = NULL, step_image_alt_text = NULL "
                "WHERE step_id = :step_id AND generic_task_id_fk = :task_id "
                "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
                "(step_image IS NOT NULL) AS has_image, step_image_alt_text, "
                "step_finished, step_index, generic_task_id_fk"
            ),
            {"step_id": step_id, "task_id": task_id},
        ).mappings().first()
        if updated_step is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        db.commit()
        return success_response(
            **_serialize_step_row(dict(updated_step)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def _ensure_can_view_task_media(
    db: Session,
    viewer_role: str,
    viewer_username: str,
    task_id: int,
) -> None:
    """Comprueba que la tarea exista y que el usuario tenga relación vigente para ver sus medios."""
    if viewer_role not in {"student", "parent", "staff"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)

    task_exists = db.execute(
        text("SELECT 1 FROM Tasks WHERE task_id = :task_id"),
        {"task_id": task_id},
    ).scalar_one_or_none()
    if task_exists is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    if viewer_role == "student":
        allowed = db.execute(
            text(
                "SELECT 1 FROM stud_task "
                "WHERE stud_usr_fk = :viewer AND task_id_fk = :task_id LIMIT 1"
            ),
            {"viewer": viewer_username, "task_id": task_id},
        ).scalar_one_or_none()
    elif viewer_role == "parent":
        allowed = db.execute(
            text(
                "SELECT 1 FROM stud_task assigned "
                "JOIN par_stud link ON link.stud_usr_fk = assigned.stud_usr_fk "
                "WHERE assigned.task_id_fk = :task_id "
                "AND link.par_usr_fk = :viewer LIMIT 1"
            ),
            {"viewer": viewer_username, "task_id": task_id},
        ).scalar_one_or_none()
    else:
        allowed = db.execute(
            text(
                "SELECT 1 FROM class_task ct "
                "JOIN class_staff cs ON cs.class_name_fk = ct.class_name_fk "
                "WHERE ct.task_id_fk = :task_id AND cs.staff_usr_fk = :viewer "
                "UNION ALL "
                "SELECT 1 FROM stud_task assigned "
                "JOIN class_stud enroll ON enroll.stud_usr_fk = assigned.stud_usr_fk "
                "JOIN class_staff cs ON cs.class_name_fk = enroll.class_name_fk "
                "WHERE assigned.task_id_fk = :task_id AND cs.staff_usr_fk = :viewer "
                "LIMIT 1"
            ),
            {"viewer": viewer_username, "task_id": task_id},
        ).scalar_one_or_none()

    if allowed is None:
        raise CatalogError(ErrorCode.ASSOCIATION_ACCESS_DENIED)


def set_task_image(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    image_bytes: bytes,
    alt_text: str | None = None,
    class_name: str | None = None,
) -> dict:
    """Asocia o reemplaza la imagen de apoyo visual de una tarea autorizada."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "staff" and task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        title = db.execute(
            text("SELECT task_title FROM Tasks WHERE task_id = :task_id"),
            {"task_id": task_id},
        ).scalar_one_or_none()
        cleaned_alt = alt_text.strip() if alt_text else ""
        if not cleaned_alt:
            clean_title = (title or "").strip()
            cleaned_alt = f"Imagen de la tarea: {clean_title[:200]}" if clean_title else "Imagen de la tarea"

        updated_task = db.execute(
            text(
                "UPDATE Tasks SET task_image = :task_image, "
                "task_image_alt_text = :task_image_alt_text "
                "WHERE task_id = :task_id "
                "RETURNING task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
                "(task_image IS NOT NULL) AS has_image, task_image_alt_text, "
                "task_start_hour, task_duration, task_creator, alt_task_id_fk"
            ),
            {
                "task_image": image_bytes,
                "task_image_alt_text": cleaned_alt[:255],
                "task_id": task_id,
            },
        ).mappings().one()
        db.commit()
        return success_response(
            **_attach_task_image_fields(dict(updated_task)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def delete_task_image(
    db: Session,
    creator_role: str,
    creator_username: str,
    task_id: int,
    class_name: str | None = None,
) -> dict:
    """Retira la imagen de una tarea sin eliminar la tarea ni sus pasos."""
    try:
        task = _lock_task_for_step_operation(
            db, creator_role, creator_username, task_id, class_name
        )
        if creator_role == "staff" and task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        _validate_step_schedule(task, creator_role)

        updated_task = db.execute(
            text(
                "UPDATE Tasks SET task_image = NULL, task_image_alt_text = NULL "
                "WHERE task_id = :task_id "
                "RETURNING task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
                "(task_image IS NOT NULL) AS has_image, task_image_alt_text, "
                "task_start_hour, task_duration, task_creator, alt_task_id_fk"
            ),
            {"task_id": task_id},
        ).mappings().one()
        db.commit()
        return success_response(
            **_attach_task_image_fields(dict(updated_task)),
            **({"class_name": class_name} if class_name else {}),
        )
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise


def get_task_image(
    db: Session,
    viewer_role: str,
    viewer_username: str,
    task_id: int,
) -> dict:
    """Devuelve el binario y texto alternativo de la imagen de una tarea si el usuario puede verla."""
    _ensure_can_view_task_media(db, viewer_role, viewer_username, task_id)

    row = db.execute(
        text(
            "SELECT task_image, task_image_alt_text FROM Tasks "
            "WHERE task_id = :task_id"
        ),
        {"task_id": task_id},
    ).mappings().first()
    if row is None or row["task_image"] is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    return {
        "task_image": bytes(row["task_image"]),
        "task_image_alt_text": row["task_image_alt_text"] or "Imagen de la tarea",
    }


def get_task_step_image(
    db: Session,
    viewer_role: str,
    viewer_username: str,
    task_id: int,
    step_id: int,
) -> dict:
    """Devuelve el binario y texto alternativo de la imagen de un paso si el usuario puede verlo."""
    _ensure_can_view_task_media(db, viewer_role, viewer_username, task_id)

    row = db.execute(
        text(
            "SELECT step_image, step_image_alt_text FROM Steps "
            "WHERE step_id = :step_id AND generic_task_id_fk = :task_id"
        ),
        {"step_id": step_id, "task_id": task_id},
    ).mappings().first()
    if row is None or row["step_image"] is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    return {
        "step_image": bytes(row["step_image"]),
        "step_image_alt_text": row["step_image_alt_text"] or "Imagen del paso",
    }


def update_student_task(
    db: Session,
    creator_role: str,
    creator_username: str,
    student_username: str,
    task_id: int,
    original_task_date: date,
    task_title: str,
    new_task_date: date,
    task_start_hour: time,
    task_duration: int,
    alt_task_id_fk: int | None,
    task_pictogram_id: int | None = None,
    task_pictogram_alt_text: str | None = None,
) -> dict:
    """Actualiza una tarea individual de un alumno respetando rol, autoría, relación y horario."""
    if creator_role not in {"staff", "parent", "student"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)
    if creator_role == "student" and student_username != creator_username:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    validate_task_schedule(creator_role, task_start_hour, task_duration)

    if creator_role == "student":
        task_permission = db.execute(
            text(
                "SELECT stud_access_task_mod FROM Student "
                "WHERE stud_usr = :student_username"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if task_permission is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
        if task_permission is not True:
            raise CatalogError(ErrorCode.STUDENT_TASK_MODIFICATION_DENIED)
    else:
        student_exists = db.execute(
            text(
                "SELECT 1 FROM users AS account JOIN Student AS student_profile "
                "ON student_profile.stud_usr = account.username "
                "WHERE account.username = :student_username"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)

        if not _has_student_relationship(db, creator_role, creator_username, student_username):
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_ASSOCIATED)

    if alt_task_id_fk is not None:
        alt_task_exists = db.execute(
            text("SELECT 1 FROM Alt_Tasks WHERE alt_task_id = :alt_task_id_fk"),
            {"alt_task_id_fk": alt_task_id_fk},
        ).scalar_one_or_none()
        if alt_task_exists is None:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_NOT_FOUND)
        alt_task_assigned = db.execute(
            text(
                "SELECT 1 FROM Tasks "
                "WHERE alt_task_id_fk = :alt_task_id_fk AND task_id <> :task_id"
            ),
            {"alt_task_id_fk": alt_task_id_fk, "task_id": task_id},
        ).scalar_one_or_none()
        if alt_task_assigned is not None:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED)

    try:
        lock_student_agendas(db, [student_username])
        if creator_role == "student":
            task_permission = db.execute(
                text(
                    "SELECT stud_access_task_mod FROM Student "
                    "WHERE stud_usr = :student_username"
                ),
                {"student_username": student_username},
            ).scalar_one_or_none()
            if task_permission is not True:
                raise CatalogError(ErrorCode.STUDENT_TASK_MODIFICATION_DENIED)

        existing = db.execute(
            text(
                "SELECT task.task_start_hour, task.task_duration, task.task_creator, "
                "EXISTS (SELECT 1 FROM Staff staff_member "
                "WHERE staff_member.staff_usr = task.task_creator) AS created_by_staff, "
                "assigned.class_name_fk, assigned.task_finished, "
                "assigned.task_visible, assigned.task_status, assigned.task_remaining_seconds, "
                "assigned.task_started_at, assigned.task_scheduled_start_hour, "
                "assigned.completed_date, assigned.carried_from_date "
                "FROM Tasks task "
                "JOIN stud_task assigned ON assigned.task_id_fk = task.task_id "
                "WHERE task.task_id = :task_id AND assigned.stud_usr_fk = :student_username "
                "AND assigned.task_date = :original_task_date "
                "FOR UPDATE OF assigned, task"
            ),
            {
                "task_id": task_id,
                "student_username": student_username,
                "original_task_date": original_task_date,
            },
        ).mappings().first()
        if existing is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        if creator_role == "student" and not existing["task_visible"]:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        if creator_role == "parent" and existing["created_by_staff"]:
            raise CatalogError(ErrorCode.PARENT_EDIT_STAFF_TASK_DENIED)

        if creator_role == "staff" and existing["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.STAFF_EDIT_OTHER_TASK_DENIED)

        if creator_role == "student" and existing["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.STUDENT_EDIT_OTHER_TASK_DENIED)

        validate_task_schedule(
            creator_role, existing["task_start_hour"], existing["task_duration"]
        )

        if existing["class_name_fk"] is not None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        ensure_no_task_overlap(
            db,
            [student_username],
            new_task_date,
            task_start_hour,
            task_duration,
            exclude_task_id=task_id,
        )

        deleted = db.execute(
            text(
                "DELETE FROM stud_task "
                "WHERE task_id_fk = :task_id AND stud_usr_fk = :student_username "
                "AND task_date = :original_task_date"
            ),
            {
                "task_id": task_id,
                "student_username": student_username,
                "original_task_date": original_task_date,
            },
        )
        if not deleted.rowcount:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)

        updated_task = db.execute(
            text(
                "UPDATE Tasks "
                "SET task_title = :task_title, task_start_hour = :task_start_hour, "
                "task_duration = :task_duration, alt_task_id_fk = :alt_task_id_fk, "
                "task_pictogram_id = :task_pictogram_id, "
                "task_pictogram_alt_text = :task_pictogram_alt_text "
                "WHERE task_id = :task_id "
                "RETURNING task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
                "(task_image IS NOT NULL) AS has_image, task_image_alt_text, "
                "task_start_hour, task_duration, task_creator, alt_task_id_fk"
            ),
            {
                "task_id": task_id,
                "task_title": task_title,
                "task_start_hour": task_start_hour,
                "task_duration": task_duration,
                "alt_task_id_fk": alt_task_id_fk,
                "task_pictogram_id": task_pictogram_id,
                "task_pictogram_alt_text": task_pictogram_alt_text if task_pictogram_id is not None else None,
            },
        ).mappings().one()

        # El mismo día se conserva lo que el alumno llevaba hecho (terminada, pausa,
        # tiempo restante, estado y fechas de seguimiento). Si cambia de día, empieza de cero.
        same_day = new_task_date == original_task_date
        task_finished = existing["task_finished"] if same_day else False
        task_visible = (
            existing["task_visible"]
            if same_day and task_start_hour == existing["task_start_hour"]
            else True
        )
        progress = {
            "task_status": existing["task_status"] if same_day else "pending",
            "task_remaining_seconds": existing["task_remaining_seconds"] if same_day else None,
            "task_started_at": existing["task_started_at"] if same_day else None,
            # La hora reprogramada solo sigue valiendo si no se ha cambiado la hora.
            "task_scheduled_start_hour": (
                existing["task_scheduled_start_hour"]
                if same_day and task_start_hour == existing["task_start_hour"]
                else None
            ),
            "completed_date": existing["completed_date"] if same_day else None,
            "carried_from_date": existing["carried_from_date"] if same_day else None,
        }
        db.execute(
            text(
                "INSERT INTO stud_task "
                "(stud_usr_fk, task_id_fk, task_date, task_finished, task_visible, "
                "task_status, task_remaining_seconds, task_started_at, task_scheduled_start_hour, "
                "completed_date, carried_from_date) "
                "VALUES (:student_username, :task_id, :task_date, :task_finished, :task_visible, "
                ":task_status, :task_remaining_seconds, :task_started_at, :task_scheduled_start_hour, "
                ":completed_date, :carried_from_date)"
            ),
            {
                **progress,
                "student_username": student_username,
                "task_id": task_id,
                "task_date": new_task_date,
                "task_finished": task_finished,
                "task_visible": task_visible,
            },
        )
        db.commit()
        return success_response(
            **_attach_task_image_fields(dict(updated_task)),
            task_finished=task_finished,
            task_visible=bool(task_visible),
            stud_usr_fk=student_username,
            task_date=new_task_date,
        )
    except IntegrityError as exc:
        db.rollback()
        constraint = getattr(getattr(exc.orig, "diag", None), "constraint_name", "") or ""
        if "alt_task_id_fk" in constraint:
            raise CatalogError(ErrorCode.ALTERNATIVE_TASK_ALREADY_ASSIGNED) from exc
        raise
    except Exception:
        db.rollback()
        raise


def delete_student_task(
    db: Session,
    creator_role: str,
    creator_username: str,
    student_username: str,
    task_id: int,
    task_date: date,
) -> dict:
    """Retira una tarea de la agenda si el usuario puede gestionar al alumno y su horario."""
    if creator_role not in {"staff", "parent", "student"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)
    if creator_role == "student" and student_username != creator_username:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    if creator_role == "student":
        task_permission = db.execute(
            text(
                "SELECT stud_access_task_mod FROM Student "
                "WHERE stud_usr = :student_username FOR UPDATE"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if task_permission is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
        if task_permission is not True:
            raise CatalogError(ErrorCode.STUDENT_TASK_MODIFICATION_DENIED)
    else:
        student_exists = db.execute(
            text(
                "SELECT 1 FROM users AS account JOIN Student AS student_profile "
                "ON student_profile.stud_usr = account.username "
                "WHERE account.username = :student_username"
            ),
            {"student_username": student_username},
        ).scalar_one_or_none()
        if student_exists is None:
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)

        if not _has_student_relationship(db, creator_role, creator_username, student_username):
            raise CatalogError(ErrorCode.TASK_STUDENT_NOT_ASSOCIATED)

    task = db.execute(
        text(
            "SELECT task.task_start_hour, task.task_duration, task.task_creator "
            "FROM Tasks task "
            "JOIN stud_task assigned ON assigned.task_id_fk = task.task_id "
            "WHERE task.task_id = :task_id AND assigned.stud_usr_fk = :student_username "
            "AND assigned.task_date = :task_date "
            "FOR UPDATE OF assigned"
        ),
        {
            "task_id": task_id,
            "student_username": student_username,
            "task_date": task_date,
        },
    ).mappings().first()
    if task is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    task_start_hour = task["task_start_hour"]
    if task_start_hour is None:
        raise CatalogError(ErrorCode.INVALID_REQUEST)
    if creator_role == "student":
        if task["task_creator"] != creator_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        validate_task_schedule("student", task_start_hour, task["task_duration"])
    else:
        during_school_hours = SCHOOL_START <= task_start_hour < SCHOOL_END
        if creator_role == "parent" and during_school_hours:
            raise CatalogError(ErrorCode.PARENT_DELETE_DURING_SCHOOL_HOURS)
        if creator_role == "staff" and not during_school_hours:
            raise CatalogError(ErrorCode.STAFF_DELETE_OUTSIDE_SCHOOL_HOURS)

    result = db.execute(
        text(
            "DELETE FROM stud_task "
            "WHERE task_id_fk = :task_id AND stud_usr_fk = :student_username "
            "AND task_date = :task_date"
        ),
        {
            "task_id": task_id,
            "student_username": student_username,
            "task_date": task_date,
        },
    )
    if not result.rowcount:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)

    db.execute(
        text(
            "DELETE FROM stud_step "
            "WHERE stud_usr_fk = :student_username "
            "AND task_date = :task_date "
            "AND step_id_fk IN ("
            "SELECT step_id FROM Steps WHERE generic_task_id_fk = :task_id"
            ")"
        ),
        {
            "student_username": student_username,
            "task_date": task_date,
            "task_id": task_id,
        },
    )

    if creator_role == "student":
        db.execute(
            text(
                "DELETE FROM Tasks WHERE task_id = :task_id AND task_creator = :creator_username "
                "AND NOT EXISTS (SELECT 1 FROM stud_task WHERE task_id_fk = :task_id)"
            ),
            {"task_id": task_id, "creator_username": creator_username},
        )

    db.commit()
    return success_response(
        task_id=task_id,
        stud_usr_fk=student_username,
        task_date=task_date,
    )


def _lock_student_task(db: Session, student_username: str, task_id: int, task_date: date) -> dict:
    task = db.execute(
        text(
            "SELECT assigned.task_finished, assigned.task_visible, "
            "assigned.task_status, assigned.task_remaining_seconds, assigned.task_started_at, "
            "assigned.class_name_fk, "
            "COALESCE(assigned.task_scheduled_start_hour, task.task_start_hour) AS start_hour, "
            "task.task_start_hour AS base_start_hour, "
            "task.task_duration, task.task_title, task.task_creator, "
            f"{CREATOR_ROLE_SQL} AS creator_role, "
            "EXISTS (SELECT 1 FROM Staff staff WHERE staff.staff_usr = task.task_creator) AS staff_created "
            "FROM stud_task assigned JOIN Tasks task ON task.task_id = assigned.task_id_fk "
            "WHERE assigned.stud_usr_fk = :student_username AND assigned.task_id_fk = :task_id "
            "AND assigned.task_date = :task_date FOR UPDATE OF assigned"
        ),
        {"student_username": student_username, "task_id": task_id, "task_date": task_date},
    ).mappings().first()
    if task is None or not task["task_visible"]:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    return dict(task)


def _handle_unstartable_task(
    db: Session,
    student_username: str,
    task_id: int,
    task_date: date,
    task: dict,
    remaining: int,
) -> dict:
    """Gestiona una tarea que no puede iniciarse por solape o falta de margen horario.

    - Creada por el alumno: queda marcada como no completada hoy (visible para
      mostrarla destacada en el frontend) y se deja pendiente para el día
      siguiente a su misma hora de inicio original.
    - Creada por tutor o personal: se oculta de la vista del alumno
      (`task_visible = FALSE`) y se notifica al responsable.
    """
    creator_role = task["creator_role"]
    if creator_role == "student":
        next_date = task_date + timedelta(days=1)
        db.execute(
            text(
                "UPDATE stud_task SET task_finished = FALSE, task_status = 'not_completed', "
                "task_visible = TRUE, task_remaining_seconds = :remaining, "
                "task_started_at = NULL, completed_date = NULL "
                "WHERE stud_usr_fk = :student_username AND task_id_fk = :task_id "
                "AND task_date = :task_date"
            ),
            {
                "remaining": remaining,
                "student_username": student_username,
                "task_id": task_id,
                "task_date": task_date,
            },
        )
        already_scheduled = db.execute(
            text(
                "SELECT 1 FROM stud_task "
                "WHERE stud_usr_fk = :student_username AND task_id_fk = :task_id "
                "AND task_date = :next_date LIMIT 1"
            ),
            {
                "student_username": student_username,
                "task_id": task_id,
                "next_date": next_date,
            },
        ).scalar_one_or_none()
        if already_scheduled is None:
            db.execute(
                text(
                    "INSERT INTO stud_task "
                    "(stud_usr_fk, task_id_fk, task_date, class_name_fk, "
                    "task_finished, task_visible, task_status, completed_date, carried_from_date) "
                    "VALUES (:student_username, :task_id, :task_date, :class_name_fk, "
                    "FALSE, TRUE, 'pending', NULL, :carried_from_date)"
                ),
                {
                    "student_username": student_username,
                    "task_id": task_id,
                    "task_date": next_date,
                    "class_name_fk": task["class_name_fk"],
                    "carried_from_date": task_date,
                },
            )
        db.commit()
        return success_response(
            task_id=task_id,
            task_status="not_completed",
            task_finished=False,
            task_visible=True,
            skipped=True,
            moved_to_date=next_date,
            remaining_seconds=remaining,
            tutor_notified=False,
            staff_notified=False,
        )

    db.execute(
        text(
            "UPDATE stud_task SET task_status = 'pending', task_visible = FALSE, "
            "task_remaining_seconds = :remaining, task_started_at = NULL "
            "WHERE stud_usr_fk = :student_username AND task_id_fk = :task_id "
            "AND task_date = :task_date"
        ),
        {
            "remaining": remaining,
            "student_username": student_username,
            "task_id": task_id,
            "task_date": task_date,
        },
    )
    staff_created = bool(task["staff_created"])
    if staff_created:
        recipients = [(None, task["task_creator"])]
    else:
        associated_parents = db.execute(
            text("SELECT par_usr_fk FROM par_stud WHERE stud_usr_fk = :student_username"),
            {"student_username": student_username},
        ).scalars().all()
        if creator_role == "parent" and task["task_creator"] in associated_parents:
            recipients = [(task["task_creator"], None)]
        else:
            recipients = [(parent_username, None) for parent_username in associated_parents]
    for parent_username, staff_username in recipients:
        db.execute(
            text(
                "INSERT INTO task_notifications "
                "(parent_usr_fk, staff_usr_fk, stud_usr_fk, task_id_fk, task_date, message) "
                "VALUES (:parent, :staff, :student, :task_id, :task_date, :message)"
            ),
            {
                "parent": parent_username,
                "staff": staff_username,
                "student": student_username,
                "task_id": task_id,
                "task_date": task_date,
                "message": (
                    f"La tarea «{task['task_title']}» se ha ocultado de la vista del alumno "
                    "porque se solapa con el horario restante."
                ),
            },
        )
    db.commit()
    return success_response(
        task_id=task_id,
        task_status="pending",
        task_finished=False,
        task_visible=False,
        skipped=True,
        moved_to_date=None,
        remaining_seconds=remaining,
        tutor_notified=bool(recipients) and not staff_created,
        staff_notified=bool(recipients) and staff_created,
    )


def start_student_task(db: Session, student_username: str, task_id: int, task_date: date) -> dict:
    """Inicia una tarea pendiente o reanuda una pausada validando orden y solapes."""
    student_exists = db.execute(
        text("SELECT stud_usr FROM Student WHERE stud_usr = :username FOR UPDATE"),
        {"username": student_username},
    ).scalar_one_or_none()
    if student_exists is None:
        raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)

    try:
        task = _lock_student_task(db, student_username, task_id, task_date)
        if task["task_finished"] or task["task_status"] in {"in_progress", "not_completed"}:
            raise CatalogError(ErrorCode.INVALID_REQUEST)
        remaining = task["task_remaining_seconds"]
        if remaining is None:
            remaining = task["task_duration"] * 60

        clock = _current_school_clock(db)
        now_dt = datetime.combine(clock["today"], clock["now_time"])
        scheduled_dt = datetime.combine(task_date, task["start_hour"])
        if now_dt < scheduled_dt:
            prev_task = db.execute(
                text(
                    "SELECT assigned.task_id_fk, assigned.task_finished "
                    "FROM stud_task assigned "
                    "JOIN Tasks prev_t ON prev_t.task_id = assigned.task_id_fk "
                    "WHERE assigned.stud_usr_fk = :student_username "
                    "AND assigned.task_visible IS TRUE "
                    "AND assigned.task_date >= :today "
                    "AND ("
                    "assigned.task_date < :task_date "
                    "OR ("
                    "assigned.task_date = :task_date AND ("
                    "COALESCE(assigned.task_scheduled_start_hour, prev_t.task_start_hour) < :current_start_hour "
                    "OR ("
                    "COALESCE(assigned.task_scheduled_start_hour, prev_t.task_start_hour) = :current_start_hour "
                    "AND assigned.task_id_fk < :task_id"
                    ")"
                    ")"
                    ")"
                    ") "
                    "ORDER BY assigned.task_date DESC, "
                    "COALESCE(assigned.task_scheduled_start_hour, prev_t.task_start_hour) DESC, "
                    "assigned.task_id_fk DESC "
                    "LIMIT 1"
                ),
                {
                    "student_username": student_username,
                    "today": clock["today"],
                    "task_date": task_date,
                    "current_start_hour": task["start_hour"],
                    "task_id": task_id,
                },
            ).mappings().first()
            if prev_task is not None and not prev_task["task_finished"]:
                raise CatalogError(ErrorCode.TASK_PREVIOUS_INCOMPLETE)

        next_task = db.execute(
            text(
                "SELECT COALESCE(next_assigned.task_scheduled_start_hour, next_task.task_start_hour) AS start_hour, "
                "next_task.task_duration "
                "FROM stud_task next_assigned JOIN Tasks next_task ON next_task.task_id = next_assigned.task_id_fk "
                "WHERE next_assigned.stud_usr_fk = :student_username AND next_assigned.task_date = :task_date "
                "AND next_assigned.task_visible IS TRUE "
                "AND next_assigned.task_finished = FALSE "
                "AND ("
                "COALESCE(next_assigned.task_scheduled_start_hour, next_task.task_start_hour) > :current_start_hour "
                "OR ("
                "COALESCE(next_assigned.task_scheduled_start_hour, next_task.task_start_hour) = :current_start_hour "
                "AND next_assigned.task_id_fk > :task_id"
                ")"
                ") "
                "ORDER BY COALESCE(next_assigned.task_scheduled_start_hour, next_task.task_start_hour), "
                "next_assigned.task_id_fk LIMIT 1"
            ),
            {
                "student_username": student_username,
                "task_date": task_date,
                "current_start_hour": task["start_hour"],
                "task_id": task_id,
            },
        ).mappings().first()
        # Para la agenda de hoy se parte de la hora real de inicio/reanudación; en otra
        # fecha, se usa la hora programada para que la validación sea estable.
        start_hour = clock["now_time"] if task_date == clock["today"] else task["start_hour"]
        if start_hour is None:
            raise CatalogError(ErrorCode.INVALID_REQUEST)
        if task["staff_created"]:
            school_start = datetime.combine(task_date, SCHOOL_START)
            school_end = datetime.combine(task_date, SCHOOL_END)
            resumed_start = datetime.combine(task_date, start_hour)
            resumed_end = resumed_start + timedelta(seconds=remaining)
            if resumed_start < school_start or resumed_end > school_end:
                return _handle_unstartable_task(
                    db, student_username, task_id, task_date, task, remaining
                )
        planned_start = datetime.combine(task_date, start_hour)
        planned_end = planned_start + timedelta(seconds=remaining)
        if next_task and next_task["start_hour"] is not None:
            next_start = datetime.combine(task_date, next_task["start_hour"])
            if planned_end > next_start:
                return _handle_unstartable_task(
                    db, student_username, task_id, task_date, task, remaining
                )

        # Desplaza las horas posteriores que colisionen con el fin estimado,
        # manteniendo el orden cronológico y la duración individual de cada asignación.
        cursor = planned_end
        later_tasks = db.execute(
            text(
                "SELECT later.task_id_fk, "
                "COALESCE(later.task_scheduled_start_hour, later_task.task_start_hour) AS start_hour, "
                "later_task.task_duration, "
                "EXISTS (SELECT 1 FROM Staff staff WHERE staff.staff_usr = later_task.task_creator) AS staff_created "
                "FROM stud_task later "
                "JOIN Tasks later_task ON later_task.task_id = later.task_id_fk "
                "WHERE later.stud_usr_fk = :student_username AND later.task_date = :task_date "
                "AND later.task_visible IS TRUE "
                "AND later.task_finished = FALSE "
                "AND ("
                "COALESCE(later.task_scheduled_start_hour, later_task.task_start_hour) > :current_start_hour "
                "OR ("
                "COALESCE(later.task_scheduled_start_hour, later_task.task_start_hour) = :current_start_hour "
                "AND later.task_id_fk > :task_id"
                ")"
                ") "
                "ORDER BY COALESCE(later.task_scheduled_start_hour, later_task.task_start_hour), "
                "later.task_id_fk FOR UPDATE OF later"
            ),
            {
                "student_username": student_username,
                "task_date": task_date,
                "current_start_hour": task["start_hour"],
                "task_id": task_id,
            },
        ).mappings().all()
        schedule_updates = []
        school_end = datetime.combine(task_date, SCHOOL_END)
        for later in later_tasks:
            later_start = datetime.combine(task_date, later["start_hour"])
            if later_start < cursor:
                later_start = cursor
                if later["staff_created"] and (
                    later_start < datetime.combine(task_date, SCHOOL_START)
                    or later_start + timedelta(minutes=later["task_duration"]) > school_end
                ):
                    return _handle_unstartable_task(
                        db, student_username, task_id, task_date, task, remaining
                    )
                schedule_updates.append((later["task_id_fk"], later_start.time()))
            cursor = later_start + timedelta(minutes=later["task_duration"])

        db.execute(
            text(
                "UPDATE stud_task SET task_scheduled_start_hour = :start_hour "
                "WHERE stud_usr_fk = :student_username AND task_id_fk = :task_id AND task_date = :task_date"
            ),
            {"start_hour": start_hour, "student_username": student_username, "task_id": task_id, "task_date": task_date},
        )
        for later_task_id, later_start_hour in schedule_updates:
            db.execute(
                text(
                    "UPDATE stud_task SET task_scheduled_start_hour = :start_hour "
                    "WHERE stud_usr_fk = :student_username AND task_id_fk = :task_id AND task_date = :task_date"
                ),
                {
                    "start_hour": later_start_hour, "student_username": student_username,
                    "task_id": later_task_id, "task_date": task_date,
                },
            )

        started_at = db.execute(
            text(
                "UPDATE stud_task SET task_status = 'in_progress', task_remaining_seconds = :remaining, "
                "task_started_at = CURRENT_TIMESTAMP WHERE stud_usr_fk = :student_username "
                "AND task_id_fk = :task_id AND task_date = :task_date RETURNING task_started_at"
            ),
            {"remaining": remaining, "student_username": student_username, "task_id": task_id, "task_date": task_date},
        ).scalar_one()
        steps = _load_steps_for_student(db, student_username, task_date, [task_id]).get(
            task_id, []
        )
        first_step = steps[0] if steps else None
        current_step = next(
            (step for step in steps if not step["step_finished"]),
            first_step,
        )
        has_timer = bool(task["task_duration"] is not None and task["task_duration"] > 0)
        db.commit()
        return success_response(
            task_id=task_id,
            task_status="in_progress",
            task_finished=False,
            task_visible=True,
            skipped=False,
            moved_to_date=None,
            task_duration=task["task_duration"],
            has_timer=has_timer,
            remaining_seconds=remaining,
            task_started_at=started_at,
            steps=steps,
            first_step=first_step,
            current_step=current_step,
        )
    except Exception:
        db.rollback()
        raise


def pause_student_task(db: Session, student_username: str, task_id: int, task_date: date) -> dict:
    """Detiene el temporizador y persiste el tiempo real que queda."""
    student_exists = db.execute(
        text("SELECT stud_usr FROM Student WHERE stud_usr = :username FOR UPDATE"),
        {"username": student_username},
    ).scalar_one_or_none()
    if student_exists is None:
        raise CatalogError(ErrorCode.TASK_STUDENT_NOT_FOUND)
    try:
        task = _lock_student_task(db, student_username, task_id, task_date)
        if task["task_finished"] or task["task_status"] != "in_progress":
            raise CatalogError(ErrorCode.INVALID_REQUEST)
        remaining = db.execute(
            text(
                "SELECT GREATEST(0, :duration - FLOOR(EXTRACT(EPOCH FROM "
                "(CURRENT_TIMESTAMP - :started_at)))::INT)"
            ),
            {"duration": task["task_remaining_seconds"], "started_at": task["task_started_at"]},
        ).scalar_one()
        db.execute(
            text(
                "UPDATE stud_task SET task_status = 'paused', task_remaining_seconds = :remaining, "
                "task_started_at = NULL WHERE stud_usr_fk = :student_username "
                "AND task_id_fk = :task_id AND task_date = :task_date"
            ),
            {"remaining": remaining, "student_username": student_username, "task_id": task_id, "task_date": task_date},
        )
        db.commit()
        return success_response(task_id=task_id, task_status="paused", remaining_seconds=remaining)
    except Exception:
        db.rollback()
        raise


def list_parent_task_notifications(db: Session, parent_username: str) -> dict:
    rows = db.execute(
        text(
            "SELECT notification_id, stud_usr_fk, task_id_fk, task_date, message, created_at "
            "FROM task_notifications WHERE parent_usr_fk = :parent AND read_at IS NULL "
            "ORDER BY created_at, notification_id"
        ),
        {"parent": parent_username},
    ).mappings().all()
    return success_response(parent_usr_fk=parent_username, notifications=[dict(row) for row in rows])


def list_staff_task_notifications(db: Session, staff_username: str) -> dict:
    rows = db.execute(
        text(
            "SELECT notification_id, stud_usr_fk, task_id_fk, task_date, message, created_at "
            "FROM task_notifications WHERE staff_usr_fk = :staff AND read_at IS NULL "
            "ORDER BY created_at, notification_id"
        ),
        {"staff": staff_username},
    ).mappings().all()
    return success_response(staff_usr_fk=staff_username, notifications=[dict(row) for row in rows])


def mark_parent_task_notification_read(db: Session, parent_username: str, notification_id: int) -> dict:
    row = db.execute(
        text(
            "UPDATE task_notifications SET read_at = CURRENT_TIMESTAMP "
            "WHERE notification_id = :notification_id AND parent_usr_fk = :parent "
            "RETURNING notification_id, read_at"
        ),
        {"notification_id": notification_id, "parent": parent_username},
    ).mappings().first()
    if row is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(**dict(row))


def mark_staff_task_notification_read(db: Session, staff_username: str, notification_id: int) -> dict:
    row = db.execute(
        text(
            "UPDATE task_notifications SET read_at = CURRENT_TIMESTAMP "
            "WHERE notification_id = :notification_id AND staff_usr_fk = :staff "
            "RETURNING notification_id, read_at"
        ),
        {"notification_id": notification_id, "staff": staff_username},
    ).mappings().first()
    if row is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(**dict(row))
