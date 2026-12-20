// Pautas de calidad: prioriza accesibilidad, responsive para tablets, evitar scroll y saltos,
// coherencia, reutilización, hardcodeo mínimo, ARASAAC compartido y revisión.
// Preguntar ante ambigüedades; no modificar backend sin petición expresa.
import 'dart:typed_data';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/domain.dart';
import '../models/student_login_settings.dart';
import '../models/validation.dart';
import 'api_client.dart';
import 'content_images.dart';

abstract class AutovidaRepository {
  bool get isDemo;

  // Lo que sabe hacer el servidor con el que se ha iniciado sesión. La
  // interfaz las consulta para ofrecer solo lo que de verdad funciona, en
  // lugar de enseñar un botón que acaba en error.
  /// Guarda la descripción de una tarea.
  bool get supportsTaskContent;

  /// Devuelve el perfil completo de la sesión.
  bool get supportsProfileRead;

  /// Lista las tareas de la agenda de un alumno.
  bool get canReadAgenda;

  /// Disponibilidad de los catálogos y de las operaciones del alumno.
  bool get canReadPredefinedTasks;
  bool get canAddPredefinedTasks;
  bool get canReadPredefinedSteps;
  bool get canAddPredefinedSteps;

  /// Registra que el alumno ha terminado una tarea.
  bool get canTrackProgress;

  /// Inicia y pausa tareas en el servidor, con su temporizador.
  bool get canTimeTasks;

  /// Alta disponible para la ruta y los permisos del tipo de tarea.
  bool canCreateTaskSteps(AgendaTask task);

  bool canEditTaskSteps(AgendaTask task);
  bool canModifyTask(AgendaTask task);
  bool canDeleteTaskSteps(AgendaTask task);
  bool canReorderTaskSteps(AgendaTask task);

  /// Las consultas de agenda y aula incluyen la lista completa de pasos.
  bool get hasCompleteTaskSteps;

  /// Ofrece el directorio de aulas y fotos para que el alumno se busque.
  ///
  /// No se puede deducir del catálogo de rutas, porque depende de que
  /// `/classes` acepte peticiones sin sesión. Se comprueba al pedirlo.
  bool get canBrowseDirectory;

  /// Permite a la sesión actual matricular o retirar alumnos de un aula.
  bool get canEnrollStudents;

  /// Permite retirar a un miembro del personal de un aula.
  bool get canRemoveStaff;

  /// Permite a administración cambiar la foto de otra persona (SCRUM-329).
  bool get canSetAvatarOf;

  /// Permite que cada quien cambie su propia foto.
  bool get canSetOwnAvatar;

  bool get offline;
  int get pendingChanges;

  /// Comprueba la disponibilidad pública de la API y su conexión con la BD.
  Future<void> checkConnection();
  Future<void> synchronize();
  AppUser? get currentUser;
  Future<StudentLoginSettings> studentLoginSettings(String studentUsername);
  Future<List<PasswordLoginImage>> passwordImages();
  Future<AppUser> login(String username, String password, UserRole role);
  Future<void> logout();
  Future<List<Classroom>> directory();
  Future<AppUser> profile();
  Future<List<AppUser>> users();
  Future<List<AppUser>> unassignedStudents();
  Future<void> saveUser(Json payload, {AppUser? previous});
  Future<void> deleteUser(AppUser user);
  Future<List<Classroom>> classes();
  Future<Classroom> classDetail(String name);
  Future<void> saveClass(String name, {String? previous});
  Future<void> deleteClass(String name);
  Future<void> addStaff(String classroom, String username);
  Future<void> removeStaff(String classroom, String username);
  Future<void> enroll(String classroom, String username, {bool remove = false});

  /// El listado normal devuelve identidad. La edición solicita también los
  /// valores actuales, protegidos por la asociación de la cuenta autenticada.
  Future<List<AppUser>> linkedStudents(
    AppUser user, {
    bool includeAccessibility = false,
  });
  Future<List<AppUser>> parents(String student);
  Future<void> linkParent(String student, String parent, {bool remove = false});
  Future<List<AgendaTask>> agenda(
    String student,
    DateTime date, {
    AgendaFilters filters = const AgendaFilters(),
  });
  Future<AgendaDay> agendaDay(
    String student,
    DateTime date, {
    AgendaFilters filters = const AgendaFilters(),
  });
  Future<List<AgendaTask>> classTasks(String name);
  Future<List<PredefinedTaskTemplate>> predefinedTasks();
  bool get canCreatePredefinedTasks;
  bool get canManagePredefinedTasks;
  Future<int> createPredefinedTask({
    required String title,
    required int duration,
    required String startHour,
    String? category,
    int? pictogramId,
    Uint8List? image,
    String? imageAltText,
  });
  Future<void> updatePredefinedTask({
    required PredefinedTaskTemplate previous,
    required String title,
    required int duration,
    String? startHour,
    String? category,
    int? pictogramId,
    required bool useImage,
    Uint8List? image,
    String? imageAltText,
    String? imageFilename,
  });
  Future<void> deletePredefinedTask(PredefinedTaskTemplate template);
  Future<AgendaTask> addPredefinedTask(
    String student,
    PredefinedTaskTemplate template,
    DateTime date, {
    required String startHour,
  });
  Future<List<PredefinedStepTemplate>> predefinedSteps();
  bool get canCreatePredefinedSteps;
  bool get canManagePredefinedSteps;
  Future<int> createPredefinedStep({
    required String description,
    String? category,
    int? pictogramId,
    Uint8List? image,
    String? imageAltText,
  });
  Future<void> updatePredefinedStep({
    required PredefinedStepTemplate previous,
    required String description,
    String? category,
    int? pictogramId,
    required bool useImage,
    Uint8List? image,
    String? imageAltText,
    String? imageFilename,
  });
  Future<void> deletePredefinedStep(PredefinedStepTemplate template);
  Future<AgendaTask> addPredefinedStep(
    String student,
    AgendaTask task,
    PredefinedStepTemplate step,
  );
  Future<AgendaTask> saveTask(
    String student,
    TaskDraft draft, {
    AgendaTask? previous,
    String? classroom,
  });
  Future<void> deleteTask(String student, AgendaTask task, {String? classroom});
  Future<AgendaTask> taskWithSteps(AgendaTask task, {String? student});
  Future<List<TaskStep>> taskSteps(AgendaTask task, {String? student});
  Future<TaskStep> updateTaskStep(
    AgendaTask task,
    int stepId, {
    String? description,
    int? index,
    int? pictogramId,
    bool clearPictogram = false,
  });
  Future<void> deleteTaskStep(AgendaTask task, int stepId);
  Future<List<TaskStep>> reorderTaskSteps(AgendaTask task, List<int> stepIds);
  Future<TaskStep> createTaskStep(
    AgendaTask task,
    String description, {
    int? pictogramId,
  });
  Future<void> setAlternative(int taskId, int? alternativeId);
  Future<AgendaTask> progress(
    String student,
    AgendaTask task, {
    int? stepId,
    bool? finished,
    bool complete = false,
  });

  /// Pone en marcha la tarea: arranca su temporizador y devuelve el paso por
  /// el que empezar.
  Future<TaskRun> resumeTask(String student, AgendaTask task);

  /// Detiene el temporizador guardando el tiempo que quedaba.
  Future<AgendaTask> pauseTask(String student, AgendaTask task);

  /// Trae los bytes de una imagen de apoyo visual por la dirección que el
  /// servidor ha dado en `image_url`. Devuelve `null` si ya no está.
  Future<Uint8List?> contentImage(String url);

  /// Pone o reemplaza la imagen de apoyo visual de una tarea y devuelve el
  /// texto alternativo con el que ha quedado guardada: si no se manda
  /// ninguno, el servidor genera uno a partir del título.
  Future<String> setTaskImage(
    AgendaTask task,
    Uint8List image,
    String filename, {
    String? altText,
  });

  /// Retira la imagen de la tarea sin tocar nada más de ella.
  Future<void> removeTaskImage(AgendaTask task);

  /// Lo mismo para un paso, que devuelve el paso entero porque el servidor
  /// sí lo manda completo: así se comprueba que conserva su posición.
  Future<TaskStep> setTaskStepImage(
    AgendaTask task,
    int stepId,
    Uint8List image,
    String filename, {
    String? altText,
  });

  /// Retira la imagen del paso conservando el paso y su posición.
  Future<TaskStep> removeTaskStepImage(AgendaTask task, int stepId);

  Future<Uint8List?> avatar(AppUser user);

  /// Sube la foto de la propia sesión.
  Future<void> uploadAvatar(Uint8List image, String filename);

