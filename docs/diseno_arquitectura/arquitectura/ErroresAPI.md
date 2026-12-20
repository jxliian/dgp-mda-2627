**Catálogo de errores de la API**  
La API centraliza los códigos y mensajes públicos en `src/backend/proyectFastAPI/errors.py`.  
   
 El frontend debe basar su lógica en `errorCode`; `details` es un texto legible para mostrar  
   
 al usuario o registrar. Las respuestas de error tienen esta forma:  
```  
{  
   "errorCode": 1001,  
   "details": "Usuario o contraseña incorrectos"  
 }  
   
```  
Las respuestas correctas usan `errorCode: 0` y `details: "successful"`. Los códigos de  
   
 error son propios de la API y no equivalen al estado HTTP; el estado HTTP se indica aparte  
   
 en la respuesta. Por ejemplo, `errorCode: 1002` se devuelve con HTTP 401.  
**Errores funcionales**  
  
|  |  |  |  |  
| - | - | - | - |  
| **errorCode** |  **details** |  **HTTP** |  **Significado y uso** |  
| 1001 |  Usuario o contraseña incorrectos |  401 |  El nombre de usuario, la contraseña o el rol no identifican una cuenta válida durante el inicio de sesión. |  
| 1002 |  Token ausente o inválido |  401 |  Falta el token Bearer o no coincide con una sesión activa. |  
| 1003 |  Se requiere una sesión de administrador |  403 |  La operación requiere permisos de administrador. |  
| 1004 |  No tienes permiso para consultar este recurso |  403 |  El rol o las relaciones de la cuenta no autorizan la consulta solicitada. |  
| 1005 |  La solicitud contiene datos inválidos |  422 |  El cuerpo, los parámetros o la ruta no cumplen la validación del endpoint. El detalle no incluye los valores enviados. |  
| 1006 |  Usuario no encontrado |  404 |  No existe la cuenta solicitada por nombre de usuario, o la cuenta que se iba a editar o eliminar. |  
| 1009 |  Rol no válido |  400 |  El rol no es uno de `admin`, `staff`, `student` o `parent`. |  
| 1011 |  No se puede eliminar el último administrador |  400 |  La operación dejaría el sistema sin administradores. |  
| 1012 |  Debe indicarse al menos un campo para editar |  400 |  La petición de edición no contiene ningún campo modificable. |  
| 1013 |  No se encontró el usuario o la asociación |  404 |  No se encontró el alumno, tutor o miembro del staff necesario para gestionar la asociación. |  
| 1014 |  La asociación no existe |  404 |  Se intentó desenlazar una asociación que no está registrada. |  
| 1015 |  Tipo de asociación directa no válido; solo se pueden asociar tutores (parent) |  400 |  Las relaciones con tutores se gestionan directamente; las relaciones con staff se derivan de las clases. |  
| 1016 |  Ruta no encontrada |  404 |  La URL no corresponde a ningún endpoint disponible. |  
| 1017 |  Se requiere una sesión autorizada de personal, tutor o alumno |  403 |  La ruta no admite el rol autenticado; los alumnos solo tienen acceso a las rutas para sus propias tareas. |  
| 1018 |  Alumno no encontrado |  404 |  No existe el alumno indicado en la operación de tareas. |  
| 1019 |  El alumno no está asociado a tu cuenta o a una de tus clases |  403 |  El tutor no está vinculado directamente al alumno o el miembro del staff no comparte una clase con él. |  
| 1020 |  La tarea alternativa no existe |  404 |  No se encontró la tarea alternativa solicitada. |  
| 1021 |  Tarea no encontrada |  404 |  No se encontró la tarea solicitada. |  
| 1022 |  La tarea alternativa ya está asociada a otra tarea |  409 |  La tarea alternativa ya tiene una asociación incompatible. |  
| 1023 |  Las tareas del personal requieren hora de inicio y deben quedar entre las 09:00 y las 15:00 |  400 |  Una tarea de staff no incluye hora de inicio, empieza antes de las 09:00 o termina después de las 15:00. |  
| 1024 |  La tarea completa del tutor no puede coincidir con el horario escolar |  400 |  El intervalo de la tarea del tutor se solapa con el horario escolar. |  
| 1025 |  Los tutores no pueden eliminar tareas programadas durante el horario escolar |  400 |  Un tutor intentó eliminar una tarea dentro del horario escolar. |  
| 1026 |  El personal no puede eliminar tareas programadas fuera del horario escolar |  400 |  Un miembro del staff intentó eliminar una tarea fuera del horario permitido. |  
| 1027 |  Ya existe un usuario con ese nombre de usuario |  409 |  El nombre de usuario ya está ocupado en `users`, por lo que no puede repetirse en ninguna especialización de rol. |  
| 1029 |  No tienes permiso para modificar este perfil |  403 |  La cuenta intentó editar un perfil ajeno o un estudiante cuyo `stud_access_profile_mod` está desactivado intentó modificar sus datos. |  
| 1030 |  Clase no encontrada |  404 |  No existe la clase solicitada. |  
| 1031 |  Ya existe una clase con ese nombre |  409 |  Se intentó crear o renombrar una clase con un nombre ya registrado. |  
| 1032 |  No tienes permiso para gestionar esta clase |  403 |  La cuenta no es personal asignado a la clase, o el rol no está autorizado para la operación. |  
| 1033 |  El alumno ya pertenece a otra clase |  409 |  Se intentó inscribir a un alumno que ya está inscrito en otra clase. |  
| 1034 |  No se encontró el miembro del personal |  404 |  El usuario indicado no tiene perfil de personal. |  
| 1035 |  No se pueden asignar tareas a una clase sin alumnos |  400 |  Se intentó asignar una tarea grupal sin alumnos inscritos. |  
| 1036 |  El archivo debe ser una imagen PNG, JPEG o WebP válida |  422 |  La foto se intentó actualizar con un archivo que no se reconoce como imagen compatible. |  
| 1037 |  La imagen no puede superar los 5 MB |  413 |  El archivo de foto supera el tamaño máximo permitido. |  
| 1038 |  No se permite cambiar el rol de un usuario |  403 |  Un administrador intentó cambiar el rol de una cuenta. Los usuarios no administradores reciben `PROFILE_UPDATE_DENIED` si intentan enviar un rol. |  
| 1039 |  El alumno no tiene permiso para modificar sus tareas |  403 |  `stud_access_task_mod` está desactivado para el alumno que intenta crear o eliminar una tarea propia. |  
| 1040 |  La tarea del alumno no puede solaparse con el horario escolar |  400 |  El intervalo de una tarea de estudiante se solapa con el horario `[09:00, 15:00)`. |  
| 1041 |  Un tutor no puede modificar una tarea creada por el personal del centro |  403 |  El tutor intenta editar una tarea individual cuyo autor es personal del centro. |
| 1042 |  El catálogo ya contiene el máximo de 10 imágenes de contraseña |  409 |  Se intentó crear una imagen adicional cuando el catálogo ya alcanzó su límite. |
| 1043 |  El personal solo puede modificar las tareas que él mismo ha asignado |  403 |  El miembro del personal intenta modificar una tarea individual creada por otra cuenta, incluida una tarea de clase mediante la ruta de edición individual. |
| 1044 |  El alumno solo puede modificar las tareas creadas por él |  403 |  El alumno intenta modificar una tarea de su agenda que fue creada por otra cuenta. |
| 1045 |  No se puede completar la tarea hasta haber completado todos sus pasos |  400 |  El alumno intentó marcar como completada una tarea que todavía tiene algún paso pendiente. |
| 1046 |  El alumno solo puede añadir tareas y pasos desde los bancos predefinidos |  403 |  El ajuste `stud_access_predefined_tasks` está activo y se intentó crear una tarea o paso directamente, fuera del banco. |
| 1047 |  No se puede iniciar la tarea antes de su fecha u hora de inicio sin haber completado la tarea anterior |  400 |  El alumno intentó iniciar una tarea antes de su fecha u hora de inicio programada cuando la tarea inmediatamente anterior visible aún no está completada. |
| 1048 |  La tarea se solapa con otra tarea ya programada en ese horario |  409 |  Al modificar una tarea individual o de clase, el nuevo intervalo `[task_start_hour, task_start_hour + task_duration)` se solapa con otra tarea visible en la misma fecha. |
  
   
**Errores internos**  
Estos códigos indican un fallo del servidor. El frontend puede mostrar un mensaje genérico y  
   
 permitir reintentar; no debe esperar detalles de SQL ni de la excepción original.  
  
