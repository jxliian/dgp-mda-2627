import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../models/domain.dart';
import '../models/validation.dart';
import '../services/api_client.dart';
import '../services/arasaac.dart';
import '../services/demo_repository.dart';
import '../services/profile_photos.dart';
import '../services/repository.dart';

class AppState extends ChangeNotifier {
  AppState({AutovidaRepository? repository, ArasaacCatalog? catalog}) {
    this.repository = repository ?? _live();
    this.catalog = catalog ?? ArasaacCatalog();
    if (repository != null) user = repository.currentUser;
    _syncTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (user != null && this.repository.pendingChanges > 0) {
        try {
          await synchronize();
        } on Object {
          /* Retry idempotent progress when the connection returns. */
        }
      }
    });
  }
  late AutovidaRepository repository;

  /// Catálogo de pictogramas de ARASAAC. Vive aquí, y no dentro del
  /// repositorio, porque no es el servidor de AUTOVIDA: es otra fuente.
  late ArasaacCatalog catalog;
  AppUser? user;
  /// Rol de la última sesión adulta cerrada; permite volver a su login.
  UserRole? _rolTrasSalir;
  UserRole? get roleAfterLogout => _rolTrasSalir;
  String serverUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  int sessionVersion = 0;
  int avatarVersion = 0;
  int classroomVersion = 0;
  Timer? _syncTimer;
  bool get demo => repository.isDemo;
  bool get student => user?.role == UserRole.student;
  bool get canEditOwnSettings =>
      user != null && (!student || access.flag('profile_mod'));
  AccessSettings get access => user?.access ?? AccessSettings();

  /// Número de imágenes visibles, entre 1 y el máximo del catálogo.
  /// Preferencia local: no forma parte del contrato de accesibilidad de la API.
  final Map<String, int> _passwordImagePageSizes = {};

  String _passwordImagesKey(String username) {
    final repo = repository;
    final server = demo
        ? 'demo'
        : repo is LiveRepository
        ? repo.api.baseUri.toString()
        : serverUrl;
    return 'autovida.password_images/${jsonEncode([server, username])}';
  }

  Future<int> passwordImagePageSize(String username) async {
    final key = _passwordImagesKey(username);
    if (_passwordImagePageSizes.containsKey(key)) {
      return _passwordImagePageSizes[key]!;
    }
    if (demo) return maxPictogramasVisiblesContrasena;
    try {
      final saved = (await SharedPreferences.getInstance()).getInt(key);
      // El antiguo valor cero («Todos») y las preferencias inválidas
      // recuperan la cantidad máxima sin alterar el catálogo.
      return saved != null && passwordImageCountError('$saved') == null
          ? saved
          : maxPictogramasVisiblesContrasena;
    } on Object {
      return maxPictogramasVisiblesContrasena;
    }
  }

  Future<void> savePasswordImagePageSize(String username, int size) async {
    final own = student && user?.username == username && canEditOwnSettings;
    if (!own && user?.role != UserRole.admin) {
      throw const ApiException('No tienes permiso para cambiar este ajuste.');
    }
    final validationError = passwordImageCountError('$size');
    if (validationError != null) {
      throw ApiException(validationError);
    }
    final key = _passwordImagesKey(username);
    if (!demo) {
      try {
        final saved = await (await SharedPreferences.getInstance()).setInt(
          key,
          size,
        );
        if (!saved) throw StateError('No se pudo guardar la preferencia.');
      } on Object {
        throw const ApiException(
          'No se pudo guardar el ajuste en este dispositivo. Inténtalo de nuevo.',
        );
      }
    }
    _passwordImagePageSizes[key] = size;
  }

  final Map<String, int> _taskSteps = {};
  final Map<String, Json> _taskTimers = {};
  String _taskStepKey(AgendaTask task) {
    final repo = repository;
    final server = repo is LiveRepository
        ? repo.api.baseUri.toString()
        : 'demo';
    return 'autovida.task_step/$server/${user?.username}/${task.dateKey}/${task.id}';
  }

  /// El contrato no guarda el paso abierto: se recuerda en este dispositivo.
  Future<int?> savedTaskStep(AgendaTask task) async {
    final key = _taskStepKey(task);
    if (_taskSteps.containsKey(key) || repository is DemoRepository) {
      return _taskSteps[key];
    }
    try {
      return (await SharedPreferences.getInstance()).getInt(key);
    } on Object {
      return null;
    }
  }

  Future<void> saveTaskStep(AgendaTask task, int stepId) async {
    final key = _taskStepKey(task);
    _taskSteps[key] = stepId;
    if (repository is DemoRepository) return;
    try {
      await (await SharedPreferences.getInstance()).setInt(key, stepId);
    } on Object {
      // Conserva el paso en la sesión si no hay almacenamiento disponible.
    }
  }

  /// Estado local del reloj. No escribe progreso ni modifica horarios en la API.
  Future<AgendaTask> savedTaskTimer(AgendaTask task) async {
    final key = _taskStepKey(task).replaceFirst('task_step/', 'task_timer/');
    var saved = _taskTimers[key];
    if (saved == null && repository is! DemoRepository) {
      try {
        final value = (await SharedPreferences.getInstance()).getString(key);
        if (value != null) {
          saved = Map<String, dynamic>.from(jsonDecode(value) as Map);
        }
      } on Object {
        // Sin almacenamiento se conserva el estado recibido de la tarea.
      }
    }
    try {
      return AgendaTask.fromJson({...task.toJson(), ...?saved});
    } on Object {
      return task;
    }
  }

  Future<AgendaTask> saveTaskTimer(
    AgendaTask task, {
    required bool running,
    required int remainingSeconds,
  }) async {
    final key = _taskStepKey(task).replaceFirst('task_step/', 'task_timer/');
    final saved = <String, dynamic>{
      'task_status': running ? 'in_progress' : 'paused',
      'task_remaining_seconds': remainingSeconds,
      'task_started_at': running
          ? DateTime.now().toUtc().toIso8601String()
          : null,
    };
    _taskTimers[key] = saved;
    if (repository is! DemoRepository) {
      try {
        await (await SharedPreferences.getInstance()).setString(
          key,
          jsonEncode(saved),
        );
      } on Object {
        // El reloj sigue funcionando en esta sesión si no se puede persistir.
      }
    }
    return AgendaTask.fromJson({...task.toJson(), ...saved});
  }

  /// Ajustes de visualización del profesorado, las familias y administración.
  ///
  /// El servidor solo guarda los del alumnado, así que estos viven en el
  /// propio dispositivo. Arrancan en el tamaño de letra de base para que nada
  /// cambie de aspecto hasta que alguien lo pida.
  AccessSettings adultAccess = AccessSettings({'stud_access_fontsize': 16});

  /// Los que se aplican a la sesión actual, sea de quien sea.
  AccessSettings get display => student ? access : adultAccess;

  static const _claveAjustesDeAdulto = 'autovida.adult_access';

  /// Carga los ajustes del dispositivo. Si no hay almacenamiento disponible
  /// ---por ejemplo en las pruebas--- se sigue con los de base.
  Future<void> loadAdultAccess() async {
    try {
      final almacen = await SharedPreferences.getInstance();
      final guardado = almacen.getString(_claveAjustesDeAdulto);
      if (guardado == null) return;
      adultAccess = AccessSettings(
        Map<String, dynamic>.from(jsonDecode(guardado) as Map),
      );
      notifyListeners();
    } on Object {
      /* Sin almacenamiento se usan los ajustes de base. */
    }
  }

  Future<void> saveAdultAccess() async {
    notifyListeners();
    try {
      final almacen = await SharedPreferences.getInstance();
      await almacen.setString(
        _claveAjustesDeAdulto,
        jsonEncode(adultAccess.toJson()),
      );
    } on Object {
      /* Los ajustes siguen aplicados en esta sesión aunque no se guarden. */
    }
  }

  LiveRepository _live() {
    final client = ApiClient(serverUrl);
    client.onSessionExpired = expire;
    return LiveRepository(client);
  }

  void expire() {
    user = null;
    sessionVersion++;
    notifyListeners();
  }

  void setDemo(bool value) {
    _passwordImagePageSizes.clear();
    _taskSteps.clear();
    _taskTimers.clear();
    repository.close();
    user = null;
    _rolTrasSalir = null;
    repository = value ? DemoRepository() : _live();
    avatarVersion++;
    sessionVersion++;
    notifyListeners();
  }

  void setServer(String url) {
    serverUrl = url;
    repository.close();
    repository = _live();
    avatarVersion++;
    user = null;
    _rolTrasSalir = null;
    sessionVersion++;
    notifyListeners();
  }

  Future<void> login(String username, String password, UserRole role) async {
    user = await repository.login(username, password, role);
    _rolTrasSalir = null;
    avatarVersion++;
    notifyListeners();
  }

  Future<void> logout() async {
    final rolDeLaSesion = user?.role;
    try {
      await repository.logout();
    } finally {
      if (repository.currentUser == null) {
        user = null;
        _rolTrasSalir = switch (rolDeLaSesion) {
          UserRole.staff || UserRole.parent || UserRole.admin => rolDeLaSesion,
          _ => null,
        };
        sessionVersion++;
        notifyListeners();
      }
    }
  }

  Future<void> refreshProfile() async {
    user = repository.supportsProfileRead
        ? await repository.profile()
        : repository.currentUser;
    notifyListeners();
  }

  /// Confirmación de que algo se ha guardado.
  ///
  /// En vez de un aviso que se queda en la pantalla y empuja el contenido
  /// hacia abajo, se enciende un momento junto a la foto de la barra y se
  /// apaga solo. Lo que ha fallado sí se queda: un error hay que leerlo.
  String? _confirmacion;
  Timer? _relojDeConfirmacion;
  String? get confirmation => _confirmacion;

  void confirm([String mensaje = 'Guardado']) {
    _confirmacion = mensaje;
    notifyListeners();
    _relojDeConfirmacion?.cancel();
    _relojDeConfirmacion = Timer(const Duration(milliseconds: 2600), () {
      _confirmacion = null;
      notifyListeners();
    });
  }

  void photoChanged() {
    avatarVersion++;
    notifyListeners();
  }

  Future<Uint8List?> profilePhoto(
    AppUser account, {
    bool loadRemote = true,
  }) async {
    if (!loadRemote || account.username.isEmpty) return null;
    return repository.avatar(account);
  }

  bool canSetProfilePhoto(AppUser account) {
    final own =
        user?.username == account.username && user?.role == account.role;
    return own && canEditOwnSettings && repository.canSetOwnAvatar ||
        user?.role == UserRole.admin && repository.canSetAvatarOf;
  }

  bool profilePhotoIsLocal(AppUser account) => demo;

  String profilePhotoSavedMessage(AppUser account) => demo
      ? 'Tu foto se ha guardado en la demostración.'
      : 'Tu foto se ha guardado en el servidor.';

  Future<void> saveProfilePhoto(AppUser account, Uint8List image) async {
    if (!canSetProfilePhoto(account)) {
      throw const ApiException(
        'No tienes permiso para cambiar esta foto o el servidor no lo permite.',
      );
    }
    final own =
        user?.username == account.username && user?.role == account.role;
    if (own && repository.canSetOwnAvatar) {
      await repository.uploadAvatar(image, profilePhotoFilename(image));
    } else {
      await repository.uploadAvatarOf(
        account,
        image,
        profilePhotoFilename(image),
      );
    }
    photoChanged();
  }

  void classroomsChanged() {
    classroomVersion++;
    notifyListeners();
  }

  Future<void> synchronize() async {
    await repository.synchronize();
    notifyListeners();
  }

  @override
  void dispose() {
    _relojDeConfirmacion?.cancel();
    _syncTimer?.cancel();
    repository.close();
    catalog.close();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
