# Pautas de calidad: prioriza accesibilidad, responsive para tablets, evitar scroll y saltos,
# coherencia, reutilización, hardcodeo mínimo, ARASAAC compartido y revisión.
# Preguntar ante ambigüedades; documentar permisos y alcance global con claridad.

# Modelo relacional de cuentas y perfiles

La foto de perfil pertenece a la entidad común `users`. Las especializaciones de rol heredan esa propiedad al referenciar `users.username`. Tanto `Avatar` como `passwords` almacenan un `alt_text` obligatorio y no vacío para cada imagen.

```mermaid
erDiagram
    Avatar ||--o{ users : "foto de perfil"
    users ||--o| Admn : "especialización"
    users ||--o| Staff : "especialización"
    users ||--o| Student : "especialización"
    users ||--o| Parents : "especialización"
    Tasks ||--o{ Steps : "pasos de tarea"
    passwords {
        smallint pwd_id PK
        bytes pwd_bin
        string alt_text
        boolean pwd_active
    }

    Avatar {
        int avatar_id PK
        string alt_text
        bytes avatar_bin
    }
    users {
        string username PK
        string full_name
        string password
        string token
        int avatar_id_fk FK
    }
    Admn {
        string admn_usr PK,FK
    }
    Staff {
        string staff_usr PK,FK
    }
    Student {
        string stud_usr PK,FK
        string stud_access_main_col
        string stud_access_sec_col
        int stud_access_ntasks_visible
        boolean stud_access_pictograms
        boolean stud_access_contrast
        int stud_access_fontsize
        boolean stud_access_filters
        int stud_access_ndays_visible
        boolean stud_access_prof_mod
        boolean stud_access_timebar
        boolean stud_access_talkback
        boolean stud_access_profile_mod
        boolean stud_access_task_mod
        boolean stud_access_predefined_tasks
        boolean stud_access_img_pwd
        boolean stud_access_mainpage_tasks
        smallint stud_access_npwd_imgs_visible
        boolean stud_access_notifications
        smallint stud_access_notice_minutes
        int stud_pwd_len
    }
    Parents {
        string par_usr PK,FK
    }
    Tasks {
        int task_id PK
        string task_title
        int task_pictogram_id "opcional; ID ARASAAC"
        string task_pictogram_alt_text "opcional"
        boolean task_is_predefined
        string task_category "opcional; solo para plantillas"
    }
    Steps {
        int step_id PK
        string step_description
        int step_pictogram_id "opcional; ID ARASAAC"
        string step_pictogram_alt_text "opcional"
        int step_index
        int generic_task_id_fk FK
        boolean step_is_predefined
        string step_category "opcional; solo para plantillas independientes"
    }
```

`users.avatar_id_fk` es obligatorio y referencia `Avatar.avatar_id`. En cada alta se crea una silueta predeterminada. Al cambiar la foto se actualiza la referencia común y se retira la imagen anterior cuando ninguna cuenta la usa. Cada cuenta pertenece a una especialización de rol; solo `Student` añade los campos de accesibilidad.

`Student.stud_access_mainpage_tasks` determina qué vista inicial presenta el frontend tras iniciar sesión: `TRUE` indica la agenda de tareas del día actual; `FALSE`, la selección de día de la semana. En la base de datos no admite `NULL` y usa `TRUE` por defecto. La API también acepta altas de alumnos de clientes anteriores que omitan el campo y guarda `TRUE`, conservando la portada actual. El backend devuelve el campo en la respuesta de login y en el perfil; no selecciona ni sirve páginas.

`Student.stud_access_notifications` activa o desactiva el aviso «tu tarea empieza pronto» (por defecto `TRUE`) y `Student.stud_access_notice_minutes` guarda con cuántos minutos de antelación se muestra (entre 1 y 30; por defecto `5`). Solo los cambia el administrador, mediante la edición de usuario. El aviso no se guarda en la base de datos: la app lo calcula con la hora de inicio de cada tarea de la agenda y estos dos ajustes, que recibe en el perfil del alumno.

