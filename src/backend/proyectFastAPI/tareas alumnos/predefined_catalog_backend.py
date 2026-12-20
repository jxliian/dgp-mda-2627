# Pautas de calidad: prioriza accesibilidad, responsive, coherencia, reutilización, mínimo
# hardcodeo, pictogramas compartidos y revisión. Pregunta ante ambigüedades;
# el backend solo se cambia con petición expresa y los permisos se verifican aquí.
"""API del banco global de tareas y pasos reutilizables."""

import base64
import binascii
from datetime import date, time
from importlib import import_module
from urllib.parse import quote
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, Path, Response, UploadFile
from pydantic import BaseModel, ConfigDict, Field, StrictInt, field_validator, model_validator
from sqlalchemy import text
from sqlalchemy.orm import Session

from ..DB.database import get_db
from ..auth.auth_backend import get_current_user
from ..errors import CatalogError, ErrorCode, raise_api_error
from . import predefined_catalog_db as catalog_db
task_backend = import_module(".studs_tasks_backend", package=__package__)
from ..gestion_usuarios.users_mng_backend import MAX_AVATAR_BYTES, _image_media_type

router = APIRouter(prefix="/student-tasks", tags=["predefined task bank"])


def _run(operation, *args, **kwargs):
    try:
        return operation(*args, **kwargs)
    except CatalogError as exc:
        raise_api_error(exc.code)


def _adult(user: dict) -> None:
    if user["role"] not in {"staff", "parent"}:
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)


def _decode_template_image(encoded: str | None) -> bytes | None:
    """Decodifica y valida imágenes pequeñas adjuntas al crear plantillas."""
    if encoded is None:
        return None
    try:
        image = base64.b64decode(encoded, validate=True)
    except (binascii.Error, ValueError):
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    if len(image) > MAX_AVATAR_BYTES:
        raise_api_error(ErrorCode.AVATAR_TOO_LARGE)
    if _image_media_type(image) is None:
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    return image


class PredefinedTaskRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    task_title: str = Field(strict=True, min_length=1, max_length=100)
    task_duration: StrictInt = Field(gt=0)
    task_start_hour: time
    task_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    task_pictogram_alt_text: str | None = Field(default=None, max_length=255)
    task_category: str | None = Field(default=None, max_length=100)
    task_image_base64: str | None = Field(default=None, max_length=7_000_000)
    task_image_alt_text: str | None = Field(default=None, max_length=255)

    @field_validator("task_title")
    @classmethod
    def clean_title(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("El título no puede estar vacío")
        return value

    @field_validator("task_start_hour")
    @classmethod
    def validate_start_hour(cls, value: time) -> time:
        if value.utcoffset() is not None:
            raise ValueError("La hora debe expresarse sin zona horaria")
        return value

    @field_validator("task_category", "task_pictogram_alt_text")
    @classmethod
    def clean_optional_text(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None

    @model_validator(mode="after")
    def one_visual_support(self):
        if self.task_pictogram_id is not None and self.task_image_base64 is not None:
            raise ValueError("Elige un pictograma o una imagen, no ambos")
        if self.task_image_alt_text is not None and self.task_image_base64 is None:
            raise ValueError("El texto alternativo requiere una imagen")
        return self


class UpdatePredefinedTaskRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    task_title: str | None = Field(default=None, strict=True, min_length=1, max_length=100)
    task_duration: StrictInt | None = Field(default=None, gt=0)
    task_start_hour: time | None = None
    task_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    task_pictogram_alt_text: str | None = Field(default=None, max_length=255)
    task_category: str | None = Field(default=None, max_length=100)

    @field_validator("task_title")
    @classmethod
    def clean_updated_title(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        if not value:
            raise ValueError("El título no puede estar vacío")
        return value

    @field_validator("task_start_hour")
    @classmethod
    def validate_updated_start_hour(cls, value: time | None) -> time | None:
        if value is not None and value.utcoffset() is not None:
            raise ValueError("La hora debe expresarse sin zona horaria")
        return value

    @field_validator("task_category", "task_pictogram_alt_text")
    @classmethod
    def clean_metadata(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None


class PredefinedStepRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    step_description: str = Field(strict=True, min_length=1)
    step_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    step_pictogram_alt_text: str | None = Field(default=None, max_length=255)
    step_category: str | None = Field(default=None, max_length=100)
    step_image_base64: str | None = Field(default=None, max_length=7_000_000)
    step_image_alt_text: str | None = Field(default=None, max_length=255)

    @field_validator("step_description")
    @classmethod
    def clean_description(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("La descripción no puede estar vacía")
        return value

    @field_validator("step_category", "step_pictogram_alt_text")
    @classmethod
    def clean_optional_text(cls, value: str | None) -> str | None:
        value = value.strip() if value is not None else None
        return value or None

    @model_validator(mode="after")
    def one_visual_support(self):
        if self.step_pictogram_id is not None and self.step_image_base64 is not None:
            raise ValueError("Elige un pictograma o una imagen, no ambos")
        if self.step_image_alt_text is not None and self.step_image_base64 is None:
            raise ValueError("El texto alternativo requiere una imagen")
        return self


class UpdatePredefinedStepRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    step_description: str | None = Field(default=None, strict=True, min_length=1)
    step_pictogram_id: StrictInt | None = Field(default=None, gt=0)
    step_pictogram_alt_text: str | None = Field(default=None, max_length=255)
    step_category: str | None = Field(default=None, max_length=100)

    @field_validator("step_description", "step_category", "step_pictogram_alt_text")
    @classmethod
    def clean_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        return value or None


class AddPredefinedTaskRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    task_date: date
    task_start_hour: time | None = None

    @field_validator("task_start_hour")
    @classmethod
    def validate_start_hour(cls, value: time | None) -> time | None:
        if value is not None and value.utcoffset() is not None:
            raise ValueError("La hora debe expresarse sin zona horaria")
        return value


@router.get("/predefined-tasks")
def get_predefined_tasks(db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    return catalog_db.list_predefined_tasks(db)


@router.post("/predefined-tasks", status_code=201)
def create_predefined_task(payload: PredefinedTaskRequest, db: Session = Depends(get_db),
                           user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    image = _decode_template_image(payload.task_image_base64)
    image_alt_text = (payload.task_image_alt_text or payload.task_title).strip() if image else None
    return _run(catalog_db.create_predefined_task, db, user["role"], user["username"],
                payload.task_title, payload.task_duration, payload.task_start_hour,
                payload.task_pictogram_id, payload.task_pictogram_alt_text, payload.task_category,
                image, image_alt_text)


@router.put("/predefined-tasks/{task_id}")
def update_predefined_task(task_id: Annotated[int, Path(gt=0)], payload: UpdatePredefinedTaskRequest,
                           db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    changes = payload.model_dump(exclude_unset=True)
    if any(
        changes.get(field, True) is None
        for field in ("task_title", "task_duration", "task_start_hour")
    ):
        raise_api_error(ErrorCode.INVALID_REQUEST)
    if "task_title" in changes and changes["task_title"] is not None:
        changes["task_title"] = changes["task_title"].strip()
        if not changes["task_title"]:
            raise_api_error(ErrorCode.INVALID_REQUEST)
    return _run(catalog_db.update_predefined_task, db, user["role"], task_id, changes)


@router.delete("/predefined-tasks/{task_id}")
def delete_predefined_task(task_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                           user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    return _run(catalog_db.delete_predefined_task, db, user["role"], task_id)


@router.put("/predefined-tasks/{task_id}/image")
async def update_predefined_task_image(task_id: Annotated[int, Path(gt=0)], file: UploadFile = File(...),
                                       alt_text: str | None = Form(None, max_length=255),
                                       db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    image, media_type = await task_backend.read_step_image(file)
    alt = (alt_text or "").strip() or "Imagen de la tarea predefinida"
    row = db.execute(text(
        "UPDATE Tasks SET task_image = :image, task_image_alt_text = :alt "
        "WHERE task_id = :task_id AND task_is_predefined RETURNING task_id, task_image_alt_text"
    ), {"image": image, "alt": alt[:255], "task_id": task_id}).mappings().first()
    if row is None:
        db.rollback()
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return {"errorCode": 0, "details": "successful", **dict(row), "media_type": media_type}


@router.get("/predefined-tasks/{task_id}/image")
def get_predefined_task_image(task_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                              user: dict = Depends(get_current_user)) -> Response:
    row = db.execute(text(
        "SELECT task_image, task_image_alt_text FROM Tasks "
        "WHERE task_id = :task_id AND task_is_predefined AND task_image IS NOT NULL"
    ), {"task_id": task_id}).mappings().first()
    if row is None:
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    media_type = _image_media_type(row["task_image"])
    if media_type is None:
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    return Response(content=bytes(row["task_image"]), media_type=media_type,
                    headers={"Cache-Control": "no-store", "X-Alt-Text": quote(row["task_image_alt_text"], safe="")})


@router.delete("/predefined-tasks/{task_id}/image")
def delete_predefined_task_image(task_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                                 user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    row = db.execute(text(
        "UPDATE Tasks SET task_image = NULL, task_image_alt_text = NULL "
        "WHERE task_id = :task_id AND task_is_predefined RETURNING task_id"
    ), {"task_id": task_id}).scalar_one_or_none()
    if row is None:
        db.rollback()
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return {"errorCode": 0, "details": "successful", "task_id": row}


@router.post("/me/predefined-tasks/{template_id}", status_code=201)
def add_predefined_task_to_agenda(template_id: Annotated[int, Path(gt=0)], payload: AddPredefinedTaskRequest,
                                  db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run(catalog_db.add_predefined_task, db, user["username"], template_id,
                payload.task_date, payload.task_start_hour)


@router.post(
    "/students/{student_username}/predefined-tasks/{template_id}",
    status_code=201,
)
def add_predefined_task_for_student(
    student_username: Annotated[
        str, Path(min_length=1, max_length=50, pattern=r"^\S+$")
    ],
    template_id: Annotated[int, Path(gt=0)],
    payload: AddPredefinedTaskRequest,
    db: Session = Depends(get_db),
    user: dict = Depends(get_current_user),
) -> dict:
    """Asigna una plantilla a un alumno vinculado al tutor o personal."""
    _adult(user)
    return _run(
        catalog_db.add_predefined_task,
        db,
        student_username,
        template_id,
        payload.task_date,
        payload.task_start_hour,
        creator_role=user["role"],
        creator_username=user["username"],
    )


@router.get("/predefined-steps")
def get_predefined_steps(db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    return catalog_db.list_predefined_steps(db)


@router.post("/predefined-steps", status_code=201)
def create_predefined_step(payload: PredefinedStepRequest, db: Session = Depends(get_db),
                           user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    image = _decode_template_image(payload.step_image_base64)
    image_alt_text = (payload.step_image_alt_text or payload.step_description).strip() if image else None
    return _run(catalog_db.create_predefined_step, db, user["role"], payload.step_description,
                payload.step_pictogram_id, payload.step_pictogram_alt_text, payload.step_category,
                image, image_alt_text)


@router.put("/predefined-steps/{step_id}")
def update_predefined_step(step_id: Annotated[int, Path(gt=0)], payload: UpdatePredefinedStepRequest,
                           db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    changes = payload.model_dump(exclude_unset=True)
    if "step_description" in changes and changes["step_description"] is None:
        raise_api_error(ErrorCode.INVALID_REQUEST)
    if "step_description" in changes and changes["step_description"] is not None:
        changes["step_description"] = changes["step_description"].strip()
        if not changes["step_description"]:
            raise_api_error(ErrorCode.INVALID_REQUEST)
    return _run(catalog_db.update_predefined_step, db, user["role"], step_id, changes)


@router.delete("/predefined-steps/{step_id}")
def delete_predefined_step(step_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                           user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    return _run(catalog_db.delete_predefined_step, db, user["role"], step_id)


@router.put("/predefined-steps/{step_id}/image")
async def update_predefined_step_image(step_id: Annotated[int, Path(gt=0)], file: UploadFile = File(...),
                                       alt_text: str | None = Form(None, max_length=255),
                                       db: Session = Depends(get_db), user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    image, media_type = await task_backend.read_step_image(file)
    alt = (alt_text or "").strip() or "Imagen del paso predefinido"
    row = db.execute(text(
        "UPDATE Steps SET step_image = :image, step_image_alt_text = :alt "
        "WHERE step_id = :step_id AND step_is_predefined AND generic_task_id_fk IS NULL "
        "RETURNING step_id, step_image_alt_text"
    ), {"image": image, "alt": alt[:255], "step_id": step_id}).mappings().first()
    if row is None:
        db.rollback()
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return {"errorCode": 0, "details": "successful", **dict(row), "media_type": media_type}


@router.get("/predefined-steps/{step_id}/image")
def get_predefined_step_image(step_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                              user: dict = Depends(get_current_user)) -> Response:
    row = db.execute(text(
        "SELECT step_image, step_image_alt_text FROM Steps WHERE step_id = :step_id "
        "AND step_is_predefined AND generic_task_id_fk IS NULL AND step_image IS NOT NULL"
    ), {"step_id": step_id}).mappings().first()
    if row is None:
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    media_type = _image_media_type(row["step_image"])
    if media_type is None:
        raise_api_error(ErrorCode.AVATAR_INVALID_IMAGE)
    return Response(content=bytes(row["step_image"]), media_type=media_type,
                    headers={"Cache-Control": "no-store", "X-Alt-Text": quote(row["step_image_alt_text"], safe="")})


@router.delete("/predefined-steps/{step_id}/image")
def delete_predefined_step_image(step_id: Annotated[int, Path(gt=0)], db: Session = Depends(get_db),
                                 user: dict = Depends(get_current_user)) -> dict:
    _adult(user)
    row = db.execute(text(
        "UPDATE Steps SET step_image = NULL, step_image_alt_text = NULL WHERE step_id = :step_id "
        "AND step_is_predefined AND generic_task_id_fk IS NULL RETURNING step_id"
    ), {"step_id": step_id}).scalar_one_or_none()
    if row is None:
        db.rollback()
        raise_api_error(ErrorCode.TASK_NOT_FOUND)
    db.commit()
    return {"errorCode": 0, "details": "successful", "step_id": row}


@router.post("/me/{task_id}/predefined-steps/{step_id}", status_code=201)
def add_predefined_step_to_agenda(task_id: Annotated[int, Path(gt=0)], step_id: Annotated[int, Path(gt=0)],
                                  task_date: date, db: Session = Depends(get_db),
                                  user: dict = Depends(get_current_user)) -> dict:
    if user["role"] != "student":
        raise_api_error(ErrorCode.TASK_CREATOR_REQUIRED)
    return _run(catalog_db.add_predefined_step, db, user["username"], task_id, step_id, task_date)
