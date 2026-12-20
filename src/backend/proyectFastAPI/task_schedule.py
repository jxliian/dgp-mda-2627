from datetime import date, time

from sqlalchemy import bindparam, text
from sqlalchemy.orm import Session

from .errors import CatalogError, ErrorCode

SCHOOL_START_SECONDS = 9 * 60 * 60
SCHOOL_END_SECONDS = 15 * 60 * 60
DAY_SECONDS = 24 * 60 * 60


def _time_to_seconds(value: time) -> float:
    return (
        value.hour * 60 * 60
        + value.minute * 60
        + value.second
        + value.microsecond / 1_000_000
    )


def lock_student_agendas(db: Session, student_usernames: list[str]) -> None:
    """Bloquea las filas de alumnos en orden estable para serializar cambios de agenda."""
    for username in sorted(set(student_usernames)):
        db.execute(
            text("SELECT stud_usr FROM Student WHERE stud_usr = :username FOR UPDATE"),
            {"username": username},
        ).scalar_one()


def validate_task_schedule(
    creator_role: str,
    task_start_hour: time,
    task_duration_minutes: int,
) -> None:
    """Valida el intervalo de una tarea según el horario permitido para su rol."""
    if task_duration_minutes is None or task_duration_minutes <= 0:
        raise CatalogError(ErrorCode.INVALID_REQUEST)
    if task_start_hour is None:
        raise CatalogError(ErrorCode.INVALID_REQUEST)

    start_seconds = _time_to_seconds(task_start_hour)
    end_seconds = start_seconds + task_duration_minutes * 60

    if creator_role == "staff":
        if start_seconds < SCHOOL_START_SECONDS or end_seconds > SCHOOL_END_SECONDS:
            raise CatalogError(ErrorCode.STAFF_TASK_OUTSIDE_SCHOOL_HOURS)
        return

    if creator_role in {"parent", "student"}:
        if start_seconds < SCHOOL_START_SECONDS:
            overlaps_school = end_seconds > SCHOOL_START_SECONDS
        elif start_seconds < SCHOOL_END_SECONDS:
            overlaps_school = True
        else:
            next_school_start = DAY_SECONDS + SCHOOL_START_SECONDS
            overlaps_school = end_seconds > next_school_start
        if overlaps_school:
            error_code = (
                ErrorCode.STUDENT_TASK_OUTSIDE_SCHOOL_HOURS
                if creator_role == "student"
                else ErrorCode.PARENT_TASK_DURING_SCHOOL_HOURS
            )
            raise CatalogError(error_code)


def ensure_no_task_overlap(
    db: Session,
    student_usernames: list[str],
    task_date: date,
    task_start_hour: time,
    task_duration_minutes: int,
    exclude_task_id: int | None = None,
) -> None:
    """Comprueba que el intervalo no se solape con otra tarea visible de los alumnos."""
    if not student_usernames:
        return
    new_start = _time_to_seconds(task_start_hour)
    new_end = new_start + task_duration_minutes * 60
    exclude_clause = ""
    params: dict = {
        "students": list(student_usernames),
        "task_date": task_date,
    }
    if exclude_task_id is not None:
        exclude_clause = " AND assigned.task_id_fk <> :exclude_task_id"
        params["exclude_task_id"] = exclude_task_id

    rows = db.execute(
        text(
            "SELECT assigned.stud_usr_fk, task.task_id, "
            "COALESCE(assigned.task_scheduled_start_hour, task.task_start_hour) AS start_hour, "
            "task.task_duration "
            "FROM stud_task assigned "
            "JOIN Tasks task ON task.task_id = assigned.task_id_fk "
            "WHERE assigned.stud_usr_fk IN :students "
            "AND assigned.task_date = :task_date "
            "AND assigned.task_visible IS TRUE"
            f"{exclude_clause}"
        ).bindparams(bindparam("students", expanding=True)),
        params,
    ).mappings().all()

    for row in rows:
        existing_start = _time_to_seconds(row["start_hour"])
        existing_end = existing_start + row["task_duration"] * 60
        if new_start < existing_end and new_end > existing_start:
            raise CatalogError(ErrorCode.TASK_SCHEDULE_OVERLAP)
