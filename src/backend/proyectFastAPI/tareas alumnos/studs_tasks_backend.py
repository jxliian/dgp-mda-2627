from datetime import date, time
from importlib import import_module
from typing import Annotated, Literal
from urllib.parse import quote

from fastapi import APIRouter, Depends, File, Form, Path, Query, Response, UploadFile
from pydantic import BaseModel, ConfigDict, Field, StrictBool, StrictInt, field_validator
from sqlalchemy.orm import Session

from ..DB.database import get_db
from ..auth.auth_backend import get_current_user
from ..errors import CatalogError, ErrorCode, raise_api_error
from ..gestion_usuarios.users_mng_backend import MAX_AVATAR_BYTES, _image_media_type

tasks_db = import_module(".studs_tasks_db", package=__package__)

router = APIRouter(prefix="/student-tasks", tags=["student tasks"])
UsernamePath = Annotated[str, Path(min_length=1, max_length=50, pattern=r"^\S+$")]


def _run_db_operation(operation, *args):
    """Convierte errores catalogados de la capa de datos en respuestas API."""
    try:
        return operation(*args)
    except CatalogError as exc:
        raise_api_error(exc.code)


async def read_step_image(file: UploadFile) -> tuple[bytes, str]:
    """Lee y valida una imagen PNG, JPEG o WebP de hasta 5 MB para un paso."""
    try:
        image = await file.read(MAX_AVATAR_BYTES + 1)
        if len(image) > MAX_AVATAR_BYTES:
            raise_api_error(ErrorCode.AVATAR_TOO_LARGE)
        media_type = _image_media_type(image)
        if media_type is None:
            raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
        return image, media_type
    finally:
        await file.close()


class CreateTaskRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    task_title: str = Field(strict=True, min_length=1, max_length=100)
    task_date: date
    task_start_hour: time | None = None
    task_duration: StrictInt = Field(gt=0)
    alt_task_id_fk: StrictInt | None = Field(default=None, gt=0)
    task_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    task_pictogram_alt_text: str | None = Field(default=None, max_length=255)

    @field_validator("task_title")
    @classmethod
    def validate_task_title(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("El título no puede estar vacío")
        return value

    @field_validator("task_start_hour")
    @classmethod
    def validate_task_start_hour(cls, value: time | None) -> time | None:
        if value is not None and value.utcoffset() is not None:
            raise ValueError("La hora debe expresarse sin zona horaria")
        return value

    @field_validator("task_pictogram_alt_text")
    @classmethod
    def clean_task_alt_text(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None


class SetAlternativeTaskRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    alt_task_id_fk: StrictInt | None = Field(gt=0)


class CreateTaskStepRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    step_description: str = Field(strict=True, min_length=1)
    step_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    step_pictogram_alt_text: str | None = Field(default=None, max_length=255)

    @field_validator("step_description")
    @classmethod
    def validate_step_description(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("La descripción del paso no puede estar vacía")
        return value

    @field_validator("step_pictogram_alt_text")
    @classmethod
    def clean_step_alt_text(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None


class ReorderTaskStepsRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    step_ids: list[StrictInt]

    @field_validator("step_ids")
    @classmethod
    def validate_step_ids(cls, value: list[int]) -> list[int]:
        if any(step_id <= 0 for step_id in value) or len(value) != len(set(value)):
            raise ValueError("Los identificadores deben ser positivos y no repetirse")
        return value


class UpdateTaskStepRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    step_description: str | None = Field(default=None, strict=True, min_length=1)
    step_index: StrictInt | None = Field(default=None, ge=0)
    step_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    step_pictogram_alt_text: str | None = Field(default=None, max_length=255)

    @field_validator("step_description")
    @classmethod
    def validate_step_description(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        if not value:
            raise ValueError("La descripción del paso no puede estar vacía")
        return value

    @field_validator("step_pictogram_alt_text")
    @classmethod
    def clean_step_alt_text(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None


class UpdateTaskProgressRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    step_id: StrictInt | None = Field(default=None, gt=0)
    step_finished: StrictBool | None = None
    complete: StrictBool | None = None
    task_status: Literal["completed", "not_completed"] | None = None


@router.post("/{task_id}/steps", status_code=201)
def create_task_step(
    task_id: Annotated[int, Path(gt=0)],
    payload: CreateTaskStepRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Añade un paso a una tarea individual propia o a una tarea propia del alumno."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.create_task_step,
        db,
        user["role"],
        user["username"],
        task_id,
        payload.step_description,
        None,
        payload.step_pictogram_id,
        payload.step_pictogram_alt_text,
    )


@router.put("/{task_id}/steps/order")
def reorder_individual_task_steps(
    task_id: Annotated[int, Path(gt=0)],
    payload: ReorderTaskStepsRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Cambia el orden de pasos de una tarea individual creada por el personal."""
    if user["role"] != "staff":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(
        tasks_db.reorder_task_steps,
        db,
        "staff",
        user["username"],
        task_id,
        payload.step_ids,
    )


@router.put("/{task_id}/steps/{step_id}")
def update_individual_task_step(
    task_id: Annotated[int, Path(gt=0)],
    step_id: Annotated[int, Path(gt=0)],
    payload: UpdateTaskStepRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Edita un paso de una tarea individual propia y autorizada."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(
        tasks_db.update_task_step,
        db,
        user["role"],
        user["username"],
        task_id,
        step_id,
        payload.step_description,
        payload.step_index,
        None,
        payload.step_pictogram_id,
        "step_pictogram_id" in payload.model_fields_set,
        payload.step_pictogram_alt_text,
        "step_pictogram_alt_text" in payload.model_fields_set,
    )


@router.delete("/{task_id}/steps/{step_id}")
def delete_task_step(
    task_id: Annotated[int, Path(gt=0)],
    step_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Elimina un paso de una tarea individual autorizada."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.delete_task_step,
        db,
        user["role"],
        user["username"],
        task_id,
        step_id,
    )


@router.put("/{task_id}/image")
async def update_individual_task_image(
    task_id: Annotated[int, Path(gt=0)],
    file: UploadFile = File(...),
    alt_text: str | None = Form(None, max_length=255),
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Sube o reemplaza la imagen de apoyo visual de una tarea individual."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    image, media_type = await read_step_image(file)
    result = _run_db_operation(
        tasks_db.set_task_image,
        db,
        user["role"],
        user["username"],
        task_id,
        image,
        alt_text,
    )
    return {**result, "media_type": media_type}


@router.delete("/{task_id}/image")
def delete_individual_task_image(
    task_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Retira la imagen de una tarea individual sin borrar la tarea."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.delete_task_image,
        db,
        user["role"],
        user["username"],
        task_id,
    )


@router.get("/{task_id}/image")
def get_task_image(
    task_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> Response:
    """Sirve la imagen binaria de una tarea al alumno asignado o a sus responsables."""
    if user["role"] not in {"student", "parent", "staff"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    result = _run_db_operation(
        tasks_db.get_task_image,
        db,
        user["role"],
        user["username"],
        task_id,
    )
    image = result["task_image"]
    media_type = _image_media_type(image)
    if media_type is None:
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    return Response(
        content=image,
        media_type=media_type,
        headers={
            "Cache-Control": "no-store",
            "X-Alt-Text": quote(result["task_image_alt_text"], safe=""),
        },
    )


@router.put("/{task_id}/steps/{step_id}/image")
async def update_individual_task_step_image(
    task_id: Annotated[int, Path(gt=0)],
    step_id: Annotated[int, Path(gt=0)],
    file: UploadFile = File(...),
    alt_text: str | None = Form(None, max_length=255),
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Sube o reemplaza la imagen de apoyo visual de un paso de una tarea individual."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    image, media_type = await read_step_image(file)
    result = _run_db_operation(
        tasks_db.set_task_step_image,
        db,
        user["role"],
        user["username"],
        task_id,
        step_id,
        image,
        alt_text,
    )
    return {**result, "media_type": media_type}


@router.delete("/{task_id}/steps/{step_id}/image")
def delete_individual_task_step_image(
    task_id: Annotated[int, Path(gt=0)],
    step_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Retira la imagen de un paso de una tarea individual sin borrar el paso."""
    if user["role"] not in {"staff", "parent", "student"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.delete_task_step_image,
        db,
        user["role"],
        user["username"],
        task_id,
        step_id,
    )


@router.get("/{task_id}/steps/{step_id}/image")
def get_task_step_image(
    task_id: Annotated[int, Path(gt=0)],
    step_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> Response:
    """Sirve la imagen binaria de un paso al alumno asignado o a sus responsables."""
    if user["role"] not in {"student", "parent", "staff"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    result = _run_db_operation(
        tasks_db.get_task_step_image,
        db,
        user["role"],
        user["username"],
        task_id,
        step_id,
    )
    image = result["step_image"]
    media_type = _image_media_type(image)
    if media_type is None:
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    return Response(
        content=image,
        media_type=media_type,
        headers={
            "Cache-Control": "no-store",
            "X-Alt-Text": quote(result["step_image_alt_text"], safe=""),
        },
    )


@router.post("/students/{student_username}", status_code=201)
def create_student_task(
    student_username: UsernamePath,
    payload: CreateTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Crea y asigna una tarea a un alumno asociado al usuario autenticado."""
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.create_task,
        db,
        user["role"],
        user["username"],
        student_username,
        payload.task_title,
        payload.task_date,
        payload.task_start_hour,
        payload.task_duration,
        payload.alt_task_id_fk,
        payload.task_pictogram_id,
        payload.task_pictogram_alt_text,
    )


@router.get("/students/{student_username}")
def get_student_tasks(
    student_username: UsernamePath,
    task_date: date,
    class_name: Annotated[str | None, Query(min_length=1, max_length=50)] = None,
    finished: bool | None = None,
    creator_role: Literal["staff", "parent", "student"] | None = None,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Consulta las tareas de un alumno asociado al personal o tutor autenticado.

    Filtros opcionales (SCRUM-692), combinables entre sí:
    - class_name: solo las tareas asignadas a toda esa clase.
    - finished: true para completadas, false para pendientes.
    - creator_role: solo las creadas por personal, familia o el propio alumno.
    """
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.list_student_tasks,
        db,
        user["role"],
        user["username"],
        student_username,
        task_date,
        class_name,
        finished,
        creator_role,
    )


@router.put("/students/{student_username}/{task_id}")
def update_student_task(
    student_username: UsernamePath,
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    payload: CreateTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Modifica una tarea individual en la agenda de un alumno asociado al usuario."""
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.update_student_task,
        db,
        user["role"],
        user["username"],
        student_username,
        task_id,
        task_date,
        payload.task_title,
        payload.task_date,
        payload.task_start_hour,
        payload.task_duration,
        payload.alt_task_id_fk,
        payload.task_pictogram_id,
        payload.task_pictogram_alt_text,
    )


@router.post("/me", status_code=201)
def create_my_task(
    payload: CreateTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Crea una tarea para el alumno autenticado con horario o solo duración."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.create_task,
        db,
        "student",
        user["username"],
        user["username"],
        payload.task_title,
        payload.task_date,
        payload.task_start_hour,
        payload.task_duration,
        payload.alt_task_id_fk,
        payload.task_pictogram_id,
        payload.task_pictogram_alt_text,
    )


@router.get("/me")
def get_my_tasks(
    task_date: date,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Consulta las tareas del alumno autenticado si tiene permiso de modificación."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.list_student_tasks,
        db,
        "student",
        user["username"],
        user["username"],
        task_date,
    )


@router.post("/me/{task_id}/pause")
def pause_my_task(
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Pausa el temporizador de una tarea propia en curso."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(tasks_db.pause_student_task, db, user["username"], task_id, task_date)


@router.post("/me/{task_id}/resume")
def resume_my_task(
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Reanuda una tarea pausada o inicia una pendiente."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(tasks_db.start_student_task, db, user["username"], task_id, task_date)


@router.get("/parents/me/task-notifications")
def get_my_task_notifications(
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Lista avisos pendientes sobre conflictos de agenda de los alumnos asociados."""
    if user["role"] != "parent":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return tasks_db.list_parent_task_notifications(db, user["username"])


@router.patch("/parents/me/task-notifications/{notification_id}/read")
def mark_my_task_notification_read(
    notification_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Marca como leído un aviso de uno de los alumnos asociados al tutor."""
    if user["role"] != "parent":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(
        tasks_db.mark_parent_task_notification_read, db, user["username"], notification_id
    )


@router.get("/staff/me/task-notifications")
def get_my_staff_task_notifications(
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Lista avisos de tareas escolares que no se pudieron reanudar."""
    if user["role"] != "staff":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return tasks_db.list_staff_task_notifications(db, user["username"])


@router.patch("/staff/me/task-notifications/{notification_id}/read")
def mark_my_staff_task_notification_read(
    notification_id: Annotated[int, Path(gt=0)],
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Marca como leído un aviso dirigido a ese miembro del personal."""
    if user["role"] != "staff":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run_db_operation(
        tasks_db.mark_staff_task_notification_read, db, user["username"], notification_id
    )


@router.put("/me/{task_id}")
def update_my_task(
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    payload: CreateTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Modifica una tarea propia del alumno autenticado reutilizando update_student_task."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.update_student_task,
        db,
        "student",
        user["username"],
        user["username"],
        task_id,
        task_date,
        payload.task_title,
        payload.task_date,
        payload.task_start_hour,
        payload.task_duration,
        payload.alt_task_id_fk,
        payload.task_pictogram_id,
        payload.task_pictogram_alt_text,
    )


@router.patch("/me/{task_id}/progress")
def update_my_task_progress(
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    payload: UpdateTaskProgressRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Marca pasos como completados y marca una tarea como completada o no completada."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.update_student_task_progress,
        db,
        user["username"],
        task_id,
        task_date,
        payload.step_id,
        payload.step_finished,
        payload.complete,
        payload.task_status,
    )


@router.put("/{task_id}/alternative")
def set_task_alternative(
    task_id: Annotated[int, Path(gt=0)],
    payload: SetAlternativeTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Asocia o desasocia una tarea alternativa de una tarea del usuario autenticado."""
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.set_alternative_task,
        db,
        user["role"],
        user["username"],
        task_id,
        payload.alt_task_id_fk,
    )


@router.delete("/students/{student_username}/{task_id}")
def delete_student_task(
    student_username: UsernamePath,
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Quita una tarea de la agenda del alumno asociado al usuario."""
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.delete_student_task,
        db,
        user["role"],
        user["username"],
        student_username,
        task_id,
        task_date,
    )


@router.delete("/me/{task_id}")
def delete_my_task(
    task_id: Annotated[int, Path(gt=0)],
    task_date: date,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Elimina una tarea propia del alumno si está fuera del horario escolar."""
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)

    return _run_db_operation(
        tasks_db.delete_student_task,
        db,
        "student",
        user["username"],
        user["username"],
        task_id,
        task_date,
    )
