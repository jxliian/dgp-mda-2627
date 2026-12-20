// Pautas de calidad: prioriza las siguientes pautas: centralizar modelos y valores comunes,
// mantener el contrato del frontend claro y coherente con la API.
import 'dart:typed_data';
import 'dart:convert';

typedef Json = Map<String, dynamic>;

/// Imagen activa del catálogo que se usa para la contraseña gráfica.
class PasswordLoginImage {
  const PasswordLoginImage({required this.id, required this.bytes});

  final int id;
  final Uint8List bytes;

  factory PasswordLoginImage.fromJson(Json json) => PasswordLoginImage(
    id: json['pwd_id'] as int,
    bytes: base64Decode(json['pwd_bin'] as String),
  );
}

enum UserRole {
  student('Alumno', 'Alumnos'),
  parent('Tutor familiar', 'Tutores'),
  staff('Personal del centro', 'Personal'),
  admin('Administrador', 'Administradores');

  const UserRole(this.label, this.plural);
  final String label;
  final String plural;
  static UserRole parse(String value) => values.byName(value);
}

class AccessSettings {
  /// La agenda visual conserva una fila legible de columnas en tablets.
  static const minTasksPerAgendaPage = 1;
  static const maxTasksPerAgendaPage = 4;

  AccessSettings([Json? source])
    : values = {...defaults, ...?source},
      knownKeys = {...(source?.keys ?? defaults.keys)};
  final Json values;

  /// Campos recibidos o elegidos explícitamente; las asociaciones pueden
  /// devolver solo la identidad. Los demás valores son propuestas locales.
  final Set<String> knownKeys;

  /// Todo nace apagado, apoyos y permisos: se activan uno a uno con la familia
  /// y el tutor, según lo que cada alumno necesite. En particular, de base un
  /// alumno no crea ni borra tareas; se lo habilita quien le acompaña.
  static const Json defaults = {
    'stud_access_main_col': '#fbf9f5',
    'stud_access_sec_col': '#1b4332',
    'stud_access_ntasks_visible': 2,
    'stud_access_pictograms': false,
    'stud_access_contrast': false,
    'stud_access_fontsize': 20,
    'stud_access_filters': false,
    'stud_access_ndays_visible': 7,
    'stud_access_prof_mod': false,
    'stud_access_timebar': true,
    'stud_access_talkback': false,
    'stud_access_profile_mod': false,
    'stud_access_task_mod': false,
    // El alumno solo puede crear tareas desde el banco predefinido.
    'stud_access_predefined_tasks': false,
    'stud_access_img_pwd': false,
    // Qué ve el alumno nada más entrar: sus tareas de hoy o el selector de
    // día. El servidor lo crea en `true`, igual que aquí.
    'stud_access_mainpage_tasks': true,
    'stud_access_npwd_imgs_visible': 10,
    'stud_access_notifications': true,
    'stud_access_notice_minutes': 5,
  };
  bool flag(String key) => values['stud_access_$key'] == true;
  int number(String key) => (values['stud_access_$key'] as num).toInt();
  String color(String key) => values['stud_access_$key'] as String;
  Json toJson() => {for (final key in defaults.keys) key: values[key]};
  AccessSettings copy() => AccessSettings(toJson())
    ..knownKeys.clear()
    ..knownKeys.addAll(knownKeys);
}

class AppUser {
  AppUser({
    required this.username,
    required this.fullName,
    required this.role,
    this.avatarUrl,
    AccessSettings? access,
  }) : access = access ?? AccessSettings();
  final String username;
  final String fullName;
  final UserRole role;
  final String? avatarUrl;
  final AccessSettings access;
  String get displayName => fullName.isEmpty ? username : fullName;
  factory AppUser.fromJson(Json json, {UserRole? role}) => AppUser(
    username: json['username'] as String,
    fullName: json['full_name'] as String? ?? '',
    role: role ?? UserRole.parse(json['role'] as String? ?? 'student'),
    avatarUrl: json['avatar_url'] as String?,
    access: AccessSettings({
      for (final key in AccessSettings.defaults.keys)
        if ((json['accessibility'] as Map?)?[key] ?? json[key]
            case final Object value)
          key: value,
    }),
  );
  Json toJson() => {
    'username': username,
    'full_name': fullName,
    'role': role.name,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
    if (role == UserRole.student) ...access.toJson(),
  };
}

