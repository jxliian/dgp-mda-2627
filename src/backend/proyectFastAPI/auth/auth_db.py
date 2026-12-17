import hashlib
import secrets
import base64

from sqlalchemy import text
from sqlalchemy.orm import Session

from ..errors import ErrorCode, error_response, success_response
from ..gestion_usuarios.users_mng_db import (
    DEFAULT_STUDENT_PASSWORD_LENGTH,
    DEFAULT_STUDENT_PWD_IMGS_VISIBLE,
    ROLE_CONFIG,
    ImagePasswordError,
    canonical_image_password,
    pwd_context,
    valid_student_password,
)


def _config(role: str) -> dict:
    """Obtiene las tablas y columnas de autenticación correspondientes al rol."""
    try:
        return ROLE_CONFIG[role.lower()]
    except (AttributeError, KeyError) as exc:
        raise ValueError(f"Rol no válido: {role!r}") from exc


def _token_hash(token: str) -> str:
    """Calcula el hash SHA-256 usado para almacenar el token de sesión."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


class AuthDB:
    """Almacena una única sesión activa por usuario mediante el hash de su token."""

    def login(self, db: Session, username: str, password: str, role: str) -> dict:
        """Verifica la contraseña y crea una sesión que reemplaza la anterior."""
        try:
            cfg = _config(role)
            image_mode = role.lower() == "student"
            selected_fields = (
                "account.password, profile.stud_access_img_pwd, "
                "profile.stud_access_mainpage_tasks, profile.stud_access_predefined_tasks"
                if image_mode
                else "account.password, FALSE AS stud_access_img_pwd"
            )
            row = db.execute(
                text(
                    f"SELECT {selected_fields} FROM users AS account "
                    f"JOIN {cfg['table']} AS profile "
                    f"ON profile.{cfg['username']} = account.username "
                    "WHERE account.username = :username"
                ),
                {"username": username},
            ).mappings().first()

            if not row:
                return error_response(ErrorCode.INVALID_CREDENTIALS)
            candidate = password
            if image_mode and not valid_student_password(password):
                return error_response(ErrorCode.INVALID_CREDENTIALS)
            if row["stud_access_img_pwd"]:
                try:
                    candidate, _ = canonical_image_password(password)
                except ImagePasswordError:
                    return error_response(ErrorCode.INVALID_CREDENTIALS)
            if not pwd_context.verify(candidate, row["password"]):
                return error_response(ErrorCode.INVALID_CREDENTIALS)

            token = secrets.token_urlsafe(32)
            db.execute(
                text(
                    "UPDATE users SET token = :token WHERE username = :username"
                ),
                {"token": _token_hash(token), "username": username},
            )
            db.commit()

            user = {
                "username": username,
                "role": role.lower(),
            }
            if image_mode:
                user["stud_access_mainpage_tasks"] = bool(
                    row["stud_access_mainpage_tasks"]
                )
                user["stud_access_predefined_tasks"] = bool(
                    row["stud_access_predefined_tasks"]
                )
            return success_response(
                access_token=token,
                token_type="bearer",
                user=user,
            )
        except ValueError:
            db.rollback()
            return error_response(ErrorCode.INVALID_ROLE)
        except Exception:
            db.rollback()
            return error_response(ErrorCode.LOGIN_FAILED)

    def getUserByToken(self, db: Session, token: str) -> dict | None:
        """Busca al usuario cuya sesión activa coincide con el token presentado."""
        token_hash = _token_hash(token)
        for role, cfg in ROLE_CONFIG.items():
            row = db.execute(
                text(
                    "SELECT account.username, account.full_name "
                    f"FROM users AS account JOIN {cfg['table']} AS profile "
                    f"ON profile.{cfg['username']} = account.username "
                    "WHERE account.token = :token"
                ),
                {"token": token_hash},
            ).mappings().first()
            if row:
                return {**dict(row), "role": role}
        return None

    def logout(self, db: Session, token: str) -> bool:
        """Revoca la sesión activa asociada al token y devuelve si encontró una."""
        token_hash = _token_hash(token)
        try:
            result = db.execute(
                text("UPDATE users SET token = NULL WHERE token = :token"),
                {"token": token_hash},
            )
            if result.rowcount:
                db.commit()
                return True
            db.rollback()
            return False
        except Exception:
            db.rollback()
            raise

    def get_password_images(self, db: Session) -> dict:
        """Devuelve el catálogo de imágenes, codificando los binarios en Base64."""
        rows = db.execute(
            text("SELECT pwd_id, pwd_bin, pwd_active, alt_text FROM passwords ORDER BY pwd_id")
        ).mappings().all()
        return success_response(
            images=[
                {
                    "pwd_id": row["pwd_id"],
                    "pwd_bin": base64.b64encode(row["pwd_bin"]).decode("ascii"),
                    "pwd_active": row["pwd_active"],
                    "alt_text": row["alt_text"],
                }
                for row in rows
            ]
        )

    def get_login_mode(self, db: Session, username: str, role: str) -> dict:
        """Devuelve el modo de acceso del alumno, la longitud de su contraseña
        y cuántos pictogramas visibles se muestran a la vez.

        Otros roles y cuentas inexistentes dan los valores por defecto.
        """
        row = None
        if role.lower() == "student":
            row = db.execute(
                text(
                    "SELECT stud_access_img_pwd, stud_pwd_len, stud_access_npwd_imgs_visible "
                    "FROM Student WHERE stud_usr = :username"
                ),
                {"username": username},
            ).mappings().first()
        if row is None:
            return success_response(
                stud_access_img_pwd=False,
                stud_pwd_len=DEFAULT_STUDENT_PASSWORD_LENGTH,
                stud_access_npwd_imgs_visible=DEFAULT_STUDENT_PWD_IMGS_VISIBLE,
            )
        return success_response(
            stud_access_img_pwd=bool(row["stud_access_img_pwd"]),
            stud_pwd_len=row["stud_pwd_len"],
            stud_access_npwd_imgs_visible=row["stud_access_npwd_imgs_visible"],
        )

    def create_password_image(self, db: Session, image: bytes, alt_text: str | None = None) -> dict:
        try:
            db.execute(text("LOCK TABLE passwords IN EXCLUSIVE MODE"))
            image_count = db.execute(text("SELECT COUNT(*) FROM passwords")).scalar_one()
            if image_count >= 10:
                db.rollback()
                return error_response(ErrorCode.PASSWORD_IMAGE_LIMIT)
            row = db.execute(
                text("INSERT INTO passwords (pwd_bin, alt_text) VALUES (:image, :alt_text) RETURNING pwd_id, alt_text"),
                {"image": image, "alt_text": alt_text or "Imagen de contraseña"},
            ).mappings().one()
            db.commit()
            return success_response(pwd_id=row["pwd_id"], alt_text=row["alt_text"])
        except Exception:
            db.rollback()
            return error_response(ErrorCode.INTERNAL_ERROR)

    def update_password_image(self, db: Session, pwd_id: int, image: bytes, alt_text: str | None = None) -> dict:
        try:
            result = db.execute(
                text("UPDATE passwords SET pwd_bin = :image, alt_text = COALESCE(:alt_text, alt_text) "
                     "WHERE pwd_id = :pwd_id AND pwd_active = TRUE RETURNING alt_text"),
                {"image": image, "pwd_id": pwd_id, "alt_text": alt_text},
            ).mappings().first()
            if not result:
                db.rollback()
                return error_response(ErrorCode.USER_NOT_FOUND)
            db.commit()
            return success_response(pwd_id=pwd_id, alt_text=result["alt_text"])
        except Exception:
            db.rollback()
            return error_response(ErrorCode.INTERNAL_ERROR)

    def deactivate_password_image(self, db: Session, pwd_id: int) -> dict:
        try:
            result = db.execute(
                text("UPDATE passwords SET pwd_active = FALSE WHERE pwd_id = :pwd_id AND pwd_active = TRUE RETURNING alt_text"),
                {"pwd_id": pwd_id},
            ).mappings().first()
            if not result:
                db.rollback()
                return error_response(ErrorCode.USER_NOT_FOUND)
            db.commit()
            return success_response(pwd_id=pwd_id, alt_text=result["alt_text"])
        except Exception:
            db.rollback()
            return error_response(ErrorCode.INTERNAL_ERROR)


auth_db = AuthDB()
