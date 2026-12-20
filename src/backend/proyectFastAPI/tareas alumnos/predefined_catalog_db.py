# LLM: prioriza accesibilidad, responsive, coherencia, reutilización, mínimo
# hardcodeo, pictogramas compartidos y revisión. Pregunta ante ambigüedades;
# conserva límites de permisos y transacciones seguras.
"""Operaciones para los bancos globales de tareas y pasos reutilizables."""

from datetime import date, time

from sqlalchemy import text
from sqlalchemy.orm import Session

from ..errors import CatalogError, ErrorCode, success_response
from ..task_indexing import calculate_task_index, lock_student_agendas
from ..task_schedule import validate_task_schedule
from .studs_tasks_db import has_student_relationship


def _management_role(role: str) -> None:
    if role not in {"staff", "parent"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)


def list_predefined_tasks(db: Session) -> dict:
    rows = db.execute(text(
        "SELECT task_id, task_title, task_pictogram_id, task_pictogram_alt_text, "
        "task_image IS NOT NULL AS has_image, task_image_alt_text, task_start_hour, "
        "task_duration, task_category FROM Tasks WHERE task_is_predefined "
        "ORDER BY task_category NULLS LAST, task_title, task_id"
    )).mappings().all()
    tasks = []
    for row in rows:
        item = dict(row)
        has_image = bool(item.pop("has_image"))
        item["task_is_predefined"] = True
        item["image_url"] = f"/student-tasks/predefined-tasks/{item['task_id']}/image" if has_image else None
        tasks.append(item)
    return success_response(tasks=tasks)


def create_predefined_task(db: Session, role: str, username: str, title: str,
                           duration: int, start_hour: time | None,
                           pictogram_id: int | None, pictogram_alt_text: str | None,
                           category: str | None,
                           image: bytes | None = None,
                           image_alt_text: str | None = None) -> dict:
    _management_role(role)
    row = db.execute(text(
        "INSERT INTO Tasks (task_title, task_start_hour, task_duration, task_creator, "
        "task_pictogram_id, task_pictogram_alt_text, task_image, task_image_alt_text, "
        "task_is_predefined, task_category) "
        "VALUES (:title, :start_hour, :duration, :username, :pictogram_id, :alt_text, "
        ":image, :image_alt_text, TRUE, :category) "
        "RETURNING task_id, task_title, task_start_hour, task_duration, task_pictogram_id, "
        "task_pictogram_alt_text, task_image_alt_text, task_is_predefined, task_category"
    ), {"title": title, "start_hour": start_hour, "duration": duration,
        "username": username, "pictogram_id": pictogram_id,
        "alt_text": pictogram_alt_text if pictogram_id is not None else None,
        "image": image, "image_alt_text": image_alt_text,
        "category": category}).mappings().one()
    db.execute(text("INSERT INTO Generic_Task (task_id_fk) VALUES (:task_id)"), {"task_id": row["task_id"]})
    db.commit()
    return success_response(**dict(row))


def update_predefined_task(db: Session, role: str, task_id: int, changes: dict) -> dict:
    _management_role(role)
    allowed = {"task_title", "task_duration", "task_start_hour", "task_pictogram_id",
               "task_pictogram_alt_text", "task_category"}
    changes = {key: value for key, value in changes.items() if key in allowed}
    if not changes:
        raise CatalogError(ErrorCode.NO_UPDATE_FIELDS)
    if "task_pictogram_alt_text" in changes and changes["task_pictogram_alt_text"] is not None:
        pictogram_id = changes.get("task_pictogram_id")
        if "task_pictogram_id" not in changes:
            pictogram_id = db.execute(text(
                "SELECT task_pictogram_id FROM Tasks WHERE task_id = :task_id AND task_is_predefined"
            ), {"task_id": task_id}).scalar_one_or_none()
        if pictogram_id is None:
            raise CatalogError(ErrorCode.INVALID_REQUEST)
    if "task_pictogram_id" in changes and changes["task_pictogram_id"] is None:
        changes["task_pictogram_alt_text"] = None
    elif "task_pictogram_id" in changes and "task_pictogram_alt_text" not in changes:
        changes["task_pictogram_alt_text"] = None
    assignments = ", ".join(f"{key} = :{key}" for key in changes)
    row = db.execute(text(
        f"UPDATE Tasks SET {assignments} WHERE task_id = :task_id AND task_is_predefined "
        "RETURNING task_id, task_title, task_start_hour, task_duration, task_pictogram_id, "
        "task_pictogram_alt_text, task_is_predefined, task_category"
    ), {**changes, "task_id": task_id}).mappings().first()
    if row is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(**dict(row))


