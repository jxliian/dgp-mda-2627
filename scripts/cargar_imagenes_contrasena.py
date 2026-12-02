"""Carga el catálogo inicial de imágenes de contraseña cuando está vacío."""

import os
from pathlib import Path

import psycopg2


ROOT = Path(__file__).resolve().parents[1]
IMAGE_DIRECTORY = ROOT / "scripts" / "assets" / "password_animals"
IMAGES = (
    ("abeja.png", "Pictograma de una abeja"),
    ("caballo.png", "Pictograma de un caballo"),
    ("conejo.png", "Pictograma de un conejo"),
    ("elefante.png", "Pictograma de un elefante"),
    ("gato.png", "Pictograma de un gato"),
    ("leon.png", "Pictograma de un león"),
    ("mariposa.png", "Pictograma de una mariposa"),
    ("pajaro.png", "Pictograma de un pájaro"),
    ("perro.png", "Pictograma de un perro"),
    ("pez.png", "Pictograma de un pez"),
)
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MAX_IMAGE_BYTES = 5 * 1024 * 1024


def read_images() -> list[tuple[bytes, str]]:
    images = []
    for filename, alt_text in IMAGES:
        image = (IMAGE_DIRECTORY / filename).read_bytes()
        if not image.startswith(PNG_SIGNATURE) or len(image) > MAX_IMAGE_BYTES:
            raise ValueError(f"La imagen {filename} no es un PNG válido de hasta 5 MB.")
        images.append((image, alt_text))
    return images


def main() -> None:
    images = read_images()
    connection = psycopg2.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        port=int(os.environ.get("DB_PORT", "5432")),
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        dbname=os.environ["DB_NAME"],
    )
    try:
        with connection:
            with connection.cursor() as cursor:
                cursor.execute("LOCK TABLE passwords IN EXCLUSIVE MODE")
                cursor.execute("SELECT pwd_id FROM passwords ORDER BY pwd_id")
                existing_ids = [row[0] for row in cursor.fetchall()]
                if existing_ids:
                    print(
                        "El catálogo de contraseñas ya contiene imágenes; "
                        "se han conservado sin cambios."
                    )
                    return

                # En un catálogo vacío, reinicia la identidad para que el orden
                # de la lista asigne exactamente los IDs 0–9.
                cursor.execute("TRUNCATE TABLE passwords RESTART IDENTITY")
                for expected_id, (image, alt_text) in enumerate(images):
                    cursor.execute(
                        "INSERT INTO passwords (pwd_bin, alt_text) VALUES (%s, %s) "
                        "RETURNING pwd_id",
                        (psycopg2.Binary(image), alt_text),
                    )
                    actual_id = cursor.fetchone()[0]
                    if actual_id != expected_id:
                        raise RuntimeError(
                            f"Se esperaba el ID {expected_id}, pero se generó {actual_id}."
                        )
        print("Catálogo cargado con 10 imágenes activas (IDs 0–9).")
    finally:
        connection.close()


if __name__ == "__main__":
    main()
