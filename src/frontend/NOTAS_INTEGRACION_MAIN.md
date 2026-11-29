# Integración de main en iteracion1 · 10/11/2026

Se integró `main` en `iteracion1` mediante un merge tomando como origen
`2ba75b44629bc8ab58327b1bde7c91db9b24328b`. El backend de
`iteracion1` es idéntico al de ese commit: no se han realizado cambios propios
en backend. Las correcciones nuevas están dentro de `src/frontend`.

## Correcciones de frontend

- `GET /users/me` devuelve los campos de la cuenta en la raíz del JSON. El
  cliente ya lee ese formato, conserva el rol y carga los ajustes y permisos
  reales antes de abrir la sesión. También admite el formato anterior con `user`.
- Administración utiliza `POST` y `DELETE
  /classes/{class_name}/students/{student_username}`, igual que el personal.
  Se ha retirado la dependencia de la ruta inexistente `/admin/classes/...`.
- El personal se asigna desde la edición del aula y, ahora también, desde
  «Gestionar asociaciones» en su ficha, seleccionando un aula. Los alumnos
  asociados se vuelven a consultar después de guardar.
- El acceso del alumno es más ancho, con dibujos y casillas mayores, un botón
  de borrado de ancho completo y sin opción de escribir la contraseña.
- «Ajustes» solo aparece al alumno si `stud_access_profile_mod` está activado.
  Su pantalla conserva la accesibilidad y no ofrece cambiar contraseña.
  La edición de foto se incorporó posteriormente como se describe en el README.
  El guardado envía únicamente los ajustes que cambian, sin permisos.
- En administración, las contraseñas nuevas o modificadas de un alumno deben
  contener solo cifras `0–9`, que corresponden a los dibujos del acceso.
  **Las cuentas existentes con contraseña alfanumérica necesitan que
  administración la cambie por una numérica.** No se han alterado credenciales.

## Personal asociado debajo del selector de administración

La API permite asignar y retirar personal con `POST` y `DELETE
/classes/{class_name}/staff/{staff_username}`. Sin embargo, `list_classes` y
`get_class`, en `clases/clases_db.py`, devuelven los alumnos pero no el personal
asignado.

El frontend muestra ahora el personal asociado debajo del selector y permite
retirarlo. Si falta `staff` en la respuesta, administración consulta
`GET /student-links/students/{student_username}` para uno de los alumnos del
aula. Como cada alumno solo puede pertenecer a una clase, sus asociaciones
identifican exactamente el personal de esa clase. Esto permite recuperar las
asignaciones existentes al reabrir aulas con alumnos, sin cambios de backend.

**Límite: aulas vacías.** Ninguna ruta permite recuperar su personal. En ese
caso se muestran las asignaciones confirmadas en la sesión actual, con un aviso
de que el listado puede estar incompleto. No se presenta una lista desconocida
como si fuera un aula sin personal, ni se muestra un contador falso de cero.
Las asignaciones recordadas se descartan al cambiar o cerrar la sesión.

Para eliminar ese límite, backend tendría que devolver `staff` también para
aulas vacías, por ejemplo:

```json
{
  "errorCode": 0,
  "class_name": "Aula 1",
  "students": [],
  "staff": [{"username": "lucia", "full_name": "Lucía Martín"}]
}
```

El frontend utiliza directamente `staff` cuando existe. No se ha modificado
ningún endpoint, tabla ni permiso de backend.

### Comprobación posterior sobre el entorno local

Se ha consultado la base de datos en una transacción de solo lectura: hay
asignaciones guardadas en `class_staff`, incluidas las del aula de prueba.
Invocar `get_class` en esa misma transacción devuelve `class_name` y `students`,
sin `staff`. El problema comprobado es que la consulta omite las asignaciones;
no se ha reproducido un error de escritura ni se han modificado datos para
realizar el diagnóstico.

## Política final: solo administración añade alumnos

La vista del personal dispone de una lista paginada de sus alumnos, con
búsqueda por nombre o usuario, sin distinguir mayúsculas ni tildes. La búsqueda
se aplica a todos los resultados antes de paginar y vuelve a la primera página
cuando cambia.