`passwords` es un catálogo independiente de imágenes para el inicio gráfico del alumnado; no guarda contraseñas ni una relación por usuario. `pwd_id` es un dígito entre 0 y 9 que identifica la imagen enviada en la secuencia de acceso. El catálogo admite diez imágenes en total y no reutiliza los IDs desactivados. Por eso, una secuencia como los IDs 1, 2, 3 y 4 se representa como `1234`. La secuencia se hashea y se almacena en `users.password`, igual que las credenciales de texto. `Student.stud_access_img_pwd` activa este modo solo para la cuenta del alumno. `Student.stud_access_npwd_imgs_visible` guarda cuántos pictogramas del catálogo se muestran simultáneamente en el teclado gráfico (entero entre 1 y 10; valor por defecto `10`), y se expone tanto en el perfil como en `GET /auth/login-mode` para poder leerlo antes de iniciar sesión. `Student.stud_pwd_len` guarda cuántos símbolos tiene su contraseña, entre 1 y 4, porque el hash no permite saberlo; se actualiza cada vez que cambia la contraseña. `pwd_active` permite retirar una imagen de nuevas selecciones sin eliminar IDs que ya forman parte de contraseñas existentes. El `alt_text` acompaña a cada imagen del catálogo y se devuelve en las respuestas de la API.

## Banco de tareas y pasos predefinidos

`Student.stud_access_predefined_tasks` (por defecto `FALSE`) obliga al alumno a añadir tareas y pasos desde los bancos en lugar de crearlos directamente en su agenda. Cuando está activo, también le permite crear nuevas plantillas globales de tarea y paso; quedan visibles para todos los usuarios autenticados y no se asignan automáticamente a ninguna agenda. Los tutores y el personal siguen siendo los únicos que pueden modificar o borrar plantillas existentes y gestionar sus imágenes. Cualquier usuario autenticado puede consultar los bancos y todos los alumnos pueden añadir sus elementos a su agenda. El alumno, su tutor asociado, el personal que comparte clase con él y el administrador pueden modificar los ajustes de accesibilidad del perfil, respetando los permisos específicos de cada campo.

`Tasks.task_is_predefined` y `Steps.step_is_predefined` identifican las plantillas; ambos campos son opcionales y tienen `FALSE` por defecto. `task_category` y `step_category` son opcionales y solo se aceptan en filas predefinidas. Una tarea predefinida es una fila de `Tasks`/`Generic_Task` sin asignación en `stud_task`. Un paso predefinido es una fila de `Steps` independiente, con `generic_task_id_fk = NULL`; el `CHECK` exige que toda fila de paso sin tarea pertenezca al banco. Al añadir una tarea, el backend copia sus datos a una tarea individual de agenda y copia sus pasos asociados, si los hubiera. Al añadir un paso, copia contenido, pictograma e imagen y le asigna el siguiente índice. La copia no comparte el progreso con el banco ni altera la plantilla.

## Acceso a las fotos

La API devuelve el texto alternativo junto con las respuestas de carga. Al servir la imagen binaria, incluye su `alt_text` en la cabecera `X-Alt-Text` con codificación percent-encoding UTF-8. Si una carga de avatar omite el campo opcional `alt_text`, se genera una descripción basada en el nombre del usuario.

La API autoriza cada consulta con las relaciones existentes, sin añadir tablas. Antes del inicio de sesión, se pueden consultar únicamente fotos del alumnado matriculado para que cada estudiante elija su perfil en el acceso visual:

- Un alumno puede ver a los alumnos de sus clases, a los tutores asociados a su cuenta y al personal asignado a esas clases.
- Un tutor puede ver a sus alumnos asociados y al personal que enseña en alguna clase de esos alumnos.
- Un miembro del personal puede ver a los alumnos de las clases que imparte.
- Un administrador puede ver la foto de cualquier cuenta; cada usuario también puede consultar la propia.

Los tutores pueden ver la foto del profesorado de sus hijos para poder identificarlo. Sin sesión no se pueden consultar fotos de personal, familias o administradores, ni de alumnos no matriculados.

Para una base nueva, la definición vigente está en [CreacionTablas.sqlscript](CreacionTablas.sqlscript). 

## Pictogramas de tareas y pasos

`Tasks.task_pictogram_id` y `Steps.step_pictogram_id` son campos opcionales que guardan el identificador numérico positivo del pictograma seleccionado en ARASAAC. No tienen clave foránea porque el catálogo pertenece al servicio externo. `task_pictogram_alt_text` y `step_pictogram_alt_text` guardan opcionalmente el texto alternativo escogido por el frontend junto al ID correspondiente. El backend no descarga la imagen: el frontend busca pictogramas en `https://api.arasaac.org/v1/pictograms/es/search/{keyword}` y usa el ID para mostrar el recurso. Enviar el ID como `null` quita también su texto alternativo.

El diagrama gráfico [Base Datos MDA-DGP.jpg](Base%20Datos%20MDA-DGP.jpg) incluye ambos atributos en las entidades `Tasks` y `Steps`.