def delete_predefined_task(db: Session, role: str, task_id: int) -> dict:
    _management_role(role)
    deleted = db.execute(text(
        "DELETE FROM Tasks WHERE task_id = :task_id AND task_is_predefined RETURNING task_id"
    ), {"task_id": task_id}).scalar_one_or_none()
    if deleted is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(task_id=deleted)


def add_predefined_task(
    db: Session,
    student_username: str,
    template_id: int,
    task_date: date,
    start_hour: time | None = None,
    *,
    creator_role: str = "student",
    creator_username: str | None = None,
) -> dict:
    """Copia una plantilla a la agenda propia o a la de un alumno asociado."""
    actor_username = creator_username or student_username
    if creator_role == "student":
        if actor_username != student_username:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    elif creator_role not in {"staff", "parent"}:
        raise CatalogError(ErrorCode.TASK_CREATOR_REQUIRED)
    elif not has_student_relationship(
        db, creator_role, actor_username, student_username
    ):
        raise CatalogError(ErrorCode.TASK_STUDENT_NOT_ASSOCIATED)

    template = db.execute(text(
        "SELECT task_title, task_duration, task_start_hour, task_pictogram_id, "
        "task_pictogram_alt_text, task_image, task_image_alt_text, task_category "
        "FROM Tasks WHERE task_id = :task_id AND task_is_predefined FOR SHARE"
    ), {"task_id": template_id}).mappings().first()
    if template is None:
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    effective_hour = start_hour if start_hour is not None else template["task_start_hour"]
    validate_task_schedule(creator_role, effective_hour, template["task_duration"])
    try:
        lock_student_agendas(db, [student_username])
        if effective_hour is not None:
            overlap = db.execute(
                text(
                    "SELECT 1 FROM stud_task assigned "
                    "JOIN Tasks task ON task.task_id = assigned.task_id_fk "
                    "WHERE assigned.stud_usr_fk = :student_username "
                    "AND assigned.task_date = :task_date "
                    "AND task.task_start_hour IS NOT NULL "
                    "AND COALESCE(assigned.task_status, 'pending') <> 'not_completed' "
                    "AND task.task_start_hour < :new_start "
                    "    + (:duration * INTERVAL '1 minute') "
                    "AND :new_start < task.task_start_hour "
                    "    + (task.task_duration * INTERVAL '1 minute') "
                    "LIMIT 1"
                ),
                {
                    "student_username": student_username,
                    "task_date": task_date,
                    "new_start": effective_hour,
                    "duration": template["task_duration"],
                },
            ).scalar_one_or_none()
            if overlap is not None:
                raise CatalogError(ErrorCode.TASK_SCHEDULE_OVERLAP)
        index = calculate_task_index(db, student_username, task_date, effective_hour)
        task = db.execute(text(
            "INSERT INTO Tasks (task_title, task_pictogram_id, task_pictogram_alt_text, "
            "task_image, task_image_alt_text, task_start_hour, task_duration, task_creator, "
            "task_is_predefined, task_category) "
            "VALUES (:title, :pictogram_id, :pictogram_alt_text, :image, :image_alt_text, "
            ":start_hour, :duration, :creator_username, FALSE, NULL) RETURNING task_id"
        ), {"title": template["task_title"], "pictogram_id": template["task_pictogram_id"],
            "pictogram_alt_text": template["task_pictogram_alt_text"],
            "image": template["task_image"], "image_alt_text": template["task_image_alt_text"],
            "start_hour": effective_hour, "duration": template["task_duration"],
            "creator_username": actor_username}).scalar_one()
        db.execute(text("INSERT INTO Generic_Task (task_id_fk) VALUES (:task_id)"), {"task_id": task})
        db.execute(text(
            "INSERT INTO stud_task (stud_usr_fk, task_id_fk, task_index, task_date) "
            "VALUES (:username, :task_id, :task_index, :task_date)"
        ), {"username": student_username, "task_id": task, "task_index": index, "task_date": task_date})
        db.execute(text(
            "INSERT INTO Steps (step_description, step_pictogram_id, step_pictogram_alt_text, "
            "step_image, step_image_alt_text, step_finished, step_index, generic_task_id_fk, "
            "step_is_predefined, step_category) "
            "SELECT step_description, step_pictogram_id, step_pictogram_alt_text, step_image, "
            "step_image_alt_text, FALSE, step_index, :new_task_id, FALSE, NULL "
            "FROM Steps WHERE generic_task_id_fk = :template_id ORDER BY step_index NULLS LAST, step_id"
        ), {"new_task_id": task, "template_id": template_id})
        db.commit()
        return success_response(task_id=task, task_title=template["task_title"],
                                stud_usr_fk=student_username, task_creator=actor_username,
                                task_date=task_date, task_index=index, task_start_hour=effective_hour,
                                task_duration=template["task_duration"], task_is_predefined=False)
    except Exception:
        db.rollback()
        raise