class Classroom {
  const Classroom({
    required this.name,
    this.students = const [],
    this.staff = const [],
    this.staffComplete = true,
    this.breakTime,
    int? studentCount,
  }) : _studentCount = studentCount;
  final String name;
  final List<AppUser> students;
  final List<AppUser> staff;
  final bool staffComplete;
  final String? breakTime;
  final int? _studentCount;
  int get studentCount => _studentCount ?? students.length;
  factory Classroom.fromJson(Json json) => Classroom(
    name: json['class_name'] as String,
    breakTime: json['class_break_time'] as String?,
    studentCount: json['student_count'] as int?,
    staffComplete: json['staff'] is List,
    students: (json['students'] as List? ?? [])
        .map(
          (e) => AppUser.fromJson(
            Map<String, dynamic>.from(e as Map),
            role: UserRole.student,
          ),
        )
        .toList(),
    staff: (json['staff'] as List? ?? [])
        .map(
          (e) => AppUser.fromJson(
            Map<String, dynamic>.from(e as Map),
            role: UserRole.staff,
          ),
        )
        .toList(),
  );
}

/// Tareas del día y metadatos de la clase que enmarcan la agenda del alumno.
class AgendaDay {
  const AgendaDay({required this.tasks, this.className, this.breakTime});

  final List<AgendaTask> tasks;
  final String? className;
  final String? breakTime;
}

class TaskStep {
  TaskStep({
    required this.id,
    required this.title,
    required this.description,
    required this.index,
    this.duration = 1,
    this.finished = false,
    this.required = true,
    this.image,
    this.imageUrl,
    this.imageAlt,
    this.genericTaskId,
    this.pictogramId,
  });
  final int id;
  final int? genericTaskId;
  final String title;
  final String description;
  final int index;
  final int duration;
  final bool finished;
  final bool required;
  final Uint8List? image;

  /// Dirección de la que se trae la imagen de apoyo visual: el servidor no
  /// manda los bytes en el listado, solo esta ruta.
  final String? imageUrl;

  /// Texto alternativo de esa imagen. El servidor obliga a que exista y nunca
  /// esté vacío: si no se indica al subirla, él mismo lo genera.
  final String? imageAlt;

  /// Pictograma de ARASAAC del paso; el servidor solo guarda el número.
  final int? pictogramId;

  /// Texto breve para identificar visualmente el paso.
  /// La API actual solo envía `step_description`, no `step_title`; por eso se
  /// usa la descripción como título visible en vez del marcador «Paso N».
  String get displayTitle {
    final visible = title.trim();
    final descripcion = description.trim();
    final esMarcador = RegExp(
      r'^Paso\s+\d+$',
      caseSensitive: false,
    ).hasMatch(visible);
    if (visible.isNotEmpty && !esMarcador) return visible;
    if (descripcion.isNotEmpty) return descripcion;
    return visible;
  }

