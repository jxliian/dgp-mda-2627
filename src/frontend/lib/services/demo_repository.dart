// Pautas de calidad: prioriza accesibilidad, responsive para tablets, evitar scroll y saltos,
// coherencia, reutilización, hardcodeo mínimo, ARASAAC compartido y revisión.
// Preguntar ante ambigüedades; no modificar backend sin petición expresa.
import 'dart:typed_data';
import '../models/domain.dart';
import '../models/student_login_settings.dart';
import '../models/validation.dart';
import 'api_client.dart';
import 'content_images.dart';
import 'repository.dart';

/// A separate, explicitly labelled sandbox. Never used as a network fallback.
class DemoRepository implements AutovidaRepository {
  DemoRepository() {
    _seed();
  }
  @override
  bool get isDemo => true;
  @override
  bool get supportsTaskContent => true;
  @override
  bool get supportsProfileRead => true;
  @override
  bool get canReadAgenda => true;
  @override
  bool get canReadPredefinedTasks => true;
  @override
  bool get canCreatePredefinedTasks => switch (_current?.role) {
    UserRole.parent || UserRole.staff => true,
    _ => false,
  };
  @override
  bool get canManagePredefinedTasks => canCreatePredefinedTasks;
  @override
  bool get canAddPredefinedTasks =>
      (_current?.role == UserRole.student &&
          (_current!.access.flag('task_mod') ||
              !_current!.access.flag('predefined_tasks'))) ||
      _current?.role == UserRole.parent ||
      _current?.role == UserRole.staff;
  @override
  bool get canReadPredefinedSteps => true;
  @override
  bool get canCreatePredefinedSteps =>
      _current?.role == UserRole.parent || _current?.role == UserRole.staff;
  @override
  bool get canManagePredefinedSteps => canCreatePredefinedSteps;
  @override
  bool get canAddPredefinedSteps =>
      _current?.role == UserRole.student &&
      (_current!.access.flag('task_mod') ||
          !_current!.access.flag('predefined_tasks'));
  @override
  bool get canTrackProgress => true;
  @override
  bool get canTimeTasks => true;
  @override
  bool get hasCompleteTaskSteps => true;
  @override
  bool canCreateTaskSteps(AgendaTask task) => mayAddTaskStep(task);
  @override
  bool canDeleteTaskSteps(AgendaTask task) => mayAddTaskStep(task);
  @override
  bool canEditTaskSteps(AgendaTask task) => mayEditTaskStep(task);
  @override
  bool canModifyTask(AgendaTask task) => mayModifyTask(task);
  @override
  bool canReorderTaskSteps(AgendaTask task) => mayReorderTaskSteps(task);
  @override
  bool get canBrowseDirectory => true;
  @override
  bool get canEnrollStudents => true;
  @override
  bool get canRemoveStaff => true;
  @override
  bool get canSetAvatarOf => true;
  @override
  bool get canSetOwnAvatar => true;
  @override
  bool get offline => false;
  @override
  int get pendingChanges => 0;
  @override
  Future<void> checkConnection() async {}
  @override
  Future<void> synchronize() async {}
  AppUser? _current;
  @override
  AppUser? get currentUser => _current;
  @override
  Future<StudentLoginSettings> studentLoginSettings(
    String studentUsername,
  ) async {
    final savedLength = _passwords[studentUsername]?.length;
    return StudentLoginSettings(
      imagePassword: _users[studentUsername]?.access.flag('img_pwd') ?? false,
      visibleImages:
          _users[studentUsername]?.access.number('npwd_imgs_visible') ??
          maxPictogramasVisiblesContrasena,
      passwordLength:
          savedLength != null && validStudentPasswordLength(savedLength)
          ? savedLength
          : maxContrasenaAlumno,
    );
  }

  @override
  Future<List<PasswordLoginImage>> passwordImages() async => const [];
  final Map<String, AppUser> _users = {};
  final Map<String, String> _passwords = {};
  final Map<String, Set<String>> _students = {};
  final Map<String, Set<String>> _staff = {};
  final Map<String, String?> _classBreakTimes = {
    'Aula de la autonomía': '11:00:00',
    'Aula de los descubrimientos': '11:15:00',
    'Taller de reprografía': null,
  };
  final Map<String, Set<String>> _parents = {};
  final Map<String, List<AgendaTask>> _tasks = {};
  final Map<String, Uint8List> _photos = {};
  int _nextTask = 100;
  int _nextStep = 1;
  final _stepRecords = <int, List<TaskStep>>{};

  final _predefinedTaskBank = <PredefinedTaskTemplate>[
    PredefinedTaskTemplate(
      id: 1,
      title: 'Preparar la mochila',
      duration: 10,
      category: 'Casa',
    ),
    PredefinedTaskTemplate(
      id: 2,
      title: 'Regar las plantas',
      duration: 15,
      category: 'Casa',
    ),
    PredefinedTaskTemplate(
      id: 3,
      title: 'Leer mi cuento',
      duration: 20,
      category: 'Tarde',
    ),
  ];
  final _predefinedStepBank = <PredefinedStepTemplate>[
    PredefinedStepTemplate(
      id: 1,
      title: 'Preparar los materiales',
      category: 'Organización',
    ),
    PredefinedStepTemplate(id: 2, title: 'Pedir ayuda', category: 'Apoyo'),
    PredefinedStepTemplate(
      id: 3,
      title: 'Guardar lo que he usado',
      category: 'Organización',
    ),
  ];