Por indicación final, la vista de personal solo permite consultar y gestionar
alumnos ya matriculados, incluida su retirada. Se han eliminado el desplegable
de candidatos, la entrada de usuario y todos los botones de alta. El cliente
real y el de demostración rechazan nuevas matrículas de personal antes de enviar
la petición. Administración conserva el alta desde el editor de aulas.

La falta de una consulta de alumnos sin aula para personal ya no bloquea ningún
recorrido solicitado: ese perfil no debe añadir alumnos. No se han cambiado
endpoints ni permisos de backend.

## Totales de alumnos actualizados

Las altas y bajas de matrícula y los cambios de personal invalidan las listas de
aulas abiertas mediante `classroomVersion`. Al regresar a las aulas del personal
también se repite la consulta. Administración recarga sus listas al volver de un
editor incluso si se ha usado «Volver» o «Cancelar», porque las asociaciones
pueden haberse guardado antes de cerrar el formulario.

Los contadores usan `student_count` cuando el servidor lo devuelve y, en el
detalle, el tamaño de la lista de alumnos. Se muestran también los totales dentro
del aula. Las pruebas recorren altas y bajas y comprueban el número al volver.

## Gestión de pasos

Actualización del 28/11/2026, revisada en `iteracion2` contra `cf77190`, la guía de backend y los routers registrados. Solo se modifica frontend.

`TaskStepsScreen` consulta la lista completa `steps` incluida en las agendas del alumno y en la consulta de tareas del aula. Ya no existe una lista parcial por sesión. El detalle del alumno vuelve a consultar al cerrar la pantalla, incluso al usar «Volver»; las tareas de aula obtienen su clase del sobre de respuesta y no requieren un alumno de referencia.

Se integran, tanto para tareas individuales como de clase, `POST .../steps`, `PUT .../steps/{step_id}`, `DELETE .../steps/{step_id}` y `PUT .../steps/order`. La edición envía descripción y/o índice, conserva el identificador y el estado y permite mover pasos a alumnos y tutores autorizados. En tareas de clase, editar o mover requiere también autoría; añadir y eliminar no. El alta envía solo `step_description`; el borrado requiere confirmación y no envía cuerpo; las flechas de orden envían todos los `step_ids` sin repeticiones. Tras cada operación se vuelve a leer el servidor para recoger índices normalizados y cambios concurrentes. Las peticiones de escritura no se encolan ni se reintentan automáticamente. Si falla la recarga después de guardar, el reintento solo ejecuta GET.

Los alumnos necesitan autoría y `stud_access_task_mod`; los tutores, autoría, asociación vigente y horario fuera de 09:00–15:00; el personal, horario escolar y relación con el alumno para tareas individuales propias, o asignación al aula para las de clase. El orden completo (`PUT .../steps/order`) sigue reservado al personal autor; los demás perfiles autorizados mueven un paso mediante su índice. Administración no recibe permisos nuevos. La demostración aplica las mismas reglas.

Pendiente de backend: los routers no exponen cambio de estado de un paso ni finalización de tareas. La edición de descripción e índice ya está disponible e integrada. No se inventan rutas ni se reemplaza la edición por borrar y recrear. El README detalla las rutas y los límites actuales.

## Comprobación

`test/main_contract_test.dart` utiliza respuestas HTTP con el formato de `main`
para verificar la lectura de perfiles, permisos, guardado de accesibilidad y
asignaciones desde administración. Las pruebas de recorrido comprueban también
el acceso visual y el borrado de la contraseña; `sin_scroll_test.dart` verifica
que el acceso ampliado sigue cabiendo en tablet de 1280 × 900.

Estas pruebas no sustituyen una comprobación con la base de datos del centro.

Validación inicial: `flutter analyze` sin incidencias, las 59 pruebas de
`flutter test` superadas y `flutter build web` completado. La comprobación
opcional de WebAssembly avisa de incompatibilidades en la dependencia existente
`flutter_tts`; la compilación web convencional termina correctamente.

Validación anterior: `flutter analyze` sin incidencias y las 66 pruebas superadas.
Se cubren búsqueda y navegación en tablet y móvil, recuperación del personal
desde asociaciones, altas desde administración y totales después de retirar
alumnos. También se comprueba que personal no tiene controles de alta y que el
cliente no envía peticiones de nueva matrícula desde ese perfil.

