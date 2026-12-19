"""Crea el esquema y unas cuentas de prueba en la base de datos local.

Vive fuera de `src/backend` a propósito: el backend es el de la rama `main` y
no se toca. Este script solo usa sus funciones públicas, igual que haría
cualquier cliente.

    python scripts/datos_de_prueba.py        # crea lo que falte
    python scripts/datos_de_prueba.py --borrar   # vacía y vuelve a crear

La contraseña de todas las cuentas de prueba es 1234.
"""
import sys
from datetime import date, time
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
BACKEND = RAIZ / 'src' / 'backend'
ESQUEMA = RAIZ / 'docs/diseno_arquitectura/modelado_datos/CreacionTablas.sqlscript'
ELIMINACION = RAIZ / 'docs/diseno_arquitectura/modelado_datos/EliminacionTablas.sqlscript'
sys.path.insert(0, str(BACKEND))

from dotenv import load_dotenv  # noqa: E402

load_dotenv(BACKEND / 'proyectFastAPI' / '.env')

from sqlalchemy import inspect, text  # noqa: E402

from proyectFastAPI.DB.database import SessionLocal, engine  # noqa: E402
from proyectFastAPI.clases import clases_db  # noqa: E402
from proyectFastAPI.gestion_usuarios.users_mng_db import users_mng_db  # noqa: E402

# El backend exige que un alumno traiga todos sus ajustes de accesibilidad.
# Los apoyos nacen apagados; se encienden uno a uno según cada alumno.
AJUSTES_DE_ALUMNO = {
    'stud_access_main_col': '#fbf9f5',
    'stud_access_sec_col': '#1b4332',
    'stud_access_ntasks_visible': 2,
    # Los apoyos visuales entran puestos en los datos de prueba: sin ellos los
    # pictogramas de ARASAAC no se ven y la demostración parece rota.
    'stud_access_pictograms': True,
    'stud_access_contrast': False,
    'stud_access_fontsize': 20,
    'stud_access_filters': False,
    'stud_access_ndays_visible': 7,
    'stud_access_prof_mod': False,
    # El servidor crea a cada alumno con el temporizador puesto: los datos de
    # prueba decían lo contrario y dejaban la tarea sin reloj.
    'stud_access_timebar': True,
    'stud_access_talkback': False,
    'stud_access_profile_mod': True,
    'stud_access_task_mod': True,
    'stud_access_img_pwd': False,
    # Pablo y Ana entran directos a sus tareas de hoy. Poniéndolo en False,
    # su pantalla principal pasa a ser el selector de día de la semana.
    'stud_access_mainpage_tasks': True,
}

CUENTAS = [
    ('admin', 'admin', 'Administración de prueba'),
    ('lucia', 'staff', 'Lucía Martín'),
    ('familia', 'parent', 'Elena García'),
    ('pablo', 'student', 'Pablo García'),
    ('ana', 'student', 'Ana García'),
]

AULAS = ['Aula de la autonomía', 'Taller de reprografía']
PERSONAL_POR_AULA = [('Aula de la autonomía', 'lucia'), ('Taller de reprografía', 'lucia')]
ALUMNOS_POR_AULA = [('Aula de la autonomía', 'pablo'), ('Aula de la autonomía', 'ana')]
FAMILIAS = [('familia', 'pablo'), ('familia', 'ana')]

# El último número es el pictograma de ARASAAC de la tarea, para que la
# demostración enseñe los apoyos visuales desde el primer momento.
TAREAS_DE_AULA = [
    ('Aula de la autonomía', 'Preparar la mochila', time(9, 0), 15, 2475),
    ('Aula de la autonomía', 'Regar las plantas', time(10, 30), 20, 2816),
]


def crear_esquema_si_falta() -> None:
    if inspect(engine).has_table('users'):
        return
    print('Creando el esquema a partir de CreacionTablas.sqlscript')
    with engine.begin() as conexion:
        conexion.exec_driver_sql(ESQUEMA.read_text(encoding='utf-8').replace('COMMIT;', ''))


def recrear_esquema() -> None:
    print('Eliminando y recreando el esquema')
    with engine.begin() as conexion:
        conexion.exec_driver_sql(ELIMINACION.read_text(encoding='utf-8'))
        esquema = ESQUEMA.read_text(encoding='utf-8').replace('COMMIT;', '')
        conexion.exec_driver_sql(esquema)


def crear_cuentas(db) -> None:
    for username, rol, nombre in CUENTAS:
        resultado = users_mng_db.createUser(
            db, username, '1234', rol, nombre,
            access_settings=AJUSTES_DE_ALUMNO if rol == 'student' else None,
        )
        if resultado['errorCode']:
            raise SystemExit(f'No se pudo crear «{username}»: {resultado}')
        print(f'  cuenta {username} ({rol})')


def crear_aulas(db) -> None:
    for aula in AULAS:
        db.execute(
            text(
                "INSERT INTO Class (class_name, class_break_time) "
                "VALUES (:nombre, TIME '11:00')"
            ),
            {'nombre': aula},
        )
    for aula, usuario in PERSONAL_POR_AULA:
        db.execute(text('INSERT INTO class_staff VALUES (:aula,:usuario)'),
                   {'aula': aula, 'usuario': usuario})
    for aula, usuario in ALUMNOS_POR_AULA:
        db.execute(text('INSERT INTO class_stud VALUES (:aula,:usuario)'),
                   {'aula': aula, 'usuario': usuario})
    for tutor, alumno in FAMILIAS:
        db.execute(text('INSERT INTO par_stud VALUES (:tutor,:alumno)'),
                   {'tutor': tutor, 'alumno': alumno})
    db.commit()
    print(f'  {len(AULAS)} aulas con su personal, alumnos y familias')


def crear_tareas(db) -> None:
    for aula, titulo, hora, duracion, pictograma in TAREAS_DE_AULA:
        clases_db.assign_task(
            db, aula, 'lucia', titulo, date.today(), hora, duracion, None, pictograma
        )
        print(f'  tarea de aula «{titulo}»')


def main() -> None:
    if '--borrar' in sys.argv:
        recrear_esquema()
    else:
        crear_esquema_si_falta()
    with SessionLocal() as db:
        if db.execute(text('SELECT COUNT(*) FROM users')).scalar_one():
            print('La base ya tiene cuentas; no se ha cambiado nada.')
            return
        print('Creando datos de prueba')
        crear_cuentas(db)
        crear_aulas(db)
        crear_tareas(db)
    print('Listo. Cuentas: admin, lucia, familia, pablo, ana. Contraseña: 1234.')


if __name__ == '__main__':
    main()