  factory TaskStep.fromJson(Json json) => TaskStep(
    id: json['step_id'] as int,
    genericTaskId: json['generic_task_id_fk'] as int?,
    title:
        json['step_title'] as String? ??
        'Paso ${(json['step_index'] as int? ?? 0) + 1}',
    description: json['step_description'] as String? ?? '',
    index: json['step_index'] as int? ?? 0,
    duration: json['step_duration'] as int? ?? 1,
    finished: json['step_finished'] == true,
    required: json['step_required'] == true,
    imageUrl: json['image_url'] as String?,
    imageAlt: json['step_image_alt_text'] as String?,
    // El servidor no manda los bytes; esto recompone los de una tarea que ya
    // estaba en memoria, porque guardarla y releerla pasa por su JSON.
    image: json['step_image'] == null
        ? null
        : base64Decode(json['step_image'] as String),
    pictogramId: json['step_pictogram_id'] as int?,
  );
  TaskStep complete(bool value) => TaskStep(
    id: id,
    genericTaskId: genericTaskId,
    title: title,
    description: description,
    index: index,
    duration: duration,
    finished: value,
    required: required,
    image: image,
    imageUrl: imageUrl,
    imageAlt: imageAlt,
    pictogramId: pictogramId,
  );
  TaskStep atIndex(int value) => TaskStep(
    id: id,
    genericTaskId: genericTaskId,
    title: title,
    description: description,
    index: value,
    duration: duration,
    finished: finished,
    required: required,
    image: image,
    imageUrl: imageUrl,
    imageAlt: imageAlt,
    pictogramId: pictogramId,
  );
  Json toJson() => {
    'step_id': id,
    if (genericTaskId != null) 'generic_task_id_fk': genericTaskId,
    'step_title': title,
    'step_description': description,
    'step_index': index,
    'step_duration': duration,
    'step_finished': finished,
    'step_pictogram_id': pictogramId,
    'step_required': required,
    if (imageUrl != null) 'image_url': imageUrl,
    if (imageAlt != null) 'step_image_alt_text': imageAlt,
    if (image != null) 'step_image': base64Encode(image!),
  };
}

class AgendaFilters {
  const AgendaFilters({this.className, this.finished, this.creatorRole});
  final String? className;
  final bool? finished;
  final UserRole? creatorRole;
  bool get isEmpty =>
      className == null && finished == null && creatorRole == null;
  Map<String, String> toQuery() => {
    'class_name': ?className,
    if (finished != null) 'finished': finished.toString(),
    if (creatorRole != null) 'creator_role': creatorRole!.name,
  };
  List<AgendaTask> apply(List<AgendaTask> tasks) => tasks
      .where(
        (task) =>
            (className == null || task.className == className) &&
            (finished == null || task.finished == finished) &&
            (creatorRole == null || task.creatorRole == creatorRole),
      )
      .toList();
}

/// Estado de la tarea para un alumno y un día, tal como lo guarda el servidor
/// en `stud_task.task_status`: la ejecución y la finalización comparten campo.
enum TaskStatus { pending, inProgress, paused, completed, notCompleted }

class AgendaTask {
  AgendaTask({
    required this.id,
    required this.title,
    required this.date,
    required this.duration,
    required this.creator,
    this.creatorRole,
    this.startHour,
    this.finished = false,
    this.visibleToStudent = true,
    this.status = TaskStatus.pending,
    this.remainingSeconds,
    this.startedAt,
    this.alternativeId,
    this.className,
    this.steps = const [],
    this.stepsLoaded = true,
    this.image,
    this.imageUrl,
    this.imageAlt,
    this.canComplete = true,
    this.movedToDate,
    this.carriedFromDate,
    this.hasTimer,
    this.pictogramId,
  });
  final int id;
  final String title;
  final DateTime date;
  final int duration;
  final String creator;
  final UserRole? creatorRole;
  final String? startHour;
  final bool finished;

  /// Unifica el booleano histórico con el estado efectivo del backend.
  /// Algunas respuestas de progreso solo actualizan `task_status`.
  bool get completed => finished || status == TaskStatus.completed;

  /// La asignación puede seguir en la agenda adulta aunque el servidor la
  /// haya ocultado al alumno por falta de tiempo.
  final bool visibleToStudent;
  final TaskStatus status;
  final int? remainingSeconds;
  final DateTime? startedAt;
  final int? alternativeId;
  final String? className;
  final List<TaskStep> steps;
  final bool stepsLoaded;
  final Uint8List? image;

  /// Dirección de la que se trae la imagen de apoyo visual: el servidor no
  /// manda los bytes en el listado, solo esta ruta.
  final String? imageUrl;

  /// Texto alternativo de esa imagen. El servidor obliga a que exista y nunca
  /// esté vacío: si no se indica al subirla, él mismo lo genera.
  final String? imageAlt;