def list_predefined_steps(db: Session) -> dict:
    rows = db.execute(text(
        "SELECT step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
        "step_image IS NOT NULL AS has_image, step_image_alt_text, step_category "
        "FROM Steps WHERE step_is_predefined AND generic_task_id_fk IS NULL "
        "ORDER BY step_category NULLS LAST, step_description, step_id"
    )).mappings().all()
    steps = []
    for row in rows:
        item = dict(row)
        has_image = bool(item.pop("has_image"))
        item["step_is_predefined"] = True
        item["image_url"] = f"/student-tasks/predefined-steps/{item['step_id']}/image" if has_image else None
        steps.append(item)
    return success_response(steps=steps)


def create_predefined_step(db: Session, role: str, description: str, pictogram_id: int | None,
                           pictogram_alt_text: str | None, category: str | None,
                           image: bytes | None = None,
                           image_alt_text: str | None = None) -> dict:
    _management_role(role)
    row = db.execute(text(
        "INSERT INTO Steps (step_description, step_pictogram_id, step_pictogram_alt_text, "
        "step_image, step_image_alt_text, step_finished, step_index, generic_task_id_fk, "
        "step_is_predefined, step_category) "
        "VALUES (:description, :pictogram_id, :alt_text, :image, :image_alt_text, "
        "FALSE, NULL, NULL, TRUE, :category) "
        "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
        "step_image_alt_text, "
        "step_is_predefined, step_category"
    ), {"description": description, "pictogram_id": pictogram_id,
        "alt_text": pictogram_alt_text if pictogram_id is not None else None,
        "image": image, "image_alt_text": image_alt_text,
        "category": category}).mappings().one()
    db.commit()
    return success_response(**dict(row))


def update_predefined_step(db: Session, role: str, step_id: int, changes: dict) -> dict:
    _management_role(role)
    allowed = {"step_description", "step_pictogram_id", "step_pictogram_alt_text", "step_category"}
    changes = {key: value for key, value in changes.items() if key in allowed}
    if not changes:
        raise CatalogError(ErrorCode.NO_UPDATE_FIELDS)
    if "step_pictogram_alt_text" in changes and changes["step_pictogram_alt_text"] is not None:
        pictogram_id = changes.get("step_pictogram_id")
        if "step_pictogram_id" not in changes:
            pictogram_id = db.execute(text(
                "SELECT step_pictogram_id FROM Steps WHERE step_id = :step_id "
                "AND step_is_predefined AND generic_task_id_fk IS NULL"
            ), {"step_id": step_id}).scalar_one_or_none()
        if pictogram_id is None:
            raise CatalogError(ErrorCode.INVALID_REQUEST)
    if "step_pictogram_id" in changes and changes["step_pictogram_id"] is None:
        changes["step_pictogram_alt_text"] = None
    elif "step_pictogram_id" in changes and "step_pictogram_alt_text" not in changes:
        changes["step_pictogram_alt_text"] = None
    assignments = ", ".join(f"{key} = :{key}" for key in changes)
    row = db.execute(text(
        f"UPDATE Steps SET {assignments} WHERE step_id = :step_id "
        "AND step_is_predefined AND generic_task_id_fk IS NULL "
        "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, "
        "step_is_predefined, step_category"
    ), {**changes, "step_id": step_id}).mappings().first()
    if row is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(**dict(row))