  void _seed() {
    for (final user in [
      AppUser(
        username: 'admin',
        fullName: 'Administración',
        role: UserRole.admin,
      ),
      AppUser(
        username: 'lucia',
        fullName: 'Lucía Martín',
        role: UserRole.staff,
      ),
      AppUser(
        username: 'familia',
        fullName: 'Elena García',
        role: UserRole.parent,
      ),
      for (final name in [
        'Pablo',
        'Ana',
        'Lucas',
        'Sofía',
        'Diego',
        'Alba',
        'Hugo',
        'María',
      ])
        AppUser(
          username: _slug(name),
          fullName: '$name García',
          role: UserRole.student,
        ),
    ]) {
      _users[user.username] = user;
      _passwords[user.username] = '1234';
    }
    _students.addAll({
      'Aula de la autonomía': {'pablo', 'ana', 'lucas', 'sofia'},
      'Aula de los descubrimientos': {'diego', 'alba', 'hugo', 'maria'},
      'Taller de reprografía': {},
    });
    for (final name in _students.keys) {
      _staff[name] = {'lucia'};
    }
    _parents['pablo'] = {'familia'};
    _parents['ana'] = {'familia'};
    final today = DateTime.now();
    for (final username
        in _users.values
            .where((u) => u.role == UserRole.student)
            .map((u) => u.username)) {
      // La Iteración 1 trata la tarea como una unidad: su descripción se
      // guarda como un único paso no obligatorio.
      _tasks[username] = [
        for (var day = -1; day < 7; day++) ...[
          _demoTask(
            title: 'Preparar la mochila',
            description:
                'Pon la mochila sobre la mesa.\nGuarda el cuaderno, el estuche y la botella de agua.\nCierra la cremallera.',
            date: today.add(Duration(days: day)),
            duration: 10,
            creator: 'lucia',
            startHour: '09:00:00',
          ),
          _demoTask(
            title: 'Regar las plantas',
            description:
                'Llena la regadera con agua.\nEcha un poco de agua en cada maceta.',
            date: today.add(Duration(days: day)),
            duration: 15,
            creator: 'lucia',
            startHour: '10:30:00',
          ),
          _demoTask(
            title: 'Leer mi cuento',
            description:
                'Elige un cuento que te guste. Busca un lugar tranquilo y lee.',
            date: today.add(Duration(days: day)),
            duration: 20,
            creator: 'familia',
            startHour: '17:00:00',
          ),
        ],
      ];
    }
  }

  AgendaTask _demoTask({
    required String title,
    required String description,
    required DateTime date,
    required int duration,
    required String creator,
    required String startHour,
  }) => AgendaTask(
    id: _nextTask++,
    title: title,
    date: date,
    duration: duration,
    creator: creator,
    creatorRole: _users[creator]?.role,
    startHour: startHour,
    steps: [
      TaskStep(
        id: 1,
        title: title,
        description: description,
        index: 0,
        duration: duration,
        required: false,
      ),
    ],
  );

  String _slug(String s) =>
      s.toLowerCase().replaceAll('í', 'i').replaceAll('á', 'a');
  void _signedIn() {
    if (_current == null) {
      throw const ApiException('Inicia sesión.', code: 1002);
    }
  }

  void _admin() {
    _signedIn();
    if (_current!.role != UserRole.admin) {
      throw const ApiException('Se requiere administrador.');
    }
  }

  void _canAccess(String student) {
    _signedIn();
    final u = _current!;
    final permitted = u.role == UserRole.student
        ? u.username == student
        : u.role == UserRole.parent
        ? (_parents[student]?.contains(u.username) ?? false)
        : u.role == UserRole.staff &&
              _students.entries.any(
                (e) =>
                    e.value.contains(student) &&
                    (_staff[e.key]?.contains(u.username) ?? false),
              );
    if (!permitted) throw const ApiException('No tienes acceso a este alumno.');
  }

  @override
  Future<AppUser> login(String username, String password, UserRole role) async {
    final user = _users[username];
    if (user == null || user.role != role || _passwords[username] != password) {
      throw const ApiException('Usuario o contraseña incorrectos', code: 1001);
    }
    return _current = user;
  }

  @override
  Future<void> logout() async {
    _current = null;
  }

  Classroom _classroom(String name) => Classroom(
    name: name,
    breakTime: _classBreakTimes[name],
    students: (_students[name] ?? {}).map((s) => _users[s]!).toList(),
    staff: (_staff[name] ?? {}).map((s) => _users[s]!).toList(),
  );
  @override
  Future<List<Classroom>> directory() async =>
      _students.keys.map(_classroom).toList();
  @override
  Future<AppUser> profile() async {
    _signedIn();
    return _users[_current!.username]!;
  }

  @override
  Future<List<AppUser>> users() async {
    _admin();
    return _users.values.toList();
  }

  @override
  Future<List<AppUser>> unassignedStudents() async {
    _signedIn();
    if (_current!.role != UserRole.admin && _current!.role != UserRole.staff) {
      throw const ApiException('No tienes permiso para consultar matrículas.');
    }
    final enrolled = _students.values.expand((students) => students).toSet();
    return _users.values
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
      isAdmin: _current?.role == UserRole.admin,
    );
    if (noticeError != null) throw ApiException(noticeError);
    final credentialError = studentCredentialChangesError(
      payload,
      previous: previous,
    );
    if (credentialError != null) throw ApiException(credentialError);

