# AUTOVIDA · Flutter / Dart

La [guía técnica del frontend](../../docs/explicacion%20frontend/GUIA_FRONTEND.md) describe la jerarquía Flutter, su arquitectura, el código principal, el flujo entre pantallas, los endpoints consumidos y las pruebas. La preparación del entorno, el uso del lanzador y la resolución de errores están en la [guía de ejecución](../../docs/ejecucion/GUIA_EJECUCION.md).

Frontend basado en `docs/Pantallas/flujo-pantallas.png`, los bocetos de Figma y los bocetos a mano. La documentación original se conserva sin cambios.

Estado de la integración con `main`, correcciones de acceso y permisos y
carencias pendientes del backend: [notas de integración](NOTAS_INTEGRACION_MAIN.md).

## Ejecutar

Con Flutter estable instalado y disponible en el PATH:

```powershell
cd src/frontend
flutter pub get
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

La dirección también puede cambiarse en **Conexión al servidor**, antes de iniciar sesión. La API debe estar arrancada y la base de datos debe tener aplicada la migración de esta implementación.

Para revisar todas las pantallas sin servidor, pulsa **Explorar demostración** o ejecuta:

```powershell
flutter run -d chrome --web-port=5173 --dart-define=DEMO=true
```

La demostración está separada de los datos reales, muestra un aviso permanente y nunca se activa como respuesta a un fallo de red. Sus cambios se reinician al abandonar ese modo o recargar la aplicación.

| Perfil | Usuario de demostración | Contraseña |
| --- | --- | --- |
| Administrador | `admin` | `1234` |
| Personal | `lucia` | `1234` |
| Tutor familiar | `familia` | `1234` |
| Alumnado en modo numérico | `pablo`, `mateo`, `leo`, `ines`, `samuel`, `noa` | `1234` |
| Alumnado en modo imágenes | `ana`, `valeria` | Caballo → conejo → elefante → gato (IDs `1-2-3-4`, equivalente a `1234`) |

## Backend y migración

Las ampliaciones del backend fueron autorizadas para completar el flujo. Se mantienen FastAPI, PostgreSQL, los endpoints existentes y sus permisos. En el archivo no versionado `src/backend/proyectFastAPI/.env`, configura `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT` y `DB_NAME`, como en la guía original.

Desde `src/backend`, con el esquema base ya creado:

```powershell
uv run --project proyectFastAPI python -m proyectFastAPI.migrate
uv run --project proyectFastAPI python -m uvicorn proyectFastAPI.main:app --host 0.0.0.0 --port 8000
```

La migración `proyectFastAPI/migrations/001_frontend.sql` se aplica en una transacción y registra su versión. No se ejecuta al importar la API ni modifica archivos de `docs`. Añade contenido de tareas y pasos y progreso independiente por alumno, tarea y fecha. Al retirar una asignación se limpia su progreso; completar una actividad grupal no completa la de otro alumno.

Variables adicionales:

```dotenv
CORS_ORIGINS=http://localhost:5173,http://127.0.0.1:5173
ENABLE_STUDENT_DIRECTORY=true
```

Sin sesión, la aplicación abre primero el selector de aulas. El logo AUTOVIDA lleva a la portada con las opciones «Alumno» y «Personal o Familia»; desde las cabeceras de aulas y login hay accesos directos entre ambas rutas. El directorio muestra aulas, nombres de pila, identificadores de acceso y fotos de alumnos matriculados. No expone tareas, preferencias ni contraseñas. Puede desactivarse con `ENABLE_STUDENT_DIRECTORY=false`; si el directorio no está disponible, se muestra un error accesible y se puede volver a la portada. El login por usuario se reserva a personal, familias y administración.

Para crear una **base separada de datos ficticios**, configura `DB_NAME=autovida_demo` y ejecuta desde `src/backend`:

```powershell
uv run --project proyectFastAPI python -m proyectFastAPI.seed_demo
```

El script crea la base si no existe, lee el esquema original, aplica la migración y carga las cuentas anteriores y una tarea con pasos. Solo admite nombres de base terminados en `_demo`; si ya contienen cuentas no las modifica. El usuario PostgreSQL necesita permiso para crear esa base. No altera la base de desarrollo ni carga datos reales.

## Pantallas del flujo

Se conservan tarjetas grandes, paginación con flechas, fotografía del alumno, controles inferiores y separación por perfiles. La portada utiliza V2; en móvil se apila como V1.

| Boceto | Implementación |
| --- | --- |
| Portadas V1 / V2 | `WelcomeScreen` |
| Elección de aulas del alumno | `StudentClassesScreen` |
| Buscarse por foto | `StudentSelectionScreen` |
| Login del alumno | `LoginScreen`, teclado numérico o conjunto fijo del backend; 1–4 selecciones según la longitud recibida, con repetición y envío automático al completar |
| Selección de días | `DaysScreen` |
| Pantalla inicial del alumno | `AgendaScreen`, fecha, filtros y paginación |
| Vista de tarea | `TaskDetailScreen` |
| Pantalla de paso | `TaskRunScreen`, temporizador, pausa y confirmación |
| Login personal / tutor / administración | `LoginScreen`, un único campo de usuario y contraseña; el frontend identifica el rol probando los permitidos por esa ruta |
| Aulas del personal | `StaffClassesScreen` |
| Alumnos del aula | `ClassStudentsScreen` |
| Alumnos del tutor | `FamilyStudentsScreen` |
| Tareas del alumno para personal / tutor | `AgendaScreen` con gestión autorizada |
| Crear / modificar tarea | `TaskEditorScreen` |
| Crear / modificar paso | `TaskStepsScreen` |
| Gestión de usuarios | `AdminScreen` |
| Crear / modificar usuario | `UserEditorScreen` |
| Crear / modificar aula | `ClassEditorScreen` |
| Asociaciones | `AssociationsScreen` |
| Ajustes propios | `SettingsScreen`, con acceso a foto y al menú de accesibilidad |
| Ajustes de accesibilidad | `AccessibilitySettingsMenuScreen` compartida entre alumno y administración; categorías editadas con `AccessSettingsScreen` y `AccessEditor` |
| Cambiar modo de contraseña del alumno | `StudentPasswordChangeScreen`, solo para administración; pide introducir y confirmar la nueva clave |
| Elegir foto propia | `StudentPhotoPickerScreen`; carga de foto activa y 24 avatares de demostración aún no seleccionables |

La contraseña visual utiliza imágenes e identificadores del catálogo propio del backend. Ese catálogo no es ARASAAC. La API de ARASAAC todavía no está integrada; los iconos de portada, aulas y opciones de accesibilidad tienen puntos de sustitución documentados en el código. Las fotos y los avatares pertenecen a un contrato de identidad separado.

El acceso por imágenes ajusta las filas, columnas y el tamaño de los pictogramas
al ancho y al alto que quedan tras la cabecera y las zonas seguras del dispositivo.
Las casillas configuradas (de una a cuatro), el catálogo y **Borrar** se
mantienen visibles sin scroll en el espacio objetivo de tabletas. El acceso se
envía al completar la longitud indicada por el backend, sin botón de envío
separado. Girar el dispositivo o redimensionar la ventana conserva la selección.
Las pruebas cubren móvil, tableta y escritorio, las dos orientaciones y texto
ampliado al 200 %.

El teclado visual representa los dígitos `0–9` mediante símbolos estables; envía la contraseña numérica habitual, compatible con bcrypt. Administración debe configurar una contraseña numérica para el alumnado. Las cuentas de personal, familia y administración mantienen el teclado convencional.

Personal: tareas dentro de **09:00–15:00**. Familias y alumnado: fuera de ese intervalo o sin hora fija. Se valida la duración completa también en el servidor y se conserva la regla original de horario escolar en fines de semana.

La selección de varios días crea una tarea independiente por fecha de la semana. Si una petición falla, se indican los días ya guardados y el reintento omite esas fechas. La edición de los datos básicos conserva los pasos. Las escrituras de pasos se realizan por sus propias rutas y se confirman de forma independiente.

En el frontend, solo administración añade alumnos a un aula. El personal consulta y gestiona los ya matriculados, incluida su retirada del aula. Se mantienen las rutas `/classes/{class_name}/students/{student_username}` y el backend sin cambios. Solo administración concede permisos de modificar perfiles o crear tareas.

## API ampliada

| Función | Ruta |
| --- | --- |
| Perfil propio | `GET /users/me` |
| Directorio visual | `GET /classes` y `GET /classes/{class_name}` |
| Foto del directorio | `GET /users/student/{username}/avatar-image` |
| Agenda propia | `GET /student-tasks/me?task_date=AAAA-MM-DD` |
| Agenda de alumno asociado | `GET /student-tasks/students/{student_username}?task_date=AAAA-MM-DD` |
| Editar tarea propia | `PUT /student-tasks/me/{task_id}?task_date=FECHA_ORIGINAL` |
| Editar tarea individual asociada | `PUT /student-tasks/students/{student_username}/{task_id}?task_date=FECHA_ORIGINAL` |
| Progreso propio (contrato opcional, ausente en esta rama) | `PATCH /student-tasks/me/{task_id}/progress?task_date=AAAA-MM-DD` |
| Retirar personal | `DELETE /classes/{class_name}/staff/{staff_username}` |
| Matrículas de administración y personal | `POST` / `DELETE /classes/{class_name}/students/{student_username}` |

El contrato actual de creación de tareas acepta título, fecha, duración, hora opcional para alumno/tutor y alternativa opcional; el personal debe indicar hora escolar. No acepta `steps` ni `task_image`. La edición de tareas individuales usa `PUT /student-tasks/me/{task_id}` para el alumno y `PUT /student-tasks/students/{student_username}/{task_id}` para tutores y personal, con la fecha original en `task_date`. La agenda muestra los controles de edición según autoría, perfil y horario: los alumnos necesitan `stud_access_task_mod`, los tutores no editan tareas del personal ni de aula y el personal puede gestionar sus tareas individuales y las de sus aulas. El servidor confirma las relaciones y los permisos. Todos los perfiles utilizan `TaskEditorScreen`; las instrucciones se editan mediante el CRUD de pasos. Las de aula usan su ruta de edición existente. La gestión de pasos se realiza por las rutas independientes descritas más abajo.

El cliente reconoce las ampliaciones mediante OpenAPI y avisa al conectarse a un servidor anterior. El token Bearer permanece en memoria y se elimina al salir o caducar. Cambiar usuario o contraseña revoca la sesión. Se corrigieron además la validación de PNG y la referencia incorrecta a los campos de accesibilidad en creación/edición de usuarios.

## Sin conexión

Durante una sesión de alumno se pueden consultar agendas ya cargadas. La cola de confirmación de pasos y tareas solo se habilita si el servidor anuncia el contrato opcional de progreso; esta rama no lo expone. La caché y la cola se guardan localmente, separadas por servidor y usuario. El aviso de sincronización identifica los cambios pendientes. Se reintenta cada 15 segundos, al consultar la agenda y al pulsar **Sincronizar**. Las confirmaciones son idempotentes.

La planificación nueva requiere conexión. Los errores de permisos no se sustituyen por caché. Si una instrucción cambia mientras hay confirmaciones pendientes, se conserva la cola y se muestra el error para revisión; no se descarta progreso automáticamente. No se cierra voluntariamente la sesión con cambios pendientes de enviar.

La autenticación requiere conexión y el token no se persiste. Después de reiniciar hay que autenticarse otra vez para recuperar la cola del mismo usuario. La caché se elimina al cerrar sesión correctamente; permite recuperar confirmaciones tras un cierre inesperado una vez autenticado de nuevo.

## Reglas de interfaz

Estos criterios se aplican de forma compartida en el tema, `PageShell`, los
controles reutilizables y los comentarios de las pantallas para que las nuevas
vistas mantengan la misma accesibilidad y comportamiento responsive.

### 1. Una sola barra, siempre arriba

`PageShell` dibuja la cabecera compartida: volver a la izquierda, título
centrado cuando corresponde y acciones de pantalla/sesión a la derecha. Los
botones de cabecera reutilizan `BarAction` y adaptan su presentación al ancho
disponible, manteniendo una etiqueta accesible.

`PageShell` no añade un pie global. Las acciones propias del contenido se
organizan con `ScreenActions` o `FormActions` cuando corresponde.

### 2. Dónde van las acciones del contenido

Lo decide `ScreenActions`, y `FormActions` es su caso para formularios:

| Acción | Dónde |
|---|---|
| Principal (guardar, terminar, crear) | abajo del todo, a la derecha, rellena |
| Secundarias (cancelar, ver, alternativa) | a su izquierda, con contorno |
| Destructiva (eliminar, retirar) | fila propia debajo, a la izquierda y separada |
| Navegación (abrir otra pantalla) | arriba, junto al contenido con el que tiene que ver |

Nada va después de la acción principal. La destructiva nunca comparte fila con
ella: son dos decisiones distintas y una no se puede deshacer.

### 3. Puntos de corte

Los define `Pantalla` en `lib/ui/theme.dart` y se miden sobre el ancho
disponible para el contenido, no sobre el de la pantalla:

| Nombre | Ancho | Qué cambia |
|---|---|---|
| `compacta` | 600 | por debajo, una sola columna y controles compactos |
| `media` | 760 | barra fija con texto, flechas a los lados, dos campos por fila |
| `amplia` | 1024 | dos columnas de contenido enteras |

El dispositivo objetivo es la tablet de 10 pulgadas del centro: **1280×800
apaisada y 800×1280 vertical**. `Pantalla.altoHolgado` (860) distingue las
pantallas bajas, donde el teclado de dibujos y la rejilla de fotos se aprietan
para no obligar a desplazar. `test/sin_scroll_test.dart` comprueba las dos
orientaciones.

### 4. El contenido crece; lo que lo rodea, menos

Los perfiles pueden ampliar el texto hasta «Enorme», el doble del tamaño base.
El diseño intenta evitar el desplazamiento en los flujos objetivo de tabletas,
pero conserva el scroll cuando el tamaño de pantalla o el zoom del sistema no
permiten mostrar todo sin recortar contenido.

Para que quepa, lo que crece al doble es **lo que hay que leer** —el nombre de
la tarea, su explicación, los nombres de los días— y no lo que lo rodea:

`EscalaTextoPerfil` aplica el tamaño de letra elegido en AUTOVIDA al contenido;
los controles compartidos limitan su propio crecimiento para que botones,
columnas y cabeceras no cambien bruscamente. El zoom del sistema operativo se
respeta y, junto al espacio disponible, decide cuándo pasar a una distribución
compacta. Se prioriza evitar el scroll en tablets, pero se mantiene cuando es
necesario para no recortar contenido.

## Accesibilidad y límites

Interfaz en español, controles amplios, etiquetas de acciones, teclado, texto escalable, estados con texto e iconos, colores configurables, contraste alto y lectura en voz cuando esté habilitada. El alumno dispone de ajustes de accesibilidad y foto cuando tiene permiso para modificar su perfil.

### Símbolos disponibles en la contraseña (integrado con backend)

La cantidad **de 1 a 10** define todo el conjunto de símbolos del acceso,
**sin páginas ni flechas**. Con cantidad **3** se muestran los pictogramas de
los IDs **0, 1 y 2**, o los números **0, 1 y 2** si el acceso es numérico. La
contraseña solo puede usar esos símbolos, en cualquier orden y con repeticiones.
La cantidad disponible es independiente de la longitud de la secuencia, que
puede tener **de 1 a 4 selecciones**, según el contrato del backend.

Administración configura el acceso en **Permisos y accesibilidad → Acciones**
al activar/desactivar imágenes, o desde **Apoyos → Actualizar contraseña**:
primero se introduce la cantidad; después se crea la secuencia con el teclado
restringido y se repite para confirmarla. Cambiar la cantidad descarta la
secuencia anterior del borrador. Cancelar o volver no escribe en el servidor.
En el alta o edición de una cuenta numérica se pide también la cantidad antes
de los campos de contraseña; se comprueba que ambas contraseñas coincidan y
que todos los dígitos pertenezcan al conjunto. La edición de una contraseña
gráfica reutiliza el asistente de selección y confirmación de imágenes.

La cantidad (`stud_access_npwd_imgs_visible`) y la nueva contraseña se envían
**juntas en una sola petición** de alta o edición del alumno. No se permite
cambiar el conjunto de una cuenta existente sin una nueva contraseña compatible.
Los demás ajustes de accesibilidad continúan guardándose de forma independiente.
El alumno consulta su cantidad en **Mis ajustes → Accesibilidad → Apoyos** y
puede editar los apoyos autorizados; los cambios de símbolos requieren ayuda de
administración porque el backend reserva a ese perfil los cambios de contraseña.

El login obtiene modo, cantidad y longitud (`stud_pwd_len`) en una sola llamada
pública a `GET /auth/login-mode`. Muestra el mismo conjunto fijo en cualquier
dispositivo y tantas casillas como símbolos tenga la contraseña. Al completarla
se inicia sesión automáticamente; el asistente de cambio conserva la confirmación
explícita. Si el servidor omite la longitud, se usan cuatro casillas. Las antiguas
preferencias de `SharedPreferences` no se usan. Si falta un ID de imagen del
conjunto, se informa del problema; no se sustituye por un animal de otro ID.
La demostración mantiene estos datos en memoria y los reinicia al abandonarla.
Los errores del servidor conservan el borrador para reintentar el guardado.

**Cuentas anteriores:** si una contraseña creada con el teclado paginado usaba
símbolos fuera de su cantidad configurada, administración debe reconfigurarla
con este asistente. El frontend no puede recuperar ni transformar el hash de
una contraseña existente. El conjunto usa IDs fijos porque el contrato actual
solo guarda una cantidad, no una lista de animales elegidos individualmente.

**Alcance de frontend:** no se han cambiado backend, BD ni migraciones. El
backend existente acepta la cantidad y la contraseña en la misma operación y
valida su formato, pero no relaciona sus símbolos con la cantidad. Esa regla
se aplica en los formularios y repositorios del frontend; exigirla también a
otros clientes requeriría ampliar la validación del servidor.

Para guardar la preferencia se requiere el backend actualizado y la
[migración ya aportada por backend](../../docs/diseno_arquitectura/modelado_datos/MigracionPictogramasVisiblesContrasena.sqlscript).
El cliente no ejecuta SQL; los datos iniciales del centro pueden configurar
cantidades diferentes por alumno.

### Perfiles y fotografías

El alta y la edición de los cuatro roles usan `POST /users` y `PUT /users/{role}/{username}` sin email, de acuerdo con la [guía del backend](../../docs/diseno_arquitectura/arquitectura/GuiaBackend.md). Administración puede adjuntar una foto al crear o editar cualquier cuenta; cada persona puede cambiar la propia desde **Ajustes**. Para alumnos se respeta `stud_access_profile_mod`.

Las fotos reales se guardan en el servidor mediante multipart `file`:

| Acción | Endpoint |
| --- | --- |
| Administración cambia cualquier foto | `PUT /users/{role}/{username}/avatar` |
| Cambiar mi foto | `PUT /users/me/avatar` |
| Consultar mi foto | `GET /users/me/avatar` |
| Consultar otra foto autorizada | `GET /users/{role}/{username}/avatar-image` |

Se admiten PNG, JPEG y WebP de hasta 5 MB. El frontend comprueba el contenido y prepara una copia PNG de hasta 512 píxeles en su lado mayor. La selección se previsualiza antes de **Guardar usuario**; si falla solo la subida, reintentar no vuelve a crear la cuenta. El cambio de foto propia desde ajustes se guarda directamente. Las fotos reales ya no se guardan en el navegador; las antiguas copias locales no sustituyen las del servidor. En demostración las imágenes permanecen en memoria durante ese modo.

### Filtros de tareas de alumnos (SCRUM-692)

Personal y familiares consultan la misma ruta `GET /student-tasks/students/{student_username}`, con la fecha `task_date` y los parámetros opcionales combinables `class_name`, `finished` y `creator_role`. La interfaz permite elegir todas las tareas o las de la única clase del alumno, pendientes o completadas y creadas por personal, familia o el propio alumno. Elegir una clase excluye las tareas individuales; no cambia el alumno consultado.

Sin filtros adicionales se envía únicamente la fecha. Una respuesta vacía muestra «No hay tareas con estos filtros» cuando hay filtros activos. Los errores HTTP, incluido 422, se muestran con opción de reintentar y no se sustituyen por resultados sin filtrar. `creator_role` se conserva al leer, guardar en caché o actualizar el progreso y se muestra en las tarjetas de personal y familia.

La agenda propia del alumno sigue usando `GET /student-tasks/me?task_date=...`: su filtro de estado es local, ya que esa ruta no admite los filtros de la consulta de acompañantes. La demostración aplica los mismos filtros a sus datos ficticios.

### Temporizador visual y pausa (solo frontend)

En **Accesibilidad → Apoyos → Temporizador** se activa o desactiva el reloj
de cada alumno. Se guarda mediante el campo existente `stud_access_timebar`,
con los mismos permisos que el resto de ajustes de accesibilidad. Desactivado,
se ocultan el círculo y sus controles y se puede recorrer la tarea normalmente.

El detalle del alumno incluye un círculo que se vacía según el tiempo restante,
con el contador `MM:SS` en su interior. **Empezar tarea**, **Pausar tarea** y
**Reanudar tarea** controlan únicamente ese temporizador. Durante la pausa se
conservan el tiempo y el paso abierto. Al volver a la tarea se recuperan en este
dispositivo, separados por servidor, alumno, fecha y tarea. El estado local
**En curso** o **Pausada** también se muestra en la agenda del alumno.

El reloj funciona en el frontend y guarda su estado en el dispositivo; en la
demostración se conserva en memoria. No llama a los endpoints de pausa o
reanudación, porque la reanudación actual del servidor también reprograma
horarios. No se aplazan tareas ni se abre una pantalla de conflicto o se salta
a otra tarea al usar el reloj. La sincronización del temporizador y del paso
entre dispositivos queda pendiente de un contrato específico de backend.

### Pasos de tareas: consulta, alta, edición, borrado y orden

Al entrar en una tarea se muestra directamente el primer paso, con su título, descripción y el contador «Paso 1 de N». El botón **Siguiente paso** avanza de uno en uno y **Paso anterior** permite volver. La lista completa solo se abre con **Ver los pasos**; no aparece al entrar. Selección y gestión reutilizan `TaskStepsScreen`, conservando los controles y el aspecto de cada recorrido. Una tarea con un único paso también muestra su título y descripción. Al llegar al último paso se ofrece completar la tarea únicamente cuando el servidor permite guardar progreso; en caso contrario se permite volver a las tareas sin cambiar su estado.

El contrato actual de pasos almacena `step_description` y no acepta un título independiente. Si los datos traen `step_title` se muestra; en las respuestas actuales se presenta el título automático «Paso N». No se envían campos extra ni se guardan títulos solo en el navegador.

La creación usa dos etapas dentro de `TaskEditorScreen`: primero los datos de la tarea y después sus pasos opcionales mediante **Siguiente: pasos**. En la segunda etapa se edita un paso cada vez; las flechas permiten recorrerlos, **Añadir paso** prepara otro y **Quitar este paso** lo retira del borrador. Así la pantalla no crece al añadir pasos y ambas etapas caben sin desplazamiento en las dos orientaciones de la tablet. **Volver a los datos** y el botón de volver de la cabecera conservan el borrador completo. También se puede elegir **Crear sin pasos** desde los datos o dejar vacío el único paso de la segunda etapa. Avanzar, retroceder y cancelar no envía escrituras al servidor.

**Guardar tarea** crea la tarea y después envía las descripciones en orden mediante las rutas de pasos individuales o de aula, sin incluir `steps` en el POST de la tarea. Está disponible para alumnos autorizados, tutores y personal, según los endpoints anunciados por el servidor. Si falla un paso, el formulario conserva lo escrito y permite continuar: primero consulta los pasos existentes y después guarda solo los pendientes. La tarea no se vuelve a crear. Si no se puede confirmar la respuesta de creación de la tarea, se pide revisar la agenda antes de volver a crearla.

Para gestionar una tarea existente, abre **Pasos de la tarea** desde el detalle o desde la lista de tareas del aula. **Añadir paso** guarda una descripción; **Editar paso** permite cambiar la descripción y la posición (desde 1 en la interfaz, desde 0 en la API); **Eliminar paso** pide confirmación; las flechas **Subir/Bajar** actualizan el orden cuando el perfil tiene permiso. Al volver al detalle se recargan las instrucciones.

La lista completa procede de `steps` en las consultas existentes: `GET /student-tasks/me?task_date=...` para alumnos, `GET /student-tasks/students/{student_username}?task_date=...` para acompañantes y `GET /classes/{class_name}/tasks` desde el aula. Las tareas de clase también se leen desde la agenda cuando la consulta un alumno o tutor. Se conserva el orden recibido y se muestra el estado `step_finished`. `steps: []` significa que todavía no hay pasos; la ausencia de `steps` en un servidor antiguo se informa como consulta no disponible.

| Operación | Individual | Aula |
| --- | --- | --- |
| Añadir | `POST /student-tasks/{task_id}/steps` | `POST /classes/{class_name}/tasks/{task_id}/steps` |
| Editar descripción/índice | `PUT /student-tasks/{task_id}/steps/{step_id}` | `PUT /classes/{class_name}/tasks/{task_id}/steps/{step_id}` |
| Eliminar | `DELETE /student-tasks/{task_id}/steps/{step_id}` | `DELETE /classes/{class_name}/tasks/{task_id}/steps/{step_id}` |
| Reordenar | `PUT /student-tasks/{task_id}/steps/order` | `PUT /classes/{class_name}/tasks/{task_id}/steps/order` |

La edición envía solo los campos cambiados (`step_description` y/o `step_index`), sin `step_finished` ni campos extra. Conserva el identificador y el estado; el servidor desplaza los pasos intermedios y acota la posición al final de la lista cuando sea necesario. No se sustituye un paso por una nueva alta.

El alta envía únicamente `{"step_description":"Descripción"}`, recortada y no vacía. El borrado no lleva cuerpo ni parámetros. La reordenación envía `{"step_ids":[9,7,8]}` con todos los identificadores una sola vez. Se validan las respuestas y se vuelve a consultar el servidor después de cada operación para recoger el orden y los índices normalizados. El nombre del aula se obtiene del sobre de la consulta de tareas y se codifica al construir las rutas; no necesita un alumno de referencia.

| Perfil | Añadir/eliminar | Editar/mover |
| --- | --- | --- |
| Alumno | Tarea individual propia, con `stud_access_task_mod = true` | Sí, en su tarea propia, mediante `PUT .../steps/{step_id}` |
| Tutor familiar | Tarea individual propia, alumno asociado y horario completamente fuera de 09:00–15:00 (o sin hora) | Sí, con los mismos requisitos, mediante `PUT .../steps/{step_id}` |
| Personal del centro | Tarea individual propia con relación vigente con un alumno asignado, o tarea de su aula aunque sea de otro docente; horario completamente dentro de 09:00–15:00 | Solo si también creó la tarea |
| Administrador | No | No |

El servidor valida las asociaciones y el tipo `Generic_Task`. Los errores se muestran sin simular éxito y los conflictos provocan una nueva lectura. Las escrituras se habilitan según OpenAPI. Una carga fallida oculta los controles de escritura y permite reintentar solo la consulta. La demostración reproduce altas, edición de descripción/índice, borrados, orden, permisos y reindexado en memoria. La navegación «Ver los pasos» del alumno sigue mostrando una lista para seleccionar el paso sin cambiar su contenido; la gestión está en «Pasos de la tarea». El detalle recarga al cerrar la gestión y ajusta el paso actual si se han eliminado o reordenado pasos.

El formulario conserva el texto tras un error y bloquea envíos dobles y la salida mientras guarda. No hay reintentos automáticos ni cola offline para las escrituras de pasos. Si se pierde la respuesta de un alta, se advierte de la posible duplicación y se consulta de nuevo al cerrar el formulario. La caché de pasos se invalida antes de una escritura para no conservar una lista antigua como completa.

**Pendiente de contrato:** los routers actuales no exponen cambio de `step_finished` ni el endpoint de finalización de tareas; esas acciones no se simulan en modo real. La descripción y el índice sí tienen endpoints y están integrados. Imágenes, audio y vídeo de los pasos tampoco tienen contrato de edición.

Los apoyos predeterminados son iconos Material y fotos subidas, no pictogramas ARASAAC. La edición de imágenes, audio o vídeo de los pasos queda pendiente del contrato de backend. La voz depende de las voces españolas del dispositivo; no sustituye una grabación familiar. Queda pendiente la validación con TalkBack, ayudas motrices y alumnado real.

Comedor, menús, visitas, rutinas, notificaciones y chat corresponden a funcionalidades futuras y no tienen pantallas en este flujo. No se han añadido a esta entrega.

## Android y comprobaciones

```powershell
flutter run -d <dispositivo> --dart-define=API_BASE_URL=http://10.0.2.2:8000
flutter build web
flutter build apk --dart-define=API_BASE_URL=https://api.del-centro.example
flutter analyze
flutter test
```

En un emulador Android, `10.0.2.2` apunta al anfitrión; en una tablet física usa la dirección del servidor en su red. HTTP se permite en debug/profile; release requiere HTTPS. El proyecto Android está preparado, pero en este entorno se ha validado Flutter web y no se ha compilado un APK.

Desde `src/backend/proyectFastAPI`, ejecutar las pruebas de integración:

```powershell
uv run --with pytest python -m pytest ../../../tests/integration -q
```

Estas pruebas crean exclusivamente `autovida_test` con el esquema y la migración. Comprueban permisos, horarios, transacciones, imágenes, perfiles, matrículas y progreso por alumno y fecha. Las pruebas Flutter cubren contratos HTTP, sesiones, temporizador, cola sin conexión y recorridos en tablet y móvil con texto ampliado.

## Estructura

`lib/models`: datos, validación y temporizador. `lib/services`: HTTP, repositorio real y demostración aislada. `lib/state`: sesión y sincronización. `lib/screens`: pantallas por flujo. `lib/ui`: tema, controles y navegación. `test`: pruebas. `web` y `android`: plataformas.

## Evidencias de revisión

Capturas de Chrome con datos ficticios: [portada](previews/portada.png), [administración](previews/administracion.png), [editor de tareas](previews/crear_tarea.png) y [ejecución de un paso](previews/paso.png).

Evidencia histórica: la revisión anterior registró análisis, pruebas Flutter/backend y recorridos en Chrome. Para resultados vigentes, consultar la sección «Evidencias de revisión» de la [guía técnica](../../docs/explicacion%20frontend/GUIA_FRONTEND.md), que separa expresamente esa evidencia histórica de las comprobaciones del árbol actual. No se ha validado el uso con alumnado real ni con tecnologías de apoyo en tabletas físicas.

### Presentación de los avisos de tareas

Los avisos conservan su cálculo, antelación, activación y deduplicación existentes en `AppState`. La presentación se gestiona en `TaskReminderHost`: usa notificaciones del sistema en web cuando el navegador concede permiso y acepta la entrega; en los demás casos muestra un diálogo con la tarea, la hora y «Entendido». El popup solo ofrece «Entendido». Si el navegador ya tiene permiso se usa la notificación de sistema; si no, se conserva el popup sin solicitar permisos.

La integración web requiere HTTPS o localhost y las API Notifications y Service Worker del navegador. El worker de avisos usa un ámbito separado para conservar el worker de Flutter. No hay suscripciones push ni cambios de API o BD: sigue siendo necesario que la aplicación esté ejecutándose para detectar las tareas. En las aplicaciones nativas se utiliza el popup. El aspecto y la visibilidad de las notificaciones del sistema dependen del navegador y los ajustes del dispositivo.

Pruebas de presentación e integración web:

```bash
flutter test --no-pub test/task_notification_presentation_test.dart test/student_notices_test.dart test/associated_access_settings_test.dart
node --test test/task_notifications_browser_test.cjs
```