  /// Sube la foto de otra persona, desde administración.
  Future<void> uploadAvatarOf(AppUser user, Uint8List image, String filename);
  void close();
}

/// Lo que contesta el servidor al poner una tarea en marcha.
class TaskRun {
  const TaskRun({required this.task, this.skipped = false, this.currentStepId});

  final AgendaTask task;

  /// El servidor no la ha arrancado porque su tiempo se solapaba con la tarea
  /// siguiente: sigue pendiente y al alumno le toca la otra.
  final bool skipped;

  /// Paso por el que continuar: el primero que el alumno no ha cumplido.
  final int? currentStepId;
}

extension AutovidaRepositoryActions on AutovidaRepository {
  /// Permisos de estructura y horario; las asociaciones las valida el servidor.
  /// Quién puede poner o quitar la imagen de apoyo visual de una tarea o de
  /// uno de sus pasos. Es la misma regla que para los pasos, y la decide
  /// igualmente el servidor: esto solo evita ofrecer un botón que iba a
  /// terminar en un 403.
  bool mayChangeContentImage(AgendaTask task) => mayAddTaskStep(task);

  bool mayAddTaskStep(AgendaTask task) {
    final user = currentUser;
    if (user == null) return false;
    if (task.className != null) {
      return user.role == UserRole.staff &&
          scheduleError(user.role, task.startHour, task.duration) == null;
    }
    if (user.username != task.creator) return false;
    return switch (user.role) {
      UserRole.student => user.access.flag('task_mod'),
      UserRole.parent || UserRole.staff =>
        scheduleError(user.role, task.startHour, task.duration) == null,
      _ => false,
    };
  }

  bool mayReorderTaskSteps(AgendaTask task) =>
      currentUser?.role == UserRole.staff &&
      currentUser?.username == task.creator &&
      mayAddTaskStep(task);

  bool mayEditTaskStep(AgendaTask task) =>
      task.className == null ? mayAddTaskStep(task) : mayReorderTaskSteps(task);

  /// Las relaciones vigentes y la autoría histórica las confirma el servidor.
  bool mayModifyTask(AgendaTask task) {
    final user = currentUser;
    if (user == null ||
        scheduleError(user.role, task.startHour, task.duration) != null) {
      return false;
    }
    return switch (user.role) {
      UserRole.student =>
        task.className == null &&
            task.creator == user.username &&
            user.access.flag('task_mod'),
      UserRole.staff => task.creator == user.username,
      UserRole.parent =>
        task.className == null &&
            (task.creator == user.username ||
                task.creatorRole == UserRole.student),
      _ => false,
    };
  }

  /// Aula a la que pertenece un alumno, o `null` si no consta ninguna.
  ///
  /// Se obtiene del directorio del centro, que es la única vista de aulas
  /// disponible para una sesión de alumno.
  Future<String?> classOf(String student) async {
    try {
      final aulas = await directory();
      for (final aula in aulas) {
        if (aula.students.any((alumno) => alumno.username == student)) {
          return aula.name;
        }
      }
    } on Object {
      // El directorio es opcional: sin él, simplemente no se muestra el aula.
    }
    return null;
  }

  /// Da una tarea por terminada.
  ///
  /// No se confirma ningún paso por el alumno: el servidor solo acepta
  /// completar cuando ya están todos cumplidos (`TASK_STEPS_INCOMPLETE`), y es
  /// el alumno quien va diciendo que ha hecho cada uno.
  Future<AgendaTask> completeTask(String student, AgendaTask task) =>
      progress(student, task, complete: true);

  /// Marca la tarea como no completada: el servidor la traslada al día
  /// siguiente en la agenda del alumno.
  Future<AgendaTask> markTaskNotCompleted(String student, AgendaTask task) =>
      progress(student, task, complete: false);

  /// Guarda que el alumno ha hecho (o deshecho) un paso de su tarea.
  Future<AgendaTask> markStep(
    String student,
    AgendaTask task,
    int stepId, {
    bool done = true,
  }) => progress(student, task, stepId: stepId, finished: done);
}