    _signedIn();
    final own = _current!.username == previous?.username;
    final associated =
        previous?.role == UserRole.student &&
        (_current!.role == UserRole.parent || _current!.role == UserRole.staff);
    if (associated) {
      _canAccess(previous!.username);
      if (payload.isEmpty ||
          payload.keys.any(
            (key) => !AccessSettings.defaults.containsKey(key),
          )) {
        throw const ApiException('Solo puedes modificar la accesibilidad.');
      }
    }
    if (_current!.role != UserRole.admin &&
        !associated &&
        (!own ||
            (_current!.role == UserRole.student &&
                !_current!.access.flag('profile_mod')))) {
      throw const ApiException('No tienes permiso para modificar este perfil.');
    }
    if (previous != null &&
        payload['role'] != null &&
        payload['role'] != previous.role.name) {
      throw const ApiException('El rol no se puede cambiar.');
    }
    if (payload.containsKey('password') &&
        (previous?.role.name ?? payload['role']) == 'student') {
      if (_current!.role != UserRole.admin) {
        throw const ApiException(
          'Solo administración puede cambiar la contraseña de un alumno.',
        );
      }
      final pwd = payload['password'];
      final error = pwd is String
          ? studentNumericPasswordError(pwd)
          : 'Escribe la contraseña.';
      if (error != null) throw ApiException(error);
    }
    if (payload.containsKey('stud_access_npwd_imgs_visible')) {
      final count = payload['stud_access_npwd_imgs_visible'];
      if ((previous?.role.name ?? payload['role']) != 'student' ||
          count is! int ||
          passwordImageCountError('$count') != null) {
        throw const ApiException(
          'Elige una cantidad de pictogramas entre 1 y 10.',
        );
      }
    }
    final data = {
      ...?(_users[previous?.username] ?? previous)?.toJson(),
      ...payload,
    };
    final user = AppUser.fromJson(data);
    if (user.username != previous?.username &&
        _users.containsKey(user.username)) {
      throw const ApiException('Ya existe un usuario con ese nombre.');
    }
    final oldName = previous?.username;
    if (oldName != null && oldName != user.username) {
      _users.remove(oldName);
      if (_photos.containsKey(oldName)) {
        _photos[user.username] = _photos.remove(oldName)!;
      }
      _passwords[user.username] = _passwords.remove(oldName)!;
      if (_tasks.containsKey(oldName)) {
        _tasks[user.username] = _tasks.remove(oldName)!;
      }
      if (_parents.containsKey(oldName)) {
        _parents[user.username] = _parents.remove(oldName)!;
      }
      for (final set in [
        ..._students.values,
        ..._staff.values,
        ..._parents.values,
      ]) {
        if (set.remove(oldName)) set.add(user.username);
      }
    }
    _users[user.username] = user;
    if (payload['password'] != null) {
      _passwords[user.username] = payload['password'] as String;
    }
    if (own) _current = user;
  }

  @override
  Future<void> deleteUser(AppUser user) async {
    _admin();
    if (user.role == UserRole.admin &&
        _users.values.where((u) => u.role == UserRole.admin).length == 1) {
      throw const ApiException('No se puede eliminar al último administrador.');
    }
    _users.remove(user.username);
    _passwords.remove(user.username);
    _tasks.remove(user.username);
    _parents.remove(user.username);
    _photos.remove(user.username);
    for (final set in [
      ..._students.values,
      ..._staff.values,
      ..._parents.values,
    ]) {
      set.remove(user.username);
    }
    if (_current?.username == user.username) _current = null;
  }

  @override
  Future<List<Classroom>> classes() async {
    _signedIn();
    return _students.keys
        .where(
          (n) =>
              _current!.role == UserRole.admin ||
              (_staff[n]?.contains(_current!.username) ?? false),
        )
        .map(_classroom)
        .toList();
  }

  @override
  Future<Classroom> classDetail(String name) async {
    if (!(await classes()).any((c) => c.name == name)) {
      throw const ApiException('No tienes acceso a esta aula.');
    }
    return _classroom(name);
  }

  @override
  Future<void> saveClass(String name, {String? previous}) async {
    _admin();
    if (name != previous && _students.containsKey(name)) {
      throw const ApiException('Ya existe un aula con ese nombre.');
    }
    _students[name] = previous == null ? {} : _students.remove(previous)!;
    _staff[name] = previous == null ? {} : _staff.remove(previous)!;
    _classBreakTimes[name] = previous == null
        ? null
        : _classBreakTimes.remove(previous);
  }

  @override
  Future<void> deleteClass(String name) async {
    _admin();
    _students.remove(name);
    _staff.remove(name);
    _classBreakTimes.remove(name);
    for (final tasks in _tasks.values) {
      tasks.removeWhere((t) => t.className == name);
    }
  }

  @override
  Future<void> addStaff(String classroom, String username) async {
    _admin();
    if (_users[username]?.role != UserRole.staff) {
      throw const ApiException('Personal no encontrado.');
    }
    _staff[classroom]!.add(username);
  }

  @override
  Future<void> removeStaff(String classroom, String username) async {
    _admin();
    _staff[classroom]!.remove(username);
  }

  @override
  Future<void> enroll(
    String classroom,
    String username, {
    bool remove = false,
  }) async {
    _signedIn();
    if (_current!.role == UserRole.staff && !remove) {
      throw const ApiException(
        'Solo administración puede añadir alumnos a un aula.',
      );
    }
    if (_current!.role != UserRole.admin &&
        (_current!.role != UserRole.staff ||
            !_staff[classroom]!.contains(_current!.username))) {
      throw const ApiException(
        'La matrícula corresponde al personal asignado al aula.',
      );
    }
    if (_users[username]?.role != UserRole.student) {
      throw const ApiException('Alumno no encontrado.');
    }
    if (remove) {
      _students[classroom]!.remove(username);
      _tasks[username]?.removeWhere((t) => t.className == classroom);
    } else {
      if (_students.entries.any(
        (e) => e.key != classroom && e.value.contains(username),
      )) {
        throw const ApiException('El alumno ya pertenece a otra aula.');
      }
      _students[classroom]!.add(username);
    }
  }

  @override
  Future<List<AppUser>> linkedStudents(
    AppUser user, {
    bool includeAccessibility = false,
  }) async {
    _signedIn();
    if (_current!.role != UserRole.admin &&
        user.username != _current!.username) {
      throw const ApiException('No tienes permiso.');
    }
    final names = user.role == UserRole.parent
        ? _parents.entries
              .where((e) => e.value.contains(user.username))
              .map((e) => e.key)
              .toSet()
        : _students.entries
              .where((e) => _staff[e.key]!.contains(user.username))
              .expand((e) => e.value)
              .toSet();
    return names.map((n) => _users[n]!).toList();
  }

  @override
  Future<List<AppUser>> parents(String student) async {
    _admin();
    return (_parents[student] ?? {}).map((n) => _users[n]!).toList();
  }

  @override
  Future<void> linkParent(
    String student,
    String parent, {
    bool remove = false,
  }) async {
    _admin();
    final set = _parents.putIfAbsent(student, () => {});
    if (remove) {
      set.remove(parent);
    } else {
      set.add(parent);
    }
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
    _canAccess(student);
    final tasks =
        filters.apply(
          (_tasks[student] ?? [])
              .where((t) => sameDay(t.date, date))
              .map(_withRecordedSteps)
              .toList(),
        )..sort(
          (a, b) => (a.startHour ?? '99:99').compareTo(b.startHour ?? '99:99'),
        );
    final classroom = _students.entries
        .where((entry) => entry.value.contains(student))
        .map((entry) => entry.key)
        .firstOrNull;
    return AgendaDay(
      tasks: tasks,
      className: classroom,
      breakTime: classroom == null ? null : _classBreakTimes[classroom],
    );
  }

  @override
  Future<List<AgendaTask>> classTasks(String name) async {
    await classDetail(name);
    return {
      for (final u in _students[name]!)
        for (final t in _tasks[u] ?? <AgendaTask>[])
          if (t.className == name)
            '${t.id}/${t.dateKey}': _withRecordedSteps(t),
    }.values.toList();
  }

  @override
  Future<List<PredefinedTaskTemplate>> predefinedTasks() async =>
      List.unmodifiable(_predefinedTaskBank);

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
    final id = 10000 + _predefinedTaskBank.length;
    final imageUrl = image == null ? null : '/demo/predefined-tasks/$id/image';
    if (image != null) _contentImages[imageUrl!] = image;
    _predefinedTaskBank.add(
      PredefinedTaskTemplate(
        id: id,
        title: title.trim(),
        duration: duration,
        startHour: startHour,
        category: category?.trim(),
        pictogramId: pictogramId,
        imageUrl: imageUrl,
        imageAlt: imageAltText?.trim().isNotEmpty == true
            ? imageAltText!.trim()
            : title.trim(),
      ),
    );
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
    final index = _predefinedTaskBank.indexWhere(
      (item) => item.id == previous.id,
    );
    if (index < 0)
      throw const ApiException('La tarea ya no está en el banco.', status: 404);
    final key = '/demo/predefined-tasks/${previous.id}/image';
    final hasImage = useImage && (image != null || previous.imageUrl != null);
    if (image != null) {
      _contentImages[key] = image;
      ContentImages.compartido.olvidarUna(key);
    } else if (!hasImage) {
      _contentImages.remove(key);
      ContentImages.compartido.olvidarUna(key);
    }
    _predefinedTaskBank[index] = PredefinedTaskTemplate(
      id: previous.id,
      title: title.trim(),
      duration: duration,
      startHour: startHour ?? previous.startHour,
      category: category?.trim(),
      pictogramId: useImage ? null : pictogramId,
      imageUrl: hasImage ? key : null,
      imageAlt: hasImage
          ? (imageAltText?.trim().isNotEmpty == true
                ? imageAltText!.trim()
                : title.trim())
          : null,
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
    _predefinedTaskBank.removeWhere((item) => item.id == template.id);
    final imagePath = '/demo/predefined-tasks/${template.id}/image';
    _contentImages.remove(imagePath);
    ContentImages.compartido.olvidarUna(imagePath);
  }

  @override
  Future<AgendaTask> addPredefinedTask(
    String student,
    PredefinedTaskTemplate template,
    DateTime date, {
    required String startHour,
  }) async {
    _canAccess(student);
    final propio =
        _current!.role == UserRole.student && _current!.username == student;
    if (propio &&
        !_current!.access.flag('task_mod') &&
        _current!.access.flag('predefined_tasks')) {
      throw const ApiException(
        'No tienes permiso para añadir tareas del banco a tu agenda.',
        status: 403,
      );
    }
    if (!propio &&
        _current!.role != UserRole.parent &&
        _current!.role != UserRole.staff) {
      throw const ApiException(
        'No puedes añadir una tarea del banco a esta agenda.',
        status: 403,
      );
    }
    final creatorRole = propio ? UserRole.student : _current!.role;
    final error = scheduleError(creatorRole, startHour, template.duration);
    if (error != null) throw ApiException(error);
    final task = AgendaTask(
      id: _nextTask++,
      title: template.title,
      date: date,
      duration: template.duration,
      creator: _current!.username,
      creatorRole: creatorRole,
      startHour: startHour,
      pictogramId: template.pictogramId,
      imageUrl: template.imageUrl,
      imageAlt: template.imageAlt,
    );
    _tasks.putIfAbsent(student, () => []).add(task);
    return task;
  }

  @override
  Future<List<PredefinedStepTemplate>> predefinedSteps() async =>
      List.unmodifiable(_predefinedStepBank);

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
    final id = 10000 + _predefinedStepBank.length;
    final imageUrl = image == null ? null : '/demo/predefined-steps/$id/image';
    if (image != null) _contentImages[imageUrl!] = image;
    _predefinedStepBank.add(
      PredefinedStepTemplate(
        id: id,
        title: description.trim(),
        category: category?.trim(),
        pictogramId: pictogramId,
        imageUrl: imageUrl,
        imageAlt: imageAltText?.trim().isNotEmpty == true
            ? imageAltText!.trim()
            : description.trim(),
      ),
    );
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
    final index = _predefinedStepBank.indexWhere(
      (item) => item.id == previous.id,
    );
    if (index < 0)
      throw const ApiException('El paso ya no está en el banco.', status: 404);
    final key = '/demo/predefined-steps/${previous.id}/image';
    final hasImage = useImage && (image != null || previous.imageUrl != null);
    if (image != null) {
      _contentImages[key] = image;
      ContentImages.compartido.olvidarUna(key);
    } else if (!hasImage) {
      _contentImages.remove(key);
      ContentImages.compartido.olvidarUna(key);
    }
    _predefinedStepBank[index] = PredefinedStepTemplate(
      id: previous.id,
      title: description.trim(),
      category: category?.trim(),
      pictogramId: useImage ? null : pictogramId,
      imageUrl: hasImage ? key : null,
      imageAlt: hasImage
          ? (imageAltText?.trim().isNotEmpty == true
                ? imageAltText!.trim()
                : description.trim())
          : null,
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
    _predefinedStepBank.removeWhere((item) => item.id == template.id);
    final imagePath = '/demo/predefined-steps/${template.id}/image';
    _contentImages.remove(imagePath);
    ContentImages.compartido.olvidarUna(imagePath);
  }

  @override
  Future<AgendaTask> addPredefinedStep(
    String student,
    AgendaTask task,
    PredefinedStepTemplate step,
  ) async {
    _canAccess(student);
    if (_current!.role != UserRole.student || _current!.username != student) {
      throw const ApiException(
        'Solo puedes añadir pasos a tu propia agenda.',
        status: 403,
      );
    }
    if (!_current!.access.flag('task_mod') &&
        _current!.access.flag('predefined_tasks')) {
      throw const ApiException(
        'No tienes permiso para añadir pasos del banco a tus tareas.',
        status: 403,
      );
    }
    final stored = (_tasks[student] ?? const <AgendaTask>[])
        .where((item) => item.id == task.id && sameDay(item.date, task.date))
        .firstOrNull;
    if (stored == null) {
      throw const ApiException('Tarea no encontrada.', status: 404);
    }
    final rows = _stepRecords.putIfAbsent(task.id, () => []);
    rows.add(
      TaskStep(
        id: _nextStep++,
        title: step.title,
        description: step.title,
        index: rows.length,
        pictogramId: step.pictogramId,
        imageUrl: step.imageUrl,
        imageAlt: step.imageAlt,
      ),
    );
    return taskWithSteps(stored, student: student);
  }

  @override
  Future<AgendaTask> saveTask(
    String student,
    TaskDraft draft, {
    AgendaTask? previous,
    String? classroom,
  }) async {
    _signedIn();
    final error = scheduleError(
      _current!.role,
      draft.startHour,
      draft.duration,
    );
    if (error != null) throw ApiException(error);
    if (_current!.role == UserRole.student &&
        !_current!.access.flag('task_mod')) {
      throw const ApiException('No tienes permiso para modificar tus tareas.');
    }
    if (previous != null &&
        _current!.role == UserRole.student &&
        previous.creator != _current!.username) {
      throw const ApiException('Solo puedes modificar tus propias tareas.');
    }
    if (previous != null && _current!.role == UserRole.staff) {
      if (classroom == null && previous.className != null) {
        throw const ApiException(
          'Las tareas de aula se modifican desde la gestión del aula.',
        );
      }
      if (classroom == null && previous.creator != _current!.username) {
        throw const ApiException(
          'El personal solo puede modificar las tareas que él mismo ha asignado.',
        );
      }
      if (classroom != null && previous.className != classroom) {
        throw const ApiException('La tarea no pertenece a esta aula.');
      }
    }
    if (previous != null && _current!.role == UserRole.parent) {
      if (_users[previous.creator]?.role == UserRole.staff ||
          previous.className != null) {
        throw const ApiException(
          'Un tutor no puede modificar una tarea creada por el personal del centro.',
        );
      }
      final previousError = scheduleError(
        UserRole.parent,
        previous.startHour,
        previous.duration,
      );
      if (previousError != null) throw ApiException(previousError);
    }
    if (previous != null && classroom == null && !mayModifyTask(previous)) {
      throw const ApiException(
        'No tienes permiso para modificar esta tarea.',
        status: 403,
      );
    }
    final targets = classroom == null
        ? [student]
        : _students[classroom]!.toList();
    if (targets.isEmpty) {
      throw const ApiException(
        'El aula debe tener alumnos para asignar tareas.',
      );
    }
    for (final target in targets) {
      _canAccess(target);
    }
    // La imagen se consulta en la tarea guardada, no en la que llega: quien
    // edita pudo cargar la tarea antes de que se le pusiera la foto, y el
    // servidor no la pierde por eso ---su UPDATE no toca esas columnas---.
    final guardadaAntes = previous == null
        ? null
        : _tasks.values
              .expand((lista) => lista)
              .where((t) => t.id == previous.id)
              .firstOrNull;
    final task = AgendaTask(
      id: previous?.id ?? _nextTask++,
      title: draft.title,
      date: draft.date,
      duration: draft.duration,
      creator: previous?.creator ?? _current!.username,
      creatorRole: previous?.creatorRole ?? _current!.role,
      startHour: draft.startHour,
      finished: previous != null && sameDay(previous.date, draft.date)
          ? previous.finished
          : false,
      alternativeId: draft.alternativeId,
      className: classroom,
      steps: previous?.steps ?? draft.steps,
      imageUrl: guardadaAntes?.imageUrl ?? previous?.imageUrl,
      imageAlt: guardadaAntes?.imageAlt ?? previous?.imageAlt,
      pictogramId: draft.pictogramId,
    );
    for (final username in targets) {
      final tasks = _tasks.putIfAbsent(username, () => []);
      if (previous != null) {
        tasks.removeWhere(
          (t) => t.id == previous.id && sameDay(t.date, previous.date),
        );
      }
      tasks.add(
        previous == null
            ? task.withProgress(
                task.steps.map((s) => s.complete(false)).toList(),
              )
            : task,
      );
    }
    return task;
  }

  @override
  Future<void> deleteTask(
    String student,
    AgendaTask task, {
    String? classroom,
  }) async {
    _canAccess(student);
    final user = _current!;
    if (user.role == UserRole.student &&
        (task.creator != user.username || !user.access.flag('task_mod'))) {
      throw const ApiException(
        'Solo puedes eliminar tus propias tareas si tienes permiso.',
      );
    }
    if (classroom != null) {
      for (final list in _tasks.values) {
        list.removeWhere((t) => t.id == task.id && t.className == classroom);
      }
    } else {
      _tasks[student]?.removeWhere(
        (t) => t.id == task.id && sameDay(t.date, task.date),
      );
    }
    // Si la tarea ya no está en ninguna agenda, su imagen y las de sus pasos
    // se van con ella: en el servidor desaparecen al borrarse la fila.
    final sigue = _tasks.values.any(
      (lista) => lista.any((t) => t.id == task.id),
    );
    if (!sigue) _olvidarImagenesDe(task.id);
  }

  /// Retira de la memoria la imagen de una tarea y las de todos sus pasos.
  void _olvidarImagenesDe(int taskId) {
    _contentImages.removeWhere(
      (url, _) => url.startsWith('/student-tasks/$taskId/'),
    );
  }

  /// Mezcla la estructura de los pasos, que es común a la tarea, con el
  /// progreso de cada paso, que es de cada alumno y de cada día.
  AgendaTask _withRecordedSteps(AgendaTask task) {
    final registros = _stepRecords[task.id];
    if (registros == null) return task;
    final hechos = {for (final step in task.steps) step.id: step.finished};
    return AgendaTask.fromJson({
      ...task.toJson(),
      'steps': [
        for (final step in registros)
          {...step.toJson(), 'step_finished': hechos[step.id] ?? step.finished},
      ],
    });
  }

  @override
  Future<AgendaTask> taskWithSteps(AgendaTask task, {String? student}) async {
    _signedIn();
    final List<AgendaTask> tasks;
    if (task.className != null &&
        student == null &&
        _current!.role == UserRole.staff) {
      tasks = await classTasks(task.className!);
    } else {
      final target =
          student ??
          (_current!.role == UserRole.student ? _current!.username : null);
      if (target == null) {
        throw const ApiException('Selecciona el alumno.', status: 422);
      }
      _canAccess(target);
      tasks = _tasks[target] ?? [];
    }
    final stored = tasks
        .where((t) => t.id == task.id && sameDay(t.date, task.date))
        .firstOrNull;
    if (stored == null) {
      throw const ApiException('Tarea no encontrada.', status: 404);
    }
    return AgendaTask.fromJson({
      ...stored.toJson(),
      'steps': [
        for (final step in _stepRecords[stored.id] ?? <TaskStep>[])
          step.toJson(),
      ],
    });
  }

  @override
  Future<List<TaskStep>> taskSteps(AgendaTask task, {String? student}) async =>
      (await taskWithSteps(task, student: student)).steps;

  AgendaTask _stepTask(
    AgendaTask task, {
    bool reorder = false,
    bool edit = false,
  }) {
    _signedIn();
    final candidates = _tasks.entries
        .where(
          (entry) => entry.value.any(
            (t) => t.id == task.id && t.className == task.className,
          ),
        )
        .toList();
    if (candidates.isEmpty) {
      throw const ApiException('Tarea no encontrada.', status: 404);
    }
    final stored = candidates.first.value.firstWhere(
      (t) => t.id == task.id && t.className == task.className,
    );
    if (!(reorder
        ? mayReorderTaskSteps(stored)
        : edit
        ? mayEditTaskStep(stored)
        : mayAddTaskStep(stored))) {
      throw const ApiException(
        'No tienes permiso para gestionar los pasos o su horario no lo permite.',
        status: 403,
      );
    }
    if (stored.className != null) {
      if (!(_staff[stored.className]?.contains(_current!.username) ?? false)) {
        throw const ApiException('No tienes acceso a esta clase.', status: 403);
      }
    } else {
      final related = candidates.any((entry) {
        try {
          _canAccess(entry.key);
          return true;
        } on ApiException {
          return false;
        }
      });
      if (!related) {
        throw const ApiException('Tarea no encontrada.', status: 404);
      }
    }
    return stored;
  }

  void _indexSteps(int taskId) {
    final list = _stepRecords[taskId] ?? [];
    _stepRecords[taskId] = [
      for (var i = 0; i < list.length; i++) list[i].atIndex(i),
    ];
  }

  @override
  Future<TaskStep> createTaskStep(
    AgendaTask task,
    String description, {
    int? pictogramId,
  }) async {
    final text = description.trim();
    if (stepDescriptionError(text) != null) {
      throw const ApiException('Escribe la descripción del paso.', status: 422);
    }
    final stored = _stepTask(task);
    _indexSteps(stored.id);
    final list = _stepRecords[stored.id]!;
    final step = TaskStep.fromJson({
      'step_id': _nextStep++,
      'step_description': text,
      'step_pictogram_id': pictogramId,
      'step_finished': false,
      'step_index': list.length,
      'generic_task_id_fk': stored.id,
    });
    list.add(step);
    return step;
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
    final stored = _stepTask(task, edit: true);
    final list = List<TaskStep>.of(_stepRecords[stored.id] ?? []);
    final old = list.indexWhere((s) => s.id == stepId);
    if (old < 0) throw const ApiException('Paso no encontrado.', status: 404);
    final updated = TaskStep.fromJson({
      ...list[old].toJson(),
      'step_description': ?text,
      if (tocaElPictograma) 'step_pictogram_id': pictogramId,
    });
    list.removeAt(old);
    list.insert(index == null ? old : index.clamp(0, list.length), updated);
    _stepRecords[stored.id] = list;
    _indexSteps(stored.id);
    return _stepRecords[stored.id]!.firstWhere((s) => s.id == stepId);
  }

  @override
  Future<void> deleteTaskStep(AgendaTask task, int stepId) async {
    final stored = _stepTask(task);
    final list = _stepRecords[stored.id] ?? [];
    if (!list.any((s) => s.id == stepId)) {
      throw const ApiException('Paso no encontrado.', status: 404);
    }
    list.removeWhere((s) => s.id == stepId);
    // La imagen del paso se va con él, como en el servidor.
    _contentImages.remove(_urlDePaso(stored.id, stepId));
    _indexSteps(stored.id);
  }

  @override
  Future<List<TaskStep>> reorderTaskSteps(
    AgendaTask task,
    List<int> stepIds,
  ) async {
    final stored = _stepTask(task, reorder: true);
    final byId = {
      for (final step in _stepRecords[stored.id] ?? <TaskStep>[]) step.id: step,
    };
    if (stepIds.any((id) => id <= 0) ||
        stepIds.toSet().length != stepIds.length ||
        byId.length != stepIds.length ||
        !byId.keys.toSet().containsAll(stepIds)) {
      throw const ApiException(
        'Incluye una vez todos los pasos de la tarea.',
        status: 422,
      );
    }
    _stepRecords[stored.id] = [
      for (var i = 0; i < stepIds.length; i++) byId[stepIds[i]]!.atIndex(i),
    ];
    return List.of(_stepRecords[stored.id]!);
  }

  @override
  Future<void> setAlternative(int taskId, int? alternativeId) async {
    throw const FeatureUnavailable(
      'El catálogo de tareas alternativas de demostración',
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
    _canAccess(student);
    if (_current!.role != UserRole.student) {
      throw const ApiException('El alumno registra su progreso.');
    }
    final list = _tasks[student]!;
    final index = list.indexWhere(
      (t) => t.id == task.id && sameDay(t.date, task.date),
    );
    final stored = _withRecordedSteps(list[index]);
    final steps = stored.steps
        .map((s) => s.id == stepId ? s.complete(finished ?? true) : s)
        .toList();

    // Completar: el servidor solo lo acepta con todos los pasos cumplidos.
    if (complete) {
      if (steps.any((s) => !s.finished)) {
        throw const ApiException(
          'No se puede completar la tarea hasta haber completado todos sus '
          'pasos.',
        );
      }
      final completada = list[index] = stored.withProgress(steps, done: true);
      // Si quedaba un traslado al día siguiente desde este día, se retira.
      list.removeWhere(
        (t) =>
            t.id == stored.id &&
            t.carriedFromDate != null &&
            sameDay(t.carriedFromDate!, stored.date),
      );
      return completada;
    }

    // Un paso suelto llega con `complete: false`: solo cambia el paso.
    if (stepId != null) return list[index] = stored.withProgress(steps);

    // No completada: se repite al día siguiente, sin duplicar el traslado.
    final manana = stored.date.add(const Duration(days: 1));
    final trasladada = list[index] = stored.withProgress(
      steps,
      done: false,
      movedTo: manana,
    );
    if (!list.any((t) => t.id == stored.id && sameDay(t.date, manana))) {
      list.add(stored.carriedTo(manana));
    }
    return trasladada;
  }

  @override
  Future<TaskRun> resumeTask(String student, AgendaTask task) async {
    final stored = _paraElReloj(student, task);
    if (stored.finished || stored.notCompleted) {
      throw const ApiException('Esta tarea ya está cerrada por hoy.');
    }
    if (stored.status == TaskStatus.inProgress) {
      throw const ApiException('Esta tarea ya está en marcha.');
    }
    final enMarcha = stored.copyWithTimer(
      status: TaskStatus.inProgress,
      remainingSeconds: stored.remainingSeconds ?? stored.duration * 60,
      startedAt: DateTime.now(),
    );
    _guardarReloj(student, enMarcha);
    final actual = enMarcha.pendingSteps.isEmpty
        ? (enMarcha.steps.isEmpty ? null : enMarcha.steps.first)
        : enMarcha.pendingSteps.first;
    return TaskRun(task: enMarcha, currentStepId: actual?.id);
  }

  @override
  Future<AgendaTask> pauseTask(String student, AgendaTask task) async {
    final stored = _paraElReloj(student, task);
    if (stored.status != TaskStatus.inProgress) {
      throw const ApiException('Esta tarea no está en marcha.');
    }
    final consumido = stored.startedAt == null
        ? 0
        : DateTime.now().difference(stored.startedAt!).inSeconds;
    final quedan =
        ((stored.remainingSeconds ?? stored.duration * 60) - consumido).clamp(
          0,
          stored.duration * 60,
        );
    final pausada = stored.copyWithTimer(
      status: TaskStatus.paused,
      remainingSeconds: quedan,
    );
    _guardarReloj(student, pausada);
    return pausada;
  }

  AgendaTask _paraElReloj(String student, AgendaTask task) {
    _canAccess(student);
    if (_current!.role != UserRole.student) {
      throw const ApiException('El alumno maneja su propio temporizador.');
    }
    final list = _tasks[student]!;
    final index = list.indexWhere(
      (t) => t.id == task.id && sameDay(t.date, task.date),
    );
    return _withRecordedSteps(list[index]);
  }

  void _guardarReloj(String student, AgendaTask task) {
    final list = _tasks[student]!;
    final index = list.indexWhere(
      (t) => t.id == task.id && sameDay(t.date, task.date),
    );
    list[index] = task;
  }

  /// Imágenes de apoyo visual guardadas, por la dirección con la que se
  /// sirven. El servidor guarda los bytes en la base de datos y los entrega
  /// en un endpoint aparte; aquí se imita eso mismo.
  final Map<String, Uint8List> _contentImages = {};

  static String _urlDeTarea(int taskId) => '/student-tasks/$taskId/image';

  static String _urlDePaso(int taskId, int stepId) =>
      '/student-tasks/$taskId/steps/$stepId/image';

  /// El mismo texto alternativo que generaría el servidor cuando no se
  /// manda ninguno: nunca queda vacío.
  static String _textoAlternativo(String? dado, String prefijo, String fuente) {
    final limpio = dado?.trim() ?? '';
    if (limpio.isNotEmpty) return limpio;
    final base = fuente.trim();
    return base.isEmpty
        ? prefijo
        : '$prefijo: ${base.length > 200 ? base.substring(0, 200) : base}';
  }

  void _reemplazarTarea(AgendaTask nueva) {
    for (final lista in _tasks.values) {
      for (var i = 0; i < lista.length; i++) {
        if (lista[i].id == nueva.id && lista[i].className == nueva.className) {
          lista[i] = nueva;
        }
      }
    }
  }

  @override
  Future<Uint8List?> contentImage(String url) async => _contentImages[url];

  @override
  Future<String> setTaskImage(
    AgendaTask task,
    Uint8List image,
    String filename, {
    String? altText,
  }) async {
    final stored = _stepTask(task, edit: true);
    final url = _urlDeTarea(stored.id);
    final alt = _textoAlternativo(altText, 'Imagen de la tarea', stored.title);
    _contentImages[url] = image;
    _reemplazarTarea(
      AgendaTask.fromJson({
        ...stored.toJson(),
        'image_url': url,
        'task_image_alt_text': alt,
      }),
    );
    return alt;
  }

  @override
  Future<void> removeTaskImage(AgendaTask task) async {
    final stored = _stepTask(task, edit: true);
    _contentImages.remove(_urlDeTarea(stored.id));
    final datos = stored.toJson()
      ..remove('image_url')
      ..remove('task_image_alt_text')
      ..remove('task_image');
    _reemplazarTarea(AgendaTask.fromJson(datos));
  }

  @override
  Future<TaskStep> setTaskStepImage(
    AgendaTask task,
    int stepId,
    Uint8List image,
    String filename, {
    String? altText,
  }) async {
    final paso = _pasoGuardado(task, stepId);
    final url = _urlDePaso(paso.$1.id, stepId);
    final alt = _textoAlternativo(
      altText,
      'Imagen del paso',
      paso.$2.description,
    );
    _contentImages[url] = image;
    return _guardarPaso(paso.$1.id, stepId, {
      'image_url': url,
      'step_image_alt_text': alt,
    });
  }

  @override
  Future<TaskStep> removeTaskStepImage(AgendaTask task, int stepId) async {
    final paso = _pasoGuardado(task, stepId);
    _contentImages.remove(_urlDePaso(paso.$1.id, stepId));
    return _guardarPaso(paso.$1.id, stepId, const {}, retirar: true);
  }

  /// La tarea guardada y su paso, comprobando permisos como el servidor.
  (AgendaTask, TaskStep) _pasoGuardado(AgendaTask task, int stepId) {
    if (stepId <= 0) throw const ApiException('Paso no válido.', status: 422);
    final stored = _stepTask(task, edit: true);
    final paso = (_stepRecords[stored.id] ?? <TaskStep>[]).where(
      (s) => s.id == stepId,
    );
    if (paso.isEmpty) {
      throw const ApiException('Paso no encontrado.', status: 404);
    }
    return (stored, paso.first);
  }

  /// Reescribe un paso sin tocar su posición: quitar la imagen no lo mueve.
  TaskStep _guardarPaso(
    int taskId,
    int stepId,
    Json cambios, {
    bool retirar = false,
  }) {
    final lista = List<TaskStep>.of(_stepRecords[taskId] ?? []);
    final donde = lista.indexWhere((s) => s.id == stepId);
    final datos = lista[donde].toJson()..addAll(cambios);
    if (retirar) {
      datos
        ..remove('image_url')
        ..remove('step_image_alt_text')
        ..remove('step_image');
    }
    lista[donde] = TaskStep.fromJson(datos);
    _stepRecords[taskId] = lista;
    return lista[donde];
  }

  @override
  Future<Uint8List?> avatar(AppUser user) async => _photos[user.username];
  @override
  Future<void> uploadAvatarOf(
    AppUser user,
    Uint8List image,
    String filename,
  ) async {
    _admin();
    _photos[user.username] = image;
  }

  @override
  Future<void> uploadAvatar(Uint8List image, String filename) async {
    _signedIn();
    if (_current!.role == UserRole.student &&
        !_current!.access.flag('profile_mod')) {
      throw const ApiException('No puedes cambiar tu foto.');
    }
    if (image.length > 5 * 1024 * 1024) {
      throw const ApiException('La imagen no puede superar los 5 MB.');
    }
    _photos[_current!.username] = image;
  }

  @override
  void close() {}
}