Validación de pasos (26/11/2026): `flutter analyze` sin incidencias, las 144 pruebas de `flutter test` superadas y `flutter build web --no-wasm-dry-run` completado. `test/task_steps_test.dart` cubre los contratos HTTP de lectura, alta, borrado y orden; permisos por perfil; nombres de aula codificados; persistencia entre sesiones; reindexado; errores y conflictos; pérdida de respuesta sin reintento del POST; y recorridos en móvil con texto ampliado y escritorio. Se corrige también el botón compartido de reintento de carga para evitar devolver un `Future` desde `setState`.

La integración de `iteracion2` conserva la navegación de tareas paso a paso y su selector «Ver los pasos», incorpora la gestión independiente y resuelve los conflictos del detalle, la lista de pasos y la barra común. La edición de tareas está accesible también al personal y al alumno autorizado, usa `task_date` original en la consulta y envía únicamente los campos admitidos por el backend. Las fotos utilizan los endpoints comunes de todos los roles, con `multipart/form-data` y campo `file`; se elimina la condición antigua que omitía fotos de adultos sin `avatar_url` en el modelo local.

Validación final de `iteracion2` (28/11/2026): `flutter analyze` sin incidencias, 211 pruebas superadas y `flutter build web --no-wasm-dry-run` completado. Se verifican edición de descripción e índice, conservación de identificador/estado, errores sin reintentos de escritura, movimiento por índice para alumnos/tutores, edición de tareas con la fecha original, acceso desde agenda por perfil y subidas multipart de fotos de todos los roles. Las pruebas HTTP usan respuestas simuladas del contrato; no se ha ejecutado una validación contra la base de datos real del centro. No quedan archivos en conflicto y todos los cambios pertenecen a `src/frontend`.

Vista de ejecución: una tarea abre directamente el paso 1, incluso si es su único paso. Se muestran el título, la descripción y el contador por separado; «Siguiente paso» y «Paso anterior» sustituyen las flechas laterales para conservar el ancho del contenido en móvil. Cambiar de paso no escribe progreso. El título independiente sigue fuera del contrato del backend: se respeta `step_title` si viene en los datos y se usa «Paso N» en las respuestas actuales.

Validación de la vista secuencial: `flutter analyze` sin incidencias, 215 pruebas superadas y compilación web completada. Se comprueban títulos y descripciones de un paso único y de varios pasos, avance/retroceso, primer y último paso, respuestas sin título independiente y disposición en móvil y tablet con texto ampliado. Solo se modifica frontend.

Integración de `origin/iteracion2` (`96fb3c8`): se conservan la navegación secuencial, el CRUD de pasos y las fotos; la edición de tareas se unifica en `TaskEditorScreen` siguiendo las restricciones nuevas de la rama. Se mantiene la eliminación de `TaskModifyScreen`, se admite editar tareas de aula sin alumno de referencia, se evita repetir envíos y se conserva la edición de instrucciones exclusivamente mediante sus pasos. La copia previa de los cambios locales permanece en el stash «codex: respaldo frontend antes de integrar iteracion2».

Validación de la integración: análisis estático sin incidencias, 215 pruebas de frontend superadas y compilación web completada. No quedan conflictos en el índice ni marcadores en el código; se conserva el backend sin cambios.

Reutilización de interfaz: la selección y gestión de pasos comparten `TaskStepsScreen` y su construcción de lista. La entrada `TaskStepsScreen.select` devuelve el paso elegido; la entrada de gestión conserva la recarga y las operaciones autorizadas. Se elimina la pantalla duplicada `TaskStepPickerScreen`. Crear y editar siguen usando el mismo formulario `_StepEditorScreen`, y `TaskEditorScreen` sigue unificando las tareas para todos los perfiles. Se han comparado diez capturas de móvil y escritorio (detalle, selección, gestión, alta y edición): son idénticas antes y después del cambio.

Validación de la reutilización: diez capturas idénticas, 215 pruebas superadas, análisis estático sin incidencias y compilación web completada. Los cambios se limitan al frontend y no alteran los endpoints ni sus permisos.