  /// El servidor decide si la tarea ya puede darse por terminada: lo es cuando
  /// el alumno ha cumplido todos sus pasos de ese día.
  final bool canComplete;

  /// Día al que se ha trasladado por quedar sin terminar, y día del que viene
  /// un traslado anterior.
  final DateTime? movedToDate;
  final DateTime? carriedFromDate;

  /// Si la tarea lleva temporizador, según el servidor. Sin respuesta suya se
  /// deduce de la duración, que es lo que de verdad decide que haya reloj.
  final bool? hasTimer;
  bool get timed => hasTimer ?? duration > 0;

  /// Pictograma de ARASAAC elegido para la tarea. El servidor solo guarda el
  /// número; la imagen la trae el cliente de ARASAAC.
  final int? pictogramId;
  String get dateKey => isoDate(date);

  /// Marcada como no completada: se repite al día siguiente.
  bool get notCompleted => status == TaskStatus.notCompleted;

  /// Lo que le queda por hacer al alumno antes de poder terminarla.
  List<TaskStep> get pendingSteps =>
      steps.where((step) => !step.finished).toList();

  /// La Iteración 1 trata la tarea como una unidad. Su descripción es el texto
  /// que guarda el esquema de pasos, que la interfaz no muestra por separado.
  String get description => steps
      .map((step) => step.description.trim())
      .where((text) => text.isNotEmpty)
      .join('\n\n');
  factory AgendaTask.fromJson(Json json) => AgendaTask(
    id: json['task_id'] as int,
    title: json['task_title'] as String? ?? 'Tarea',
    date: DateTime.parse(json['task_date'] as String),
    duration: json['task_duration'] as int,
    creator: json['task_creator'] as String? ?? '',
    creatorRole: UserRole.values
        .where((role) => role.name == json['creator_role'])
        .firstOrNull,
    startHour: json['task_start_hour'] as String?,
    // Algunas respuestas exponen `task_status` como estado efectivo y omiten
    // el booleano histórico; la tarjeta de agenda usa `finished` para el tick.
    finished:
        json['task_finished'] == true || json['task_status'] == 'completed',
    visibleToStudent: json['task_visible'] as bool? ?? true,
    status: switch (json['task_status']) {
      'in_progress' => TaskStatus.inProgress,
      'paused' => TaskStatus.paused,
      'completed' => TaskStatus.completed,
      'not_completed' => TaskStatus.notCompleted,
      _ => TaskStatus.pending,
    },
    remainingSeconds: json['task_remaining_seconds'] as int?,
    startedAt: json['task_started_at'] == null
        ? null
        : DateTime.parse(json['task_started_at'] as String),
    alternativeId: json['alt_task_id_fk'] as int?,
    className:
        json['class_name_fk'] as String? ?? json['class_name'] as String?,
    stepsLoaded: json['steps'] is List,
    steps: (json['steps'] as List? ?? [])
        .map((e) => TaskStep.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    imageUrl: json['image_url'] as String?,
    imageAlt: json['task_image_alt_text'] as String?,
    // El servidor no manda los bytes; esto recompone los de una tarea que ya
    // estaba en memoria, porque guardarla y releerla pasa por su JSON.
    image: json['task_image'] == null
        ? null
        : base64Decode(json['task_image'] as String),
    canComplete:
        json['can_complete'] as bool? ??
        (json['steps'] as List? ?? const []).every(
          (e) => (e as Map)['step_finished'] == true,
        ),
    movedToDate: _fecha(json['moved_to_date']),
    carriedFromDate: _fecha(json['carried_from_date']),
    hasTimer: json['has_timer'] as bool?,
    pictogramId: json['task_pictogram_id'] as int?,
  );

  static DateTime? _fecha(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  /// Devuelve la tarea con el progreso recién guardado.
  ///
  /// `done` a `true` la completa y a `false` la marca como no completada; sin
  /// `done` solo cambian los pasos, y desmarcar uno de una tarea completada la
  /// devuelve a pendiente, igual que hace el servidor.
  AgendaTask withProgress(
    List<TaskStep> newSteps, {
    bool? done,
    DateTime? movedTo,
  }) {
    final todos = newSteps.every((step) => step.finished);
    return AgendaTask(
      id: id,
      title: title,
      date: date,
      duration: duration,
      creator: creator,
      creatorRole: creatorRole,
      startHour: startHour,
      finished: done ?? (finished && todos),
      visibleToStudent: visibleToStudent,
      status: switch (done) {
        true => TaskStatus.completed,
        false => TaskStatus.notCompleted,
        null =>
          status == TaskStatus.completed && !todos
              ? TaskStatus.pending
              : status,
      },
      remainingSeconds: remainingSeconds,
      startedAt: startedAt,
      alternativeId: alternativeId,
      className: className,
      steps: newSteps,
      stepsLoaded: stepsLoaded,
      image: image,
      imageUrl: imageUrl,
      imageAlt: imageAlt,
      canComplete: todos,
      movedToDate: movedTo ?? movedToDate,
      carriedFromDate: carriedFromDate,
      hasTimer: hasTimer,
      pictogramId: pictogramId,
    );
  }

  /// La misma tarea con el reloj en otro estado. Lo demás no se toca: iniciar
  /// o pausar no cambia ni los pasos ni la finalización.
  AgendaTask copyWithTimer({
    required TaskStatus status,
    int? remainingSeconds,
    DateTime? startedAt,
  }) => AgendaTask(
    id: id,
    title: title,
    date: date,
    duration: duration,
    creator: creator,
    creatorRole: creatorRole,
    startHour: startHour,
    finished: finished,
    visibleToStudent: visibleToStudent,
    status: status,
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    startedAt: startedAt,
    alternativeId: alternativeId,
    className: className,
    steps: steps,
    stepsLoaded: stepsLoaded,
    image: image,
    imageUrl: imageUrl,
    imageAlt: imageAlt,
    canComplete: canComplete,
    movedToDate: movedToDate,
    carriedFromDate: carriedFromDate,
    hasTimer: hasTimer,
    pictogramId: pictogramId,
  );

  /// La misma tarea, pendiente y con los pasos sin hacer, en otro día: es el
  /// traslado que crea el servidor cuando el alumno no la ha podido terminar.
  AgendaTask carriedTo(DateTime day) => AgendaTask(
    id: id,
    title: title,
    date: day,
    duration: duration,
    creator: creator,
    creatorRole: creatorRole,
    startHour: startHour,
    visibleToStudent: visibleToStudent,
    alternativeId: alternativeId,
    className: className,
    steps: steps.map((step) => step.complete(false)).toList(),
    stepsLoaded: stepsLoaded,
    image: image,
    imageUrl: imageUrl,
    imageAlt: imageAlt,
    canComplete: steps.isEmpty,
    carriedFromDate: date,
    hasTimer: hasTimer,
    pictogramId: pictogramId,
  );

  Json toJson() => {
    'task_id': id,
    'task_title': title,
    'task_date': dateKey,
    'task_duration': duration,
    'task_creator': creator,
    if (creatorRole != null) 'creator_role': creatorRole!.name,
    'task_start_hour': startHour,
    'task_finished': finished,
    'task_visible': visibleToStudent,
    'task_status': switch (status) {
      TaskStatus.pending => 'pending',
      TaskStatus.inProgress => 'in_progress',
      TaskStatus.paused => 'paused',
      TaskStatus.completed => 'completed',
      TaskStatus.notCompleted => 'not_completed',
    },
    'task_remaining_seconds': remainingSeconds,
    'task_started_at': startedAt?.toIso8601String(),
    'alt_task_id_fk': alternativeId,
    'class_name_fk': className,
    'can_complete': canComplete,
    'has_timer': hasTimer,
    'task_pictogram_id': pictogramId,
    'moved_to_date': movedToDate == null ? null : isoDate(movedToDate!),
    'carried_from_date': carriedFromDate == null
        ? null
        : isoDate(carriedFromDate!),
    if (stepsLoaded) 'steps': steps.map((e) => e.toJson()).toList(),
    if (imageUrl != null) 'image_url': imageUrl,
    if (imageAlt != null) 'task_image_alt_text': imageAlt,
    if (image != null) 'task_image': base64Encode(image!),
  };
}

class TaskDraft {
  TaskDraft({
    required this.title,
    required this.date,
    required this.duration,
    this.startHour,
    this.alternativeId,
    this.description = '',
    this.pictogramId,
  });
  final String title;
  final DateTime date;
  final int duration;
  final String? startHour;
  final int? alternativeId;
  final String description;

  /// Pictograma de ARASAAC elegido al crear o modificar la tarea.
  final int? pictogramId;

  /// La descripción se guarda como un único paso no obligatorio: la tarea se
  /// maneja como una unidad sin alterar el esquema almacenado ni la API.
  List<TaskStep> get steps {
    final text = description.trim();
    if (text.isEmpty) return const [];
    return [
      TaskStep(
        id: -1,
        title: title.trim().isEmpty ? 'Tarea' : title.trim(),
        description: text,
        index: 0,
        duration: duration.clamp(1, 1440),
        required: false,
      ),
    ];
  }

  Json toApiJson() => {
    'task_title': title,
    'task_date': isoDate(date),
    'task_duration': duration,
    'task_start_hour': startHour,
    'alt_task_id_fk': alternativeId,
    'task_pictogram_id': ?pictogramId,
    'steps': steps
        .map(
          (step) => {
            'step_title': step.title,
            'step_description': step.description,
            'step_duration': step.duration,
            'step_required': step.required,
            'step_image': step.image == null ? null : base64Encode(step.image!),
          },
        )
        .toList(),
  };
}

/// Elementos del catálogo que el alumno puede añadir a su agenda.
/// Las imágenes y pictogramas se muestran con el componente común y el
/// proveedor compartido de contenido visual.
abstract class PredefinedCatalogItem {
  const PredefinedCatalogItem({
    required this.id,
    required this.title,
    this.category,
    this.pictogramId,
    this.imageUrl,
    this.imageAlt,
  });

  final int id;
  final String title;
  final String? category;
  final int? pictogramId;
  final String? imageUrl;
  final String? imageAlt;
}

class PredefinedTaskTemplate extends PredefinedCatalogItem {
  const PredefinedTaskTemplate({
    required super.id,
    required super.title,
    required this.duration,
    this.startHour,
    super.category,
    super.pictogramId,
    super.imageUrl,
    super.imageAlt,
  });

  final int duration;
  final String? startHour;

  factory PredefinedTaskTemplate.fromJson(Json json) => PredefinedTaskTemplate(
    id: json['task_id'] as int,
    title: json['task_title'] as String? ?? 'Tarea',
    duration: (json['task_duration'] as num?)?.toInt() ?? 0,
    startHour: json['task_start_hour'] as String?,
    category: json['task_category'] as String?,
    pictogramId: json['task_pictogram_id'] as int?,
    imageUrl: json['image_url'] as String?,
    imageAlt: json['task_image_alt_text'] as String?,
  );
}

class PredefinedStepTemplate extends PredefinedCatalogItem {
  const PredefinedStepTemplate({
    required super.id,
    required super.title,
    super.category,
    super.pictogramId,
    super.imageUrl,
    super.imageAlt,
  });

  factory PredefinedStepTemplate.fromJson(Json json) => PredefinedStepTemplate(
    id: json['step_id'] as int,
    title: json['step_description'] as String? ?? 'Paso',
    category: json['step_category'] as String?,
    pictogramId: json['step_pictogram_id'] as int?,
    imageUrl: json['image_url'] as String?,
    imageAlt: json['step_image_alt_text'] as String?,
  );
}

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
bool sameDay(DateTime a, DateTime b) => isoDate(a) == isoDate(b);