|  |  |  |  |  
| - | - | - | - |  
| **errorCode** |  **details** |  **HTTP** |  **Significado** |  
| 1500 |  Error interno del servidor |  500 |  Fallo inesperado no clasificado. |  
| 1501 |  No se pudo consultar el usuario |  500 |  Falló una consulta de usuario por nombre de usuario. |  
| 1502 |  No se pudo consultar la lista de usuarios |  500 |  Falló la consulta que lista cuentas. |  
| 1503 |  No se pudo actualizar la contraseña |  500 |  Falló la actualización de contraseña. |  
| 1504 |  No se pudo crear el usuario |  500 |  Falló la creación de la cuenta. |  
| 1505 |  No se pudo eliminar el usuario |  500 |  Falló la eliminación de la cuenta. |  
| 1506 |  No se pudo editar el usuario |  500 |  Falló la edición de la cuenta. |  
| 1507 |  No se pudo actualizar el avatar |  500 |  Falló la actualización del avatar. |  
| 1508 |  No se pudo iniciar sesión |  500 |  Falló el proceso de autenticación por un problema interno. |  
  
   
**Comportamiento para el frontend**  
- Comprueba `errorCode === 0` para reconocer una respuesta correcta.  
- Para un error conocido, usa `errorCode` para decidir el flujo y `details` como texto  
   
 visible si resulta apropiado.  
- Trata los códigos 15xx como fallos internos; `details` no revela el error de la base de  
   
 datos.  
- Los IDs de pictogramas de tareas y pasos se validan mediante `INVALID_REQUEST` (1005, HTTP 422) si no son enteros positivos. No tienen códigos de error exclusivos.
- Puede haber errores HTTP producidos antes de entrar a un endpoint. También se devuelven  
   
 con el mismo formato JSON `errorCode` y `details`.  