def delete_predefined_step(db: Session, role: str, step_id: int) -> dict:
    _management_role(role)
    deleted = db.execute(text(
        "DELETE FROM Steps WHERE step_id = :step_id AND step_is_predefined "
        "AND generic_task_id_fk IS NULL RETURNING step_id"
    ), {"step_id": step_id}).scalar_one_or_none()
    if deleted is None:
        db.rollback()
        raise CatalogError(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return success_response(step_id=deleted)


def add_predefined_step(db: Session, username: str, task_id: int, step_id: int,
                        task_date: date) -> dict:
    try:
        template = db.execute(text(
            "SELECT step_description, step_pictogram_id, step_pictogram_alt_text, "
            "step_image, step_image_alt_text FROM Steps WHERE step_id = :step_id "
            "AND step_is_predefined AND generic_task_id_fk IS NULL FOR SHARE"
        ), {"step_id": step_id}).mappings().first()
        if template is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        assigned = db.execute(text(
            "SELECT task.task_id, task.task_title, task.task_pictogram_id, task.task_pictogram_alt_text, "
            "task.task_image, task.task_image_alt_text, task.task_start_hour, task.task_duration, "
            "task.alt_task_id_fk, "
            "(SELECT alt_task_start_hour FROM Alt_Tasks alt WHERE alt.alt_task_id = task.alt_task_id_fk) AS alt_start_hour, "
            "(SELECT alt_task_duration FROM Alt_Tasks alt WHERE alt.alt_task_id = task.alt_task_id_fk) AS alt_duration, "
            "(SELECT alt_task_creator FROM Alt_Tasks alt WHERE alt.alt_task_id = task.alt_task_id_fk) AS alt_creator, "
            "assigned.task_index, assigned.class_name_fk, assigned.task_finished, assigned.task_status, "
            "assigned.task_remaining_seconds, assigned.task_started_at, assigned.task_scheduled_start_hour, "
            "assigned.completed_date, assigned.carried_from_date, "
            "(SELECT COUNT(*) FROM stud_task other WHERE other.task_id_fk = task.task_id "
            "AND other.task_date = assigned.task_date) AS assignment_count "
            "FROM Tasks task JOIN Generic_Task generic ON generic.task_id_fk = task.task_id "
            "JOIN stud_task assigned ON assigned.task_id_fk = task.task_id "
            "WHERE task.task_id = :task_id AND assigned.stud_usr_fk = :username "
            "AND assigned.task_date = :task_date FOR UPDATE OF task, assigned"
        ), {"task_id": task_id, "username": username, "task_date": task_date}).mappings().first()
        if assigned is None:
            raise CatalogError(ErrorCode.TASK_NOT_FOUND)
        target_task_id = task_id
        if assigned["class_name_fk"] is not None or assigned["assignment_count"] > 1:
            # La estructura de Tasks/Steps es compartida. Desasociar la asignación
            # del alumno antes de añadir el paso mantiene intactas las agendas ajenas.
            copied_alt_id = None
            if assigned["alt_task_id_fk"] is not None:
                copied_alt_id = db.execute(text(
                    "INSERT INTO Alt_Tasks (alt_task_start_hour, alt_task_duration, alt_task_creator) "
                    "VALUES (:start_hour, :duration, :creator) RETURNING alt_task_id"
                ), {"start_hour": assigned["alt_start_hour"], "duration": assigned["alt_duration"],
                    "creator": username}).scalar_one()
            target_task_id = db.execute(text(
                "INSERT INTO Tasks (task_title, task_pictogram_id, task_pictogram_alt_text, "
                "task_image, task_image_alt_text, task_start_hour, task_duration, task_creator, "
                "alt_task_id_fk, task_is_predefined, task_category) "
                "VALUES (:title, :pictogram_id, :pictogram_alt_text, :image, :image_alt_text, "
                ":start_hour, :duration, :username, :alt_task_id_fk, FALSE, NULL) RETURNING task_id"
            ), {"title": assigned["task_title"], "pictogram_id": assigned["task_pictogram_id"],
                "pictogram_alt_text": assigned["task_pictogram_alt_text"], "image": assigned["task_image"],
                "image_alt_text": assigned["task_image_alt_text"], "start_hour": assigned["task_start_hour"],
                "duration": assigned["task_duration"], "username": username,
                "alt_task_id_fk": copied_alt_id}).scalar_one()
            db.execute(text("INSERT INTO Generic_Task (task_id_fk) VALUES (:task_id)"), {"task_id": target_task_id})
            old_steps = db.execute(text(
                "SELECT step.step_id, step.step_description, step.step_pictogram_id, "
                "step.step_pictogram_alt_text, step.step_image, step.step_image_alt_text, step.step_index, "
                "COALESCE(progress.step_finished, FALSE) AS step_finished FROM Steps step "
                "LEFT JOIN stud_step progress ON progress.step_id_fk = step.step_id "
                "AND progress.stud_usr_fk = :username AND progress.task_date = :task_date "
                "WHERE step.generic_task_id_fk = :task_id ORDER BY step.step_index NULLS LAST, step.step_id"
            ), {"username": username, "task_date": task_date, "task_id": task_id}).mappings().all()
            for old_step in old_steps:
                new_step_id = db.execute(text(
                    "INSERT INTO Steps (step_description, step_pictogram_id, step_pictogram_alt_text, "
                    "step_image, step_image_alt_text, step_finished, step_index, generic_task_id_fk, "
                    "step_is_predefined, step_category) VALUES (:description, :pictogram_id, :alt_text, "
                    ":image, :image_alt_text, FALSE, :step_index, :task_id, FALSE, NULL) RETURNING step_id"
                ), {"description": old_step["step_description"], "pictogram_id": old_step["step_pictogram_id"],
                    "alt_text": old_step["step_pictogram_alt_text"], "image": old_step["step_image"],
                    "image_alt_text": old_step["step_image_alt_text"], "step_index": old_step["step_index"],
                    "task_id": target_task_id}).scalar_one()
                if old_step["step_finished"]:
                    db.execute(text(
                        "INSERT INTO stud_step (stud_usr_fk, step_id_fk, task_date, step_finished) "
                        "VALUES (:username, :step_id, :task_date, TRUE)"
                    ), {"username": username, "step_id": new_step_id, "task_date": task_date})
            db.execute(text(
                "DELETE FROM stud_task WHERE stud_usr_fk = :username AND task_id_fk = :old_task_id "
                "AND task_index = :task_index AND task_date = :task_date"
            ), {"username": username, "old_task_id": task_id, "task_index": assigned["task_index"],
                "task_date": task_date})
            db.execute(text(
                "INSERT INTO stud_task (stud_usr_fk, task_id_fk, task_index, task_date, task_finished, "
                "task_status, task_remaining_seconds, task_started_at, task_scheduled_start_hour, "
                "completed_date, carried_from_date) VALUES (:username, :task_id, :task_index, :task_date, "
                ":finished, :status, :remaining, :started_at, :scheduled_start, :completed_date, :carried_from)"
            ), {"username": username, "task_id": target_task_id, "task_index": assigned["task_index"],
                "task_date": task_date, "finished": assigned["task_finished"], "status": assigned["task_status"],
                "remaining": assigned["task_remaining_seconds"], "started_at": assigned["task_started_at"],
                "scheduled_start": assigned["task_scheduled_start_hour"],
                "completed_date": assigned["completed_date"], "carried_from": assigned["carried_from_date"]})
        index = db.execute(text(
            "SELECT COALESCE(MAX(step_index), -1) + 1 FROM Steps WHERE generic_task_id_fk = :task_id"
        ), {"task_id": target_task_id}).scalar_one()
        row = db.execute(text(
            "INSERT INTO Steps (step_description, step_pictogram_id, step_pictogram_alt_text, "
            "step_image, step_image_alt_text, step_finished, step_index, generic_task_id_fk, "
            "step_is_predefined, step_category) VALUES (:description, :pictogram_id, :alt_text, "
            ":image, :image_alt_text, FALSE, :step_index, :task_id, FALSE, NULL) "
            "RETURNING step_id, step_description, step_pictogram_id, step_pictogram_alt_text, step_index"
        ), {"description": template["step_description"], "pictogram_id": template["step_pictogram_id"],
            "alt_text": template["step_pictogram_alt_text"], "image": template["step_image"],
            "image_alt_text": template["step_image_alt_text"], "step_index": index,
            "task_id": target_task_id}).mappings().one()
        db.execute(text(
            "UPDATE stud_task SET task_finished = FALSE, task_status = 'pending', completed_date = NULL, "
            "task_remaining_seconds = NULL, task_started_at = NULL WHERE stud_usr_fk = :username "
            "AND task_id_fk = :task_id AND task_date = :task_date"
        ), {"username": username, "task_id": target_task_id, "task_date": task_date})
        db.commit()
        return success_response(task_id=target_task_id, original_task_id=task_id,
                                copied_for_student=target_task_id != task_id,
                                task_date=task_date, **dict(row))
    except CatalogError:
        db.rollback()
        raise
    except Exception:
        db.rollback()
        raise