/// Only currently implemented routes are enabled by default. Optional extensions
/// must be advertised by OpenAPI before the client can call them.
class LiveRepository implements AutovidaRepository {
  LiveRepository(this.api);
  final ApiClient api;
  AppUser? _user;
  Json _paths = {};
  Json _esquemas = {};
  final Map<String, AppUser> _knownUsers = {};
  final Map<String, Map<String, AppUser>> _knownClassStaff = {};
  final Map<String, List<AgendaTask>> _agendaCache = {};
  final Map<String, AgendaDay> _agendaDayCache = {};
  final List<Json> _pending = [];
  SharedPreferences? _storage;
  String? _storageKey;
  bool _offline = false;
  Future<void>? _syncing;
  @override
  bool get offline => _offline;
  @override
  int get pendingChanges => _pending.length;
  @override
  bool get isDemo => false;
  bool supports(String method, String path) =>
      (_paths[path] as Map?)?.containsKey(method.toLowerCase()) == true;
  @override
  bool get supportsTaskContent =>
      camposDelCuerpo('post', '/student-tasks/me').contains('steps');
  @override
  bool get supportsProfileRead => supports('get', '/users/me');
  @override
  bool get canReadAgenda => _user?.role == UserRole.student
      ? supports('get', '/student-tasks/me')
      : supports('get', '/student-tasks/students/{student_username}');
  @override
  bool get canReadPredefinedTasks =>
      supports('get', '/student-tasks/predefined-tasks');
  @override
  bool get canCreatePredefinedTasks => switch (_user?.role) {
    UserRole.parent ||
    UserRole.staff => supports('post', '/student-tasks/predefined-tasks'),
    _ => false,
  };
  @override
  bool get canManagePredefinedTasks =>
      (_user?.role == UserRole.parent || _user?.role == UserRole.staff) &&
      supports('put', '/student-tasks/predefined-tasks/{task_id}') &&
      supports('delete', '/student-tasks/predefined-tasks/{task_id}');
  @override
  bool get canAddPredefinedTasks => switch (_user?.role) {
    UserRole.student =>
      (_user!.access.flag('task_mod') ||
              !_user!.access.flag('predefined_tasks')) &&
          supports('post', '/student-tasks/me/predefined-tasks/{template_id}'),
    UserRole.parent => supports(
      'post',
      '/student-tasks/students/{student_username}/predefined-tasks/{template_id}',
    ),
    UserRole.staff => supports(
      'post',
      '/student-tasks/students/{student_username}/predefined-tasks/{template_id}',
    ),
    _ => false,
  };
  @override
  bool get canReadPredefinedSteps =>
      supports('get', '/student-tasks/predefined-steps');
  @override
  bool get canAddPredefinedSteps =>
      _user?.role == UserRole.student &&
      (_user!.access.flag('task_mod') ||
          !_user!.access.flag('predefined_tasks')) &&
      supports(
        'post',
        '/student-tasks/me/{task_id}/predefined-steps/{step_id}',
      );
  @override
  bool get canTrackProgress =>
      supports('patch', '/student-tasks/me/{task_id}/progress');
  @override
  bool get canTimeTasks =>
      supports('post', '/student-tasks/me/{task_id}/resume') &&
      supports('post', '/student-tasks/me/{task_id}/pause');
  @override
  bool get hasCompleteTaskSteps => true;
  @override
  bool canCreateTaskSteps(AgendaTask task) =>
      mayAddTaskStep(task) &&
      supports(
        'post',
        task.className == null
            ? '/student-tasks/{task_id}/steps'
            : '/classes/{class_name}/tasks/{task_id}/steps',
      );
  @override
  bool canEditTaskSteps(AgendaTask task) =>
      mayEditTaskStep(task) &&
      supports(
        'put',
        task.className == null
            ? '/student-tasks/{task_id}/steps/{step_id}'
            : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}',
      );
  @override
  bool canModifyTask(AgendaTask task) =>
      mayModifyTask(task) &&
      supports(
        'put',
        task.className != null
            ? '/classes/{class_name}/tasks/{task_id}'
            : _user?.role == UserRole.student
            ? '/student-tasks/me/{task_id}'
            : '/student-tasks/students/{student_username}/{task_id}',
      );
  @override
  bool canDeleteTaskSteps(AgendaTask task) =>
      mayAddTaskStep(task) &&
      supports(
        'delete',
        task.className == null
            ? '/student-tasks/{task_id}/steps/{step_id}'
            : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}',
      );
  @override
  bool canReorderTaskSteps(AgendaTask task) =>
      mayReorderTaskSteps(task) &&
      supports(
        'put',
        task.className == null
            ? '/student-tasks/{task_id}/steps/order'
            : '/classes/{class_name}/tasks/{task_id}/steps/order',
      );

  @override
  bool get canBrowseDirectory => supports('get', '/classes');
  @override
  bool get canEnrollStudents =>
      supports('post', _rutaDeMatricula) &&
      (_user?.role == UserRole.staff || _user?.role == UserRole.admin);
  @override
  bool get canRemoveStaff =>
      supports('delete', '/classes/{class_name}/staff/{staff_username}');
  @override
  bool get canSetAvatarOf => supports('put', '/users/{role}/{username}/avatar');
  @override
  bool get canSetOwnAvatar => supports('put', '/users/me/avatar');

  /// Administración y personal utilizan la misma ruta; el servidor comprueba
  /// que el personal esté asignado al aula.
  String get _rutaDeMatricula =>
      '/classes/{class_name}/students/{student_username}';
  @override
  AppUser? get currentUser => _user;

  @override
  Future<StudentLoginSettings> studentLoginSettings(
    String studentUsername,
  ) async {
    final response = await api.request(
      'GET',
      '/auth/login-mode',
      query: {'username': studentUsername, 'role': 'student'},
      protected: false,
    );
    return StudentLoginSettings.fromJson(response);
  }

  @override
  Future<List<PasswordLoginImage>> passwordImages() async {
    final response = await api.request(
      'GET',
      '/auth/password-images',
      protected: false,
    );
    final rows = response['images'] as List? ?? const [];
    final images = <PasswordLoginImage>[];
    for (final row in rows) {
      final image = Map<String, dynamic>.from(row as Map);
      if (image['pwd_active'] == true) {
        images.add(PasswordLoginImage.fromJson(image));
      }
    }
    images.sort((a, b) => a.id.compareTo(b.id));
    return images;
  }

  Future<void> discover() async {
    final schema = await api.request('GET', '/openapi.json', protected: false);
    _paths = Map<String, dynamic>.from(schema['paths'] as Map? ?? {});
    final componentes = schema['components'] as Map?;
    _esquemas = Map<String, dynamic>.from(
      componentes?['schemas'] as Map? ?? {},
    );
  }

  /// Campos que admite el cuerpo de una operación, resolviendo la referencia
  /// al esquema que declara OpenAPI.
  ///
  /// Preguntar por un campo concreto es más fiable que deducir capacidades de
  /// la existencia de otra ruta: dos servidores pueden ofrecer la misma ruta y
  /// aceptar datos distintos.
  Set<String> camposDelCuerpo(String method, String path) {
    final operacion = (_paths[path] as Map?)?[method.toLowerCase()] as Map?;
    final contenido = (operacion?['requestBody'] as Map?)?['content'] as Map?;
    var definicion =
        (contenido?['application/json'] as Map?)?['schema'] as Map?;
    final referencia = definicion?[r'$ref'] as String?;
    if (referencia != null) {
      definicion = _esquemas[referencia.split('/').last] as Map?;
    }
    final propiedades = (definicion?['properties'] as Map?)?.keys ?? const [];
    return propiedades.map((clave) => clave.toString()).toSet();
  }

  void requireFeature(String method, String path, String label) {
    if (!supports(method, path)) throw FeatureUnavailable(label);
  }

  @override
  Future<AppUser> login(String username, String password, UserRole role) async {
    _knownUsers.clear();
    _knownClassStaff.clear();
    final response = await api.request(
      'POST',
      '/auth/login',
      protected: false,
      body: {
        'username': username.trim(),
        'password': password,
        'role': role.name,
      },
    );
    api.token = response['access_token'] as String;
    _user = AppUser.fromJson(
      Map<String, dynamic>.from(response['user'] as Map),
    );
    try {
      await discover();
    } on ApiException {
      /* Existing operations do not depend on discovery. */
    }
    if (supportsProfileRead) {
      _user = await profile();
    }
    _agendaCache.clear();
    _agendaDayCache.clear();
    _pending.clear();
    _offline = false;
    if (_user!.role == UserRole.student) {
      _storage = await SharedPreferences.getInstance();
      _storageKey = 'autovida/${api.baseUri}/${_user!.username}/agenda';
      final saved = _storage!.getString(_storageKey!);
      if (saved != null) {
        try {
          final json = jsonDecode(saved) as Map;
          for (final entry in (json['agendas'] as Map).entries) {
            _agendaCache[entry.key as String] = (entry.value as List)
                .map(
                  (t) =>
                      AgendaTask.fromJson(Map<String, dynamic>.from(t as Map)),
                )
                .toList();
          }
          for (final entry in (json['agenda_days'] as Map? ?? {}).entries) {
            final value = Map<String, dynamic>.from(entry.value as Map);
            _agendaDayCache[entry.key as String] = AgendaDay(
              tasks: _agendaCache[entry.key as String] ?? const [],
              className: value['class_name'] as String?,
              breakTime: value['class_break_time'] as String?,
            );
          }
          _pending.addAll(
            (json['pending'] as List).map(
              (p) => Map<String, dynamic>.from(p as Map),
            ),
          );
        } on Object {
          await _storage!.remove(_storageKey!);
        }
      }
    }
    return _user!;
  }

  @override
  Future<void> logout() async {
    if (_pending.isNotEmpty) {
      try {
        await synchronize();
      } on Object {
        throw const ApiException(
          'Hay progreso pendiente de enviar. Recupera la conexión y pulsa Sincronizar antes de salir.',
        );
      }
    }
    try {
      await api.request('POST', '/auth/logout');
    } finally {
      api.token = null;
      _user = null;
      _knownUsers.clear();
      _knownClassStaff.clear();
      _agendaCache.clear();
      _agendaDayCache.clear();
      if (_storageKey != null) await _storage?.remove(_storageKey!);
      _pending.clear();
      _storageKey = null;
    }
  }

  /// Aulas con sus alumnos para que el alumno se busque antes de entrar.
  ///
  /// Sin sesión, `/classes` devuelve solo los nombres y hay que pedir cada
  /// aula por separado para obtener su alumnado. Los errores de la carga se
  /// propagan a la pantalla para poder explicar el fallo al alumno.
  @override
  Future<List<Classroom>> directory() async {
    final data = await api.request('GET', '/classes', protected: false);
    final nombres = (data['classes'] as List? ?? [])
        .map((aula) => (aula as Map)['class_name'] as String)
        .toList();
    final aulas = await Future.wait(nombres.map(_aulaPublica));
    final disponibles = aulas.nonNulls.toList();
    if (nombres.isNotEmpty && disponibles.isEmpty) {
      throw const ApiException(
        'No se ha podido cargar la información de las aulas. Comprueba la conexión e inténtalo de nuevo.',
      );
    }
    return disponibles;
  }

  /// Un aula con su alumnado, o `null` si deja de estar disponible mientras
  /// se consulta: una sola aula no debe tumbar toda la pantalla.
  Future<Classroom?> _aulaPublica(String nombre) async {
    try {
      final data = await api.request(
        'GET',
        '/classes/${segment(nombre)}',
        protected: false,
      );
      return Classroom.fromJson(data);
    } on ApiException {
      return null;
    }
  }

  @override
  Future<AppUser> profile() async {
    requireFeature('get', '/users/me', 'La consulta del perfil');
    final data = await api.request('GET', '/users/me');
    return _user = AppUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map? ?? data),
    );
  }

  @override
  Future<List<AppUser>> users() async {
    final result = _userList(await api.request('GET', '/users'), 'users');
    _knownUsers.addEntries(result.map((user) => MapEntry(user.username, user)));
    return result;
  }

  @override
  Future<List<AppUser>> unassignedStudents() async {
    // El personal no puede listar usuarios (GET /users le responde 403), así
    // que para él la lista sale de sus alumnos vinculados. Sin esto tendría
    // que saberse el nombre de usuario de memoria.
    final accounts = _user?.role == UserRole.admin
        ? await users()
        : await linkedStudents(_user!);
    final data = await api.request('GET', '/classes');
    final enrolled = <String>{};
    for (final entry in data['classes'] as List? ?? []) {
      var classroom = Map<String, dynamic>.from(entry as Map);
      if (classroom['students'] is! List) {
        classroom = await api.request(
          'GET',
          '/classes/${segment(classroom['class_name'] as String)}',
        );
      }
      if (classroom['students'] is! List) {
        throw const ApiException(
          'No se han podido comprobar las matrículas actuales.',
        );
      }
      enrolled.addAll(
        Classroom.fromJson(classroom).students.map((s) => s.username),
      );
    }
    return accounts
        .where(
          (user) =>
              user.role == UserRole.student &&
              !enrolled.contains(user.username),
        )
        .toList();
  }

  @override
  Future<void> saveUser(Json payload, {AppUser? previous}) async {
    final noticeError = studentNoticeSettingsError(
      payload,
      isAdmin: _user?.role == UserRole.admin,
    );
    if (noticeError != null) throw ApiException(noticeError);
    if (previous?.role == UserRole.student &&
        (_user?.role == UserRole.parent || _user?.role == UserRole.staff)) {
      if (payload.isEmpty ||
          payload.keys.any(
            (key) => !AccessSettings.defaults.containsKey(key),
          )) {
        throw const ApiException('Solo puedes modificar la accesibilidad.');
      }
      final linked = await linkedStudents(_user!);
      if (!linked.any((student) => student.username == previous!.username)) {
        throw const ApiException('No tienes acceso a este alumno.');
      }
    }
    final credentialError = studentCredentialChangesError(
      payload,
      previous: previous,
    );
    if (credentialError != null) throw ApiException(credentialError);

    await api.request(
      previous == null ? 'POST' : 'PUT',
      previous == null
          ? '/users'
          : '/users/${previous.role.name}/${segment(previous.username)}',
      body: payload,
    );
    if (previous?.username == _user?.username) {
      if (payload['password'] != null ||
          (payload['username'] != null &&
              payload['username'] != previous!.username)) {
        api.token = null;
        _user = null;
        api.onSessionExpired?.call();
      } else if (supportsProfileRead) {
        _user = await profile();
      }
    }
  }

  @override
  Future<void> deleteUser(AppUser user) async {
    await api.request(
      'DELETE',
      '/users/${user.role.name}/${segment(user.username)}',
    );
    if (_user?.username == user.username) {
      api.token = null;
      _user = null;
      api.onSessionExpired?.call();
    }
  }

  @override
  Future<List<Classroom>> classes() async {
    final data = await api.request('GET', '/classes');
    return Future.wait(
      (data['classes'] as List? ?? []).map(
        (entry) => _classroomWithStaff(Map<String, dynamic>.from(entry as Map)),
      ),
    );
  }

  @override
  Future<Classroom> classDetail(String name) async => _classroomWithStaff(
    await api.request('GET', '/classes/${segment(name)}'),
  );

  Future<Classroom> _classroomWithStaff(Json data) async {
    final classroom = Classroom.fromJson(data);
    if (classroom.staffComplete || _user?.role != UserRole.admin) {
      return classroom;
    }
    // Cada alumno pertenece a una sola aula: sus asociaciones de personal
    // identifican exactamente el personal de esa aula, incluso tras reabrirla.
    if (classroom.students.isNotEmpty &&
        supports('get', '/student-links/students/{student_username}')) {
      final links = await api.request(
        'GET',
        '/student-links/students/${segment(classroom.students.first.username)}',
      );
      if (links['staff'] is List) {
        final staff = _userList(links, 'staff', role: UserRole.staff);
        _knownClassStaff[classroom.name] = {
          for (final member in staff) member.username: member,
        };
        return Classroom(
          name: classroom.name,
          breakTime: classroom.breakTime,
          students: classroom.students,
          studentCount: classroom.studentCount,
          staff: staff,
        );
      }
    }
    // Las aulas vacías no tienen ninguna ruta que permita recuperar su
    // personal. Conservamos solo operaciones confirmadas, sin inventar datos.
    return Classroom(
      name: classroom.name,
      breakTime: classroom.breakTime,
      students: classroom.students,
      studentCount: classroom.studentCount,
      staffComplete: false,
      staff: _knownClassStaff[classroom.name]?.values.toList() ?? [],
    );
  }

  @override
  Future<void> saveClass(String name, {String? previous}) async {
    await api.request(
      previous == null ? 'POST' : 'PUT',
      previous == null ? '/classes' : '/classes/${segment(previous)}',
      body: {'class_name': name},
    );
    if (previous != null && previous != name) {
      final members = _knownClassStaff.remove(previous);
      if (members != null) _knownClassStaff[name] = members;
    }
  }

  @override
  Future<void> deleteClass(String name) async {
    await api.request('DELETE', '/classes/${segment(name)}');
    _knownClassStaff.remove(name);
  }

  @override
  Future<void> addStaff(String classroom, String username) async {
    await api.request(
      'POST',
      '/classes/${segment(classroom)}/staff/${segment(username)}',
    );
    _knownClassStaff.putIfAbsent(classroom, () => {})[username] =
        _knownUsers[username] ??
        AppUser(username: username, fullName: '', role: UserRole.staff);
  }

  @override
  Future<void> removeStaff(String classroom, String username) async {
    requireFeature(
      'delete',
      '/classes/{class_name}/staff/{staff_username}',
      'La retirada de personal de un aula',
    );
    await api.request(
      'DELETE',
      '/classes/${segment(classroom)}/staff/${segment(username)}',
    );
    _knownClassStaff[classroom]?.remove(username);
  }

  @override
  Future<void> enroll(
    String classroom,
    String username, {
    bool remove = false,
  }) async {
    if (_user?.role == UserRole.staff && !remove) {
      throw const ApiException(
        'Solo administración puede añadir alumnos a un aula.',
      );
    }
    await api.request(
      remove ? 'DELETE' : 'POST',
      '/classes/${segment(classroom)}/students/${segment(username)}',
    );
  }

  @override
  Future<List<AppUser>> linkedStudents(
    AppUser user, {
    bool includeAccessibility = false,
  }) async {
    final type = user.role == UserRole.parent ? 'parents' : 'staff';
    return _userList(
      await api.request(
        'GET',
        '/student-links/$type/${segment(user.username)}/students',
        query: {if (includeAccessibility) 'include_accessibility': 'true'},
      ),
      'students',
      role: UserRole.student,
    );
  }

  @override
  Future<List<AppUser>> parents(String student) async => _userList(
    await api.request('GET', '/student-links/students/${segment(student)}'),
    'parents',
    role: UserRole.parent,
  );
  @override
  Future<void> linkParent(
    String student,
    String parent, {
    bool remove = false,
  }) async {
    await api.request(
      remove ? 'DELETE' : 'POST',
      '/student-links/students/${segment(student)}/parents/${segment(parent)}',
    );
  }

  @override
  Future<List<AgendaTask>> agenda(
    String student,
    DateTime date, {
    AgendaFilters filters = const AgendaFilters(),
  }) async => (await agendaDay(student, date, filters: filters)).tasks;

  @override
  Future<AgendaDay> agendaDay(
    String student,
    DateTime date, {
    AgendaFilters filters = const AgendaFilters(),
  }) async {
    final own = _user?.role == UserRole.student;
    final template = own
        ? '/student-tasks/me'
        : '/student-tasks/students/{student_username}';
    requireFeature('get', template, 'La consulta de la agenda individual');
    final query = {'task_date': isoDate(date), if (!own) ...filters.toQuery()};
    final key =
        '$student/${isoDate(date)}${!own && !filters.isEmpty ? '/${jsonEncode(filters.toQuery())}' : ''}';
    try {
      await synchronize();
      final data = await api.request(
        'GET',
        own
            ? '/student-tasks/me'
            : '/student-tasks/students/${segment(student)}',
        query: query,
      );
      final tasks = _tasks(data);
      _agendaCache[key] = tasks;
      final result = AgendaDay(
        tasks: own ? filters.apply(tasks) : tasks,
        className: data['class_name'] as String?,
        breakTime: data['class_break_time'] as String?,
      );
      _agendaDayCache[key] = result;
      _offline = false;
      await _persist();
      return result;
    } on ApiException catch (error) {
      // Cached data is never substituted for permission failures or expired sessions.
      if (error.code == null &&
          error.status == null &&
          _agendaCache.containsKey(key)) {
        _offline = true;
        final cached = _agendaDayCache[key];
        return AgendaDay(
          tasks: own ? filters.apply(_agendaCache[key]!) : _agendaCache[key]!,
          className: cached?.className,
          breakTime: cached?.breakTime,
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<AgendaTask>> classTasks(String name) async {
    final data = await api.request('GET', '/classes/${segment(name)}/tasks');
    // La guía devuelve class_name en el sobre, no en cada tarea.
    return _tasks({
      ...data,
      'tasks': [
        for (final task in data['tasks'] as List? ?? [])
          {...Map<String, dynamic>.from(task as Map), 'class_name_fk': name},
      ],
    });
  }

  @override
  Future<List<PredefinedTaskTemplate>> predefinedTasks() async {
    requireFeature(
      'get',
      '/student-tasks/predefined-tasks',
      'El banco de tareas',
    );
    final data = await api.request('GET', '/student-tasks/predefined-tasks');
    return (data['tasks'] as List? ?? const [])
        .map(
          (item) => PredefinedTaskTemplate.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  @override
  Future<int> createPredefinedTask({
    required String title,
    required int duration,
    required String startHour,
    String? category,
    int? pictogramId,
    Uint8List? image,
    String? imageAltText,
  }) async {
    if (!canCreatePredefinedTasks) {
      throw const ApiException(
        'No tienes permiso para crear plantillas.',
        status: 403,
      );
    }
    requireFeature(
      'post',
      '/student-tasks/predefined-tasks',
      'Crear una tarea para el banco',
    );
    final cleanCategory = category?.trim();
    final cleanAltText = imageAltText?.trim();
    final result = await api.request(
      'POST',
      '/student-tasks/predefined-tasks',
      body: {
        'task_title': title.trim(),
        'task_start_hour': startHour,
        'task_duration': duration,
        'task_category': ?(cleanCategory?.isNotEmpty == true
            ? cleanCategory
            : null),
        'task_pictogram_id': ?pictogramId,
        'task_image_base64': ?(image == null ? null : base64Encode(image)),
        'task_image_alt_text':
            ?(image != null && cleanAltText?.isNotEmpty == true
            ? cleanAltText
            : null),
      },
    );
    final id = result['task_id'];
    if (id is! int) {
      throw const ApiException('El servidor no confirmó la tarea creada.');
    }
    return id;
  }

  @override
  Future<void> updatePredefinedTask({
    required PredefinedTaskTemplate previous,
    required String title,
    required int duration,
    String? startHour,
    String? category,
    int? pictogramId,
    required bool useImage,
    Uint8List? image,
    String? imageAltText,
    String? imageFilename,
  }) async {
    if (!canManagePredefinedTasks) {
      throw const ApiException(
        'No tienes permiso para modificar plantillas.',
        status: 403,
      );
    }
    const featurePath = '/student-tasks/predefined-tasks/{task_id}';
    requireFeature('put', featurePath, 'Modificar una tarea del banco');
    final imagePath = '/student-tasks/predefined-tasks/${previous.id}/image';
    final cleanAltText = imageAltText?.trim();
    if (useImage) {
      Uint8List? bytes = image;
      if (bytes == null &&
          previous.imageUrl != null &&
          cleanAltText != (previous.imageAlt?.trim() ?? '')) {
        bytes = await api.image(imagePath);
      }
      if (bytes != null) {
        ContentImages.compartido.olvidarUna(imagePath);
        await api.uploadImage(
          imagePath,
          bytes,
          imageFilename ?? 'tarea-${previous.id}.png',
          fields: {
            'alt_text': cleanAltText?.isNotEmpty == true
                ? cleanAltText!
                : title.trim(),
          },
          subject: 'la imagen de la tarea',
        );
      } else if (previous.imageUrl == null) {
        throw const ApiException('Selecciona una imagen para la tarea.');
      }
    } else if (previous.imageUrl != null) {
      requireFeature(
        'delete',
        '$featurePath/image',
        'Quitar la imagen de la tarea',
      );
      await api.request('DELETE', imagePath);
      ContentImages.compartido.olvidarUna(imagePath);
    }
    await api.request(
      'PUT',
      '/student-tasks/predefined-tasks/${previous.id}',
      body: {
        'task_title': title.trim(),
        'task_duration': duration,
        if (startHour != null) 'task_start_hour': startHour,
        'task_category': category?.trim().isNotEmpty == true
            ? category!.trim()
            : null,
        'task_pictogram_id': pictogramId,
      },
    );
  }

  @override
  Future<void> deletePredefinedTask(PredefinedTaskTemplate template) async {
    if (!canManagePredefinedTasks) {
      throw const ApiException(
        'No tienes permiso para eliminar plantillas.',
        status: 403,
      );
    }
    requireFeature(
      'delete',
      '/student-tasks/predefined-tasks/{task_id}',
      'Eliminar una tarea del banco',
    );
    await api.request(
      'DELETE',
      '/student-tasks/predefined-tasks/${template.id}',
    );
  }

  @override
  Future<AgendaTask> addPredefinedTask(
    String student,
    PredefinedTaskTemplate template,
    DateTime date, {
    required String startHour,
  }) async {
    final user = _user;
    final propia = user?.role == UserRole.student && user?.username == student;
    final adulta =
        user?.role == UserRole.parent || user?.role == UserRole.staff;
    if (propia &&
        !user!.access.flag('task_mod') &&
        user.access.flag('predefined_tasks')) {
      throw const ApiException(
        'No tienes permiso para añadir tareas del banco a tu agenda.',
        status: 403,
      );
    }
    if (!propia && !adulta) {
      throw const ApiException(
        'No puedes añadir una tarea del banco a esta agenda.',
        status: 403,
      );
    }
    final path = propia
        ? '/student-tasks/me/predefined-tasks/${template.id}'
        : '/student-tasks/students/${segment(student)}/predefined-tasks/${template.id}';
    requireFeature(
      'post',
      propia
          ? '/student-tasks/me/predefined-tasks/{template_id}'
          : '/student-tasks/students/{student_username}/predefined-tasks/{template_id}',
      'Añadir una tarea del banco a la agenda',
    );
    final role = propia ? UserRole.student : user!.role;
    final scheduleProblem = scheduleError(role, startHour, template.duration);
    if (scheduleProblem != null) throw ApiException(scheduleProblem);
    final result = await api.request(
      'POST',
      path,
      body: {'task_date': isoDate(date), 'task_start_hour': startHour},
    );
    final taskId = result['task_id'] as int?;
    final tasks = await agenda(student, date);
    return tasks.firstWhere(
      (task) => task.id == taskId,
      orElse: () => throw const ApiException(
        'La tarea se añadió, pero no se pudo actualizar la agenda. Recarga la pantalla.',
      ),
    );
  }

  @override
  Future<List<PredefinedStepTemplate>> predefinedSteps() async {
    requireFeature(
      'get',
      '/student-tasks/predefined-steps',
      'El banco de pasos',
    );
    final data = await api.request('GET', '/student-tasks/predefined-steps');
    return (data['steps'] as List? ?? const [])
        .map(
          (item) => PredefinedStepTemplate.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  @override
  bool get canCreatePredefinedSteps =>
      (_user?.role == UserRole.parent || _user?.role == UserRole.staff) &&
      supports('post', '/student-tasks/predefined-steps');
  @override
  bool get canManagePredefinedSteps =>
      (_user?.role == UserRole.parent || _user?.role == UserRole.staff) &&
      supports('put', '/student-tasks/predefined-steps/{step_id}') &&
      supports('delete', '/student-tasks/predefined-steps/{step_id}');

  @override
  Future<int> createPredefinedStep({
    required String description,
    String? category,
    int? pictogramId,
    Uint8List? image,
    String? imageAltText,
  }) async {
    if (!canCreatePredefinedSteps) {
      throw const ApiException(
        'No tienes permiso para crear plantillas.',
        status: 403,
      );
    }
    requireFeature(
      'post',
      '/student-tasks/predefined-steps',
      'Crear un paso para el banco',
    );
    final cleanCategory = category?.trim();
    final cleanAltText = imageAltText?.trim();
    final result = await api.request(
      'POST',
      '/student-tasks/predefined-steps',
      body: {
        'step_description': description.trim(),
        'step_category': ?(cleanCategory?.isNotEmpty == true
            ? cleanCategory
            : null),
        'step_pictogram_id': ?pictogramId,
        'step_image_base64': ?(image == null ? null : base64Encode(image)),
        'step_image_alt_text':
            ?(image != null && cleanAltText?.isNotEmpty == true
            ? cleanAltText
            : null),
      },
    );
    final id = result['step_id'];
    if (id is! int) {
      throw const ApiException('El servidor no confirmó el paso creado.');
    }
    return id;
  }

  @override
  Future<void> updatePredefinedStep({
    required PredefinedStepTemplate previous,
    required String description,
    String? category,
    int? pictogramId,
    required bool useImage,
    Uint8List? image,
    String? imageAltText,
    String? imageFilename,
  }) async {
    if (!canManagePredefinedSteps) {
      throw const ApiException(
        'No tienes permiso para modificar plantillas.',
        status: 403,
      );
    }
    const featurePath = '/student-tasks/predefined-steps/{step_id}';
    requireFeature('put', featurePath, 'Modificar un paso del banco');
    final imagePath = '/student-tasks/predefined-steps/${previous.id}/image';
    final cleanAltText = imageAltText?.trim();
    if (useImage) {
      Uint8List? bytes = image;
      if (bytes == null &&
          previous.imageUrl != null &&
          cleanAltText != (previous.imageAlt?.trim() ?? '')) {
        bytes = await api.image(imagePath);
      }
      if (bytes != null) {
        ContentImages.compartido.olvidarUna(imagePath);
        await api.uploadImage(
          imagePath,
          bytes,
          imageFilename ?? 'paso-${previous.id}.png',
          fields: {
            'alt_text': cleanAltText?.isNotEmpty == true
                ? cleanAltText!
                : description.trim(),
          },
          subject: 'la imagen del paso',
        );
      } else if (previous.imageUrl == null) {
        throw const ApiException('Selecciona una imagen para el paso.');
      }
    } else if (previous.imageUrl != null) {
      requireFeature(
        'delete',
        '$featurePath/image',
        'Quitar la imagen del paso',
      );
      await api.request('DELETE', imagePath);
      ContentImages.compartido.olvidarUna(imagePath);
    }
    await api.request(
      'PUT',
      '/student-tasks/predefined-steps/${previous.id}',
      body: {
        'step_description': description.trim(),
        'step_category': category?.trim().isNotEmpty == true
            ? category!.trim()
            : null,
        'step_pictogram_id': pictogramId,
      },
    );
  }

  @override
  Future<void> deletePredefinedStep(PredefinedStepTemplate template) async {
    if (!canManagePredefinedSteps) {
      throw const ApiException(
        'No tienes permiso para eliminar plantillas.',
        status: 403,
      );
    }
    requireFeature(
      'delete',
      '/student-tasks/predefined-steps/{step_id}',
      'Eliminar un paso del banco',
    );
    await api.request(
      'DELETE',
      '/student-tasks/predefined-steps/${template.id}',
    );
  }

  @override
  Future<AgendaTask> addPredefinedStep(
    String student,
    AgendaTask task,
    PredefinedStepTemplate step,
  ) async {
    if (_user?.role != UserRole.student || _user?.username != student) {
      throw const ApiException(
        'Solo puedes añadir pasos a tu propia agenda.',
        status: 403,
      );
    }
    if (!_user!.access.flag('task_mod') &&
        _user!.access.flag('predefined_tasks')) {
      throw const ApiException(
        'No tienes permiso para añadir pasos del banco a tus tareas.',
        status: 403,
      );
    }
    requireFeature(
      'post',
      '/student-tasks/me/{task_id}/predefined-steps/{step_id}',
      'Añadir un paso del banco a la tarea',
    );
    final result = await api.request(
      'POST',
      '/student-tasks/me/${task.id}/predefined-steps/${step.id}',
      query: {'task_date': task.dateKey},
    );
    final id = result['task_id'] as int? ?? task.id;
    final actualizadas = await agenda(student, task.date);
    final actualizada = actualizadas.where((item) => item.id == id).firstOrNull;
    if (actualizada == null) {
      throw const ApiException(
        'El paso se añadió, pero no se pudo actualizar la tarea. Recarga la pantalla.',
      );
    }
    return taskWithSteps(actualizada, student: student);
  }

  @override
  Future<AgendaTask> saveTask(
    String student,
    TaskDraft draft, {
    AgendaTask? previous,
    String? classroom,
  }) async {
    if (_offline) {
      throw const ApiException(
        'Necesitas conexión para crear o modificar tareas.',
      );
    }
    if (previous == null &&
        _user?.role == UserRole.student &&
        !_user!.access.flag('task_mod')) {
      throw const ApiException(
        'No tienes permiso para crear tareas en tu agenda.',
        status: 403,
      );
    }
    if (previous != null && classroom == null && !mayModifyTask(previous)) {
      throw const ApiException(
        'No tienes permiso para modificar esta tarea o su horario no lo permite.',
        status: 403,
      );
    }
    final own = _user?.role == UserRole.student;
    if (previous != null &&
        classroom == null &&
        !supports(
          'put',
          own
              ? '/student-tasks/me/{task_id}'
              : '/student-tasks/students/{student_username}/{task_id}',
        )) {
      throw const FeatureUnavailable('La edición de tareas individuales');
    }
    final path = classroom != null
        ? '/classes/${segment(classroom)}/tasks${previous == null ? '' : '/${previous.id}'}'
        : '${own ? '/student-tasks/me' : '/student-tasks/students/${segment(student)}'}${previous == null ? '' : '/${previous.id}'}';
    final body = draft.toApiJson();
    // La descripción viaja en el esquema de pasos: si el servidor todavía no
    // lo admite, la tarea se guarda con sus datos básicos.
    if (!supportsTaskContent) body.remove('steps');
    final data = await api.request(
      previous == null ? 'POST' : 'PUT',
      path,
      body: body,
      query: previous != null && classroom == null
          ? {'task_date': previous.dateKey}
          : null,
    );
    return AgendaTask.fromJson(data);
  }

  @override
  Future<void> deleteTask(
    String student,
    AgendaTask task, {
    String? classroom,
  }) async {
    final own = _user?.role == UserRole.student;
    await api.request(
      'DELETE',
      classroom != null
          ? '/classes/${segment(classroom)}/tasks/${task.id}'
          : own
          ? '/student-tasks/me/${task.id}'
          : '/student-tasks/students/${segment(student)}/${task.id}',
      query: classroom == null ? {'task_date': task.dateKey} : null,
    );
  }

  @override
  Future<AgendaTask> taskWithSteps(AgendaTask task, {String? student}) async {
    final Json data;
    final classView =
        task.className != null &&
        student == null &&
        _user?.role == UserRole.staff;
    if (classView) {
      data = await api.request(
        'GET',
        '/classes/${segment(task.className!)}/tasks',
      );
    } else {
      final own = _user?.role == UserRole.student;
      if (!own &&
          (_user?.role != UserRole.parent && _user?.role != UserRole.staff)) {
        throw const ApiException(
          'No puedes consultar esta agenda.',
          status: 403,
        );
      }
      if (!own && (student == null || student.isEmpty)) {
        throw const ApiException(
          'Selecciona el alumno de esta tarea.',
          status: 422,
        );
      }
      if (own && student != null && student != _user!.username) {
        throw const ApiException(
          'Solo puedes consultar tu propia agenda.',
          status: 403,
        );
      }
      data = await api.request(
        'GET',
        own
            ? '/student-tasks/me'
            : '/student-tasks/students/${segment(student!)}',
        query: {'task_date': task.dateKey},
      );
    }
    final rows = data['tasks'] as List? ?? [];
    final row = rows
        .cast<Map>()
        .where((entry) => entry['task_id'] == task.id)
        .firstOrNull;
    if (row == null) {
      throw const ApiException(
        'La tarea ya no está disponible en esta agenda.',
        status: 404,
      );
    }
    if (row['steps'] is! List) {
      throw const FeatureUnavailable('La consulta completa de pasos');
    }
    final fresh = AgendaTask.fromJson({
      ...Map<String, dynamic>.from(row),
      if (classView) 'class_name_fk': task.className,
    });
    // No se mezclan datos de una lectura antigua con el estado actual del servidor.
    return fresh;
  }

  @override
  Future<List<TaskStep>> taskSteps(AgendaTask task, {String? student}) async =>
      (await taskWithSteps(task, student: student)).steps;

  String _taskPath(AgendaTask task) => task.className == null
      ? '/student-tasks/${task.id}'
      : '/classes/${segment(task.className!)}/tasks/${task.id}';

  String _stepPath(AgendaTask task) => '${_taskPath(task)}/steps';

  Future<void> _invalidateSteps(int taskId) async {
    for (final tasks in _agendaCache.values) {
      for (var i = 0; i < tasks.length; i++) {
        if (tasks[i].id == taskId) {
          tasks[i] = AgendaTask.fromJson(tasks[i].toJson()..remove('steps'));
        }
      }
    }
    await _persist();
  }

  @override
  Future<TaskStep> createTaskStep(
    AgendaTask task,
    String description, {
    int? pictogramId,
  }) async {
    final text = description.trim();
    if (text.isEmpty || task.id <= 0) {
      throw const ApiException(
        'Escribe la descripción de un paso válido.',
        status: 422,
      );
    }
    if (!mayAddTaskStep(task)) {
      throw const ApiException(
        'No tienes permiso para añadir pasos a esta tarea o su horario no lo permite.',
        status: 403,
      );
    }
    requireFeature(
      'post',
      task.className == null
          ? '/student-tasks/{task_id}/steps'
          : '/classes/{class_name}/tasks/{task_id}/steps',
      'El alta de pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.request(
      'POST',
      _stepPath(task),
      body: {'step_description': text, 'step_pictogram_id': ?pictogramId},
    );
    if (data['step_id'] is! int ||
        (data['step_id'] as int) <= 0 ||
        data['step_index'] is! int ||
        (data['step_index'] as int) < 0 ||
        data['step_description'] is! String ||
        (data['step_description'] as String).trim().isEmpty ||
        data['step_finished'] is! bool ||
        data['generic_task_id_fk'] != task.id ||
        task.className != null && data['class_name'] != task.className) {
      throw const ApiException(
        'El servidor no ha devuelto los datos esperados del paso creado.',
      );
    }
    // No se encola ni se reintenta un POST: cada alta se confirma una sola vez.
    return TaskStep.fromJson({...data, 'step_required': false});
  }

  @override
  Future<TaskStep> updateTaskStep(
    AgendaTask task,
    int stepId, {
    String? description,
    int? index,
    int? pictogramId,
    bool clearPictogram = false,
  }) async {
    if (!mayEditTaskStep(task)) {
      throw const ApiException(
        'No tienes permiso para editar los pasos de esta tarea.',
        status: 403,
      );
    }
    final text = description?.trim();
    final tocaElPictograma = pictogramId != null || clearPictogram;
    if (stepId <= 0 ||
        (text == null && index == null && !tocaElPictograma) ||
        text != null && text.isEmpty ||
        index != null && index < 0) {
      throw const ApiException(
        'Indica una descripción no vacía o una posición válida.',
        status: 422,
      );
    }
    requireFeature(
      'put',
      task.className == null
          ? '/student-tasks/{task_id}/steps/{step_id}'
          : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}',
      'La edición de pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.request(
      'PUT',
      '${_stepPath(task)}/$stepId',
      // Omitir el pictograma conserva el que haya; solo `null` lo quita, así
      // que la limpieza se manda explícita.
      body: {
        'step_description': ?text,
        'step_index': ?index,
        if (tocaElPictograma) 'step_pictogram_id': pictogramId,
      },
    );
    if (data['step_id'] != stepId ||
        data['generic_task_id_fk'] != task.id ||
        data['step_description'] is! String ||
        (data['step_description'] as String).trim().isEmpty ||
        data['step_finished'] is! bool ||
        data['step_index'] is! int ||
        (data['step_index'] as int) < 0 ||
        task.className != null && data['class_name'] != task.className) {
      throw const ApiException(
        'El servidor no ha confirmado correctamente el paso actualizado.',
      );
    }
    return TaskStep.fromJson(data);
  }

  @override
  Future<void> deleteTaskStep(AgendaTask task, int stepId) async {
    if (!mayAddTaskStep(task)) {
      throw const ApiException(
        'No puedes eliminar pasos de esta tarea.',
        status: 403,
      );
    }
    if (stepId <= 0) throw const ApiException('Paso no válido.', status: 422);
    requireFeature(
      'delete',
      task.className == null
          ? '/student-tasks/{task_id}/steps/{step_id}'
          : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}',
      'El borrado de pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.request('DELETE', '${_stepPath(task)}/$stepId');
    if (data['task_id'] != task.id ||
        data['deleted_step_id'] != stepId ||
        data['remaining_steps'] is! int ||
        (data['remaining_steps'] as int) < 0 ||
        task.className != null && data['class_name'] != task.className) {
      throw const ApiException(
        'El servidor no ha confirmado correctamente el borrado del paso.',
      );
    }
  }

  @override
  Future<List<TaskStep>> reorderTaskSteps(
    AgendaTask task,
    List<int> stepIds,
  ) async {
    if (!mayReorderTaskSteps(task)) {
      throw const ApiException(
        'Solo el personal que creó la tarea puede reordenarla.',
        status: 403,
      );
    }
    final expected = task.steps.map((step) => step.id).toSet();
    if (!task.stepsLoaded ||
        stepIds.any((id) => id <= 0) ||
        stepIds.toSet().length != stepIds.length ||
        expected.length != stepIds.length ||
        !expected.containsAll(stepIds)) {
      throw const ApiException(
        'El orden debe incluir una vez todos los pasos de la tarea.',
        status: 422,
      );
    }
    requireFeature(
      'put',
      task.className == null
          ? '/student-tasks/{task_id}/steps/order'
          : '/classes/{class_name}/tasks/{task_id}/steps/order',
      'La reordenación de pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.request(
      'PUT',
      '${_stepPath(task)}/order',
      body: {'step_ids': stepIds},
    );
    if (data['task_id'] != task.id ||
        data['steps'] is! List ||
        task.className != null && data['class_name'] != task.className) {
      throw const ApiException(
        'El servidor no ha confirmado el orden de los pasos.',
      );
    }
    final steps = (data['steps'] as List)
        .map(
          (step) => TaskStep.fromJson(Map<String, dynamic>.from(step as Map)),
        )
        .toList();
    if (steps.length != stepIds.length ||
        [
          for (var i = 0; i < steps.length; i++)
            steps[i].id == stepIds[i] && steps[i].index == i,
        ].any((valid) => !valid)) {
      throw const ApiException(
        'El servidor ha devuelto un orden de pasos inesperado.',
      );
    }
    return steps;
  }

  @override
  Future<void> setAlternative(int taskId, int? alternativeId) async {
    await api.request(
      'PUT',
      '/student-tasks/$taskId/alternative',
      body: {'alt_task_id_fk': alternativeId},
    );
  }

  @override
  Future<AgendaTask> progress(
    String student,
    AgendaTask task, {
    int? stepId,
    bool? finished,
    bool complete = false,
  }) async {
    requireFeature(
      'patch',
      '/student-tasks/me/{task_id}/progress',
      'El registro de pasos y tareas completados',
    );
    final body = <String, dynamic>{
      'step_id': ?stepId,
      if (stepId != null) 'step_finished': finished ?? true,
      'complete': complete,
    };
    try {
      await synchronize();
      final data = await api.request(
        'PATCH',
        '/student-tasks/me/${task.id}/progress',
        query: {'task_date': task.dateKey},
        body: body,
      );
      final updated = AgendaTask.fromJson(data);
      _replaceCached(student, updated);
      _offline = false;
      await _persist();
      return updated;
    } on ApiException catch (error) {
      if (error.code != null ||
          error.status != null ||
          _user?.role != UserRole.student) {
        rethrow;
      }
      final steps = task.steps
          .map((s) => s.id == stepId ? s.complete(finished ?? true) : s)
          .toList();
      if (complete && steps.any((s) => !s.finished)) {
        throw const ApiException(
          'No se puede completar la tarea hasta haber completado todos sus '
          'pasos.',
        );
      }
      // Un paso suelto viaja con `complete: false`: no marca nada más.
      final updated = stepId != null && !complete
          ? task.withProgress(steps)
          : task.withProgress(
              steps,
              done: complete,
              movedTo: complete ? null : task.date.add(const Duration(days: 1)),
            );
      _pending.add({
        'task_id': task.id,
        'task_date': task.dateKey,
        'body': body,
      });
      _replaceCached(student, updated);
      _offline = true;
      await _persist();
      return updated;
    }
  }

  @override
  Future<TaskRun> resumeTask(String student, AgendaTask task) async {
    requireFeature(
      'post',
      '/student-tasks/me/{task_id}/resume',
      'El temporizador de las tareas',
    );
    final data = await api.request(
      'POST',
      '/student-tasks/me/${task.id}/resume',
      query: {'task_date': task.dateKey},
    );
    final run = _enMarcha(task, data);
    _replaceCached(student, run.task);
    await _persist();
    return run;
  }

  @override
  Future<AgendaTask> pauseTask(String student, AgendaTask task) async {
    requireFeature(
      'post',
      '/student-tasks/me/{task_id}/pause',
      'El temporizador de las tareas',
    );
    final data = await api.request(
      'POST',
      '/student-tasks/me/${task.id}/pause',
      query: {'task_date': task.dateKey},
    );
    final actualizada = _enMarcha(task, data).task;
    _replaceCached(student, actualizada);
    await _persist();
    return actualizada;
  }

  /// La respuesta de iniciar o pausar trae el reloj y los pasos con el
  /// progreso del alumno, pero con otros nombres que la agenda.
  TaskRun _enMarcha(AgendaTask task, Json data) {
    final skipped = data['skipped'] == true;
    final actual = data['current_step'] ?? data['first_step'];
    return TaskRun(
      task: AgendaTask.fromJson({
        ...task.toJson(),
        // `skipped` cierra la instancia del día, aunque una respuesta del
        // backend no incluya task_status en el payload.
        'task_status': skipped && data['task_visible'] != false
            ? 'not_completed'
            : data['task_status'] ?? task.toJson()['task_status'],
        'task_finished': data['task_finished'] ?? task.finished,
        'task_visible': data['task_visible'] ?? task.visibleToStudent,
        'moved_to_date': data['moved_to_date'] ?? task.movedToDate,
        'task_remaining_seconds':
            data['remaining_seconds'] ?? task.remainingSeconds,
        'task_started_at': data['task_started_at'],
        'has_timer': data['has_timer'],
        if (data['steps'] is List) 'steps': data['steps'],
      }),
      skipped: skipped,
      currentStepId: actual is Map ? actual['step_id'] as int? : null,
    );
  }

  void _replaceCached(String student, AgendaTask task) {
    final key = '$student/${task.dateKey}';
    final list = _agendaCache.putIfAbsent(key, () => []);
    final index = list.indexWhere((t) => t.id == task.id);
    if (index < 0) {
      list.add(task);
    } else {
      list[index] = task;
    }
  }

  Future<void> _persist() async {
    if (_storageKey == null) return;
    await _storage!.setString(
      _storageKey!,
      jsonEncode({
        'agendas': {
          for (final entry in _agendaCache.entries)
            entry.key: entry.value.map((t) => t.toJson()).toList(),
        },
        'agenda_days': {
          for (final entry in _agendaDayCache.entries)
            entry.key: {
              'class_name': entry.value.className,
              'class_break_time': entry.value.breakTime,
            },
        },
        'pending': _pending,
      }),
    );
  }

  @override
  Future<void> checkConnection() async {
    await api.request('GET', '/', protected: false);
  }

  @override
  Future<void> synchronize() async {
    if (_syncing != null) return _syncing!;
    _syncing = _synchronize();
    try {
      await _syncing;
    } finally {
      _syncing = null;
    }
  }

  Future<void> _synchronize() async {
    if (_pending.isEmpty && _offline) {
      // Comprobación de vida contra la raíz de la API, que existe en
      // cualquier servidor: /users/me es una ampliación opcional.
      await api.request('GET', '/', protected: false);
    }
    while (_pending.isNotEmpty) {
      final item = _pending.first;
      await api.request(
        'PATCH',
        '/student-tasks/me/${item['task_id']}/progress',
        query: {'task_date': item['task_date'] as String},
        body: Map<String, dynamic>.from(item['body'] as Map),
      );
      _pending.removeAt(0);
      await _persist();
    }
    _offline = false;
  }

  @override
  Future<Uint8List?> contentImage(String url) async {
    try {
      return await api.image(url);
    } on ApiException catch (e) {
      // La imagen pudo retirarse entre el listado y esta petición: eso no es
      // un fallo que haya que enseñar, simplemente ya no hay dibujo.
      if (e.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<String> setTaskImage(
    AgendaTask task,
    Uint8List image,
    String filename, {
    String? altText,
  }) async {
    if (!mayChangeContentImage(task)) {
      throw const ApiException(
        'No puedes cambiar la imagen de esta tarea.',
        status: 403,
      );
    }
    requireFeature(
      'put',
      task.className == null
          ? '/student-tasks/{task_id}/image'
          : '/classes/{class_name}/tasks/{task_id}/image',
      'La imagen de apoyo visual de las tareas',
    );
    final data = await api.uploadImage(
      '${_taskPath(task)}/image',
      image,
      filename,
      fields: {
        if (altText != null && altText.trim().isNotEmpty)
          'alt_text': altText.trim(),
      },
      subject: 'la imagen de la tarea',
    );
    final alt = data['task_image_alt_text'];
    if (data['task_id'] != task.id ||
        data['image_url'] is! String ||
        alt is! String ||
        alt.trim().isEmpty) {
      throw const ApiException(
        'El servidor no ha confirmado correctamente la imagen de la tarea.',
      );
    }
    _agendaCache.clear();
    await _persist();
    return alt;
  }

  @override
  Future<void> removeTaskImage(AgendaTask task) async {
    if (!mayChangeContentImage(task)) {
      throw const ApiException(
        'No puedes cambiar la imagen de esta tarea.',
        status: 403,
      );
    }
    requireFeature(
      'delete',
      task.className == null
          ? '/student-tasks/{task_id}/image'
          : '/classes/{class_name}/tasks/{task_id}/image',
      'La imagen de apoyo visual de las tareas',
    );
    final data = await api.request('DELETE', '${_taskPath(task)}/image');
    if (data['task_id'] != task.id || data['image_url'] != null) {
      throw const ApiException(
        'El servidor no ha confirmado que la imagen se haya retirado.',
      );
    }
    _agendaCache.clear();
    await _persist();
  }

  @override
  Future<TaskStep> setTaskStepImage(
    AgendaTask task,
    int stepId,
    Uint8List image,
    String filename, {
    String? altText,
  }) async {
    if (!mayChangeContentImage(task)) {
      throw const ApiException(
        'No puedes cambiar la imagen de este paso.',
        status: 403,
      );
    }
    if (stepId <= 0) throw const ApiException('Paso no válido.', status: 422);
    requireFeature(
      'put',
      task.className == null
          ? '/student-tasks/{task_id}/steps/{step_id}/image'
          : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}/image',
      'La imagen de apoyo visual de los pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.uploadImage(
      '${_stepPath(task)}/$stepId/image',
      image,
      filename,
      fields: {
        if (altText != null && altText.trim().isNotEmpty)
          'alt_text': altText.trim(),
      },
      subject: 'la imagen del paso',
    );
    return _pasoConImagen(task, stepId, data, retirada: false);
  }

  @override
  Future<TaskStep> removeTaskStepImage(AgendaTask task, int stepId) async {
    if (!mayChangeContentImage(task)) {
      throw const ApiException(
        'No puedes cambiar la imagen de este paso.',
        status: 403,
      );
    }
    if (stepId <= 0) throw const ApiException('Paso no válido.', status: 422);
    requireFeature(
      'delete',
      task.className == null
          ? '/student-tasks/{task_id}/steps/{step_id}/image'
          : '/classes/{class_name}/tasks/{task_id}/steps/{step_id}/image',
      'La imagen de apoyo visual de los pasos',
    );
    await _invalidateSteps(task.id);
    final data = await api.request(
      'DELETE',
      '${_stepPath(task)}/$stepId/image',
    );
    return _pasoConImagen(task, stepId, data, retirada: true);
  }

  /// Comprueba la respuesta de las imágenes de un paso. Al retirarla no debe
  /// quedar dirección; al ponerla, ni dirección vacía ni texto alternativo
  /// vacío. En los dos casos el paso conserva su descripción y su posición.
  TaskStep _pasoConImagen(
    AgendaTask task,
    int stepId,
    Json data, {
    required bool retirada,
  }) {
    final alt = data['step_image_alt_text'];
    final malLaImagen = retirada
        ? data['image_url'] != null
        : data['image_url'] is! String || alt is! String || alt.trim().isEmpty;
    if (data['step_id'] != stepId ||
        data['generic_task_id_fk'] != task.id ||
        data['step_index'] is! int ||
        (data['step_index'] as int) < 0 ||
        data['step_description'] is! String ||
        malLaImagen) {
      throw ApiException(
        retirada
            ? 'El servidor no ha confirmado que la imagen del paso se haya retirado.'
            : 'El servidor no ha confirmado correctamente la imagen del paso.',
      );
    }
    return TaskStep.fromJson(data);
  }

  @override
  Future<Uint8List?> avatar(AppUser user) => api.image(
    _user?.username == user.username && _user?.role == user.role
        ? '/users/me/avatar'
        : '/users/${user.role.name}/${segment(user.username)}/avatar-image',
  );
  @override
  Future<void> uploadAvatar(Uint8List image, String filename) {
    requireFeature('put', '/users/me/avatar', 'El cambio de tu foto');
    return api.uploadAvatar(image, filename);
  }

  @override
  Future<void> uploadAvatarOf(AppUser user, Uint8List image, String filename) {
    requireFeature(
      'put',
      '/users/{role}/{username}/avatar',
      'El cambio de la foto de otra persona desde administración',
    );
    return api.uploadAvatar(
      image,
      filename,
      path: '/users/${user.role.name}/${segment(user.username)}/avatar',
    );
  }

  @override
  void close() {
    _agendaCache.clear();
    _agendaDayCache.clear();
    api.close();
  }

  List<AppUser> _userList(Json data, String key, {UserRole? role}) =>
      (data[key] as List? ?? [])
          .map(
            (e) => AppUser.fromJson(
              Map<String, dynamic>.from(e as Map),
              role: role,
            ),
          )
          .toList();
  List<AgendaTask> _tasks(Json data) => (data['tasks'] as List? ?? [])
      .map((e) => AgendaTask.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}
