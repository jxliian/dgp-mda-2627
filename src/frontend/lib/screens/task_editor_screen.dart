// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con instrucciones claras,
// controles táctiles amplios, diseño responsive, evitar scroll evitable,
// centralizar validaciones y reutilizar pictogramas ARASAAC del catálogo.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../models/class_recess.dart';
import '../models/school_schedule.dart';
import '../models/validation.dart';
import '../services/api_client.dart';
import '../services/content_images.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'pictogram_picker_screen.dart';
import 'task_steps_screen.dart';

typedef _ConflictoTareaAlumno = ({AppUser alumno, AgendaTask tarea});
typedef TaskEditorResult = ({bool changed, int? taskId});

/// Alta y edición de una tarea.
///
/// Datos y pasos opcionales forman dos etapas del mismo borrador de alta.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({
    super.key,
    required this.student,
    required this.date,
    this.targetStudents = const [],
    this.task,
    this.classroom,
    this.initialTemplate,
    this.initialImageBytes,
    this.initialImageFilename,
    this.initialTime,
    this.lockInitialTime = false,
  });

  final AppUser? student;
  final DateTime date;

  /// Matrícula completa cuando el personal crea una tarea para toda el aula.
  final List<AppUser> targetStudents;

  /// Tarea existente que se edita; `null` al crear una nueva.
  final AgendaTask? task;

  /// Plantilla que precarga los datos al asignar desde el banco a un aula.
  final PredefinedTaskTemplate? initialTemplate;
  final Uint8List? initialImageBytes;
  final String? initialImageFilename;
  final TimeOfDay? initialTime;
  final bool lockInitialTime;

  /// Aula destinataria cuando la tarea es para toda la clase.
  final String? classroom;

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  final form = GlobalKey<FormState>();
  final formPasos = GlobalKey<FormState>();
  final titulo = TextEditingController();
  final duracion = TextEditingController();
  final pasos = [TextEditingController()];
  final retirados = <TextEditingController>[];

  /// Pictograma de cada paso, en el mismo orden que `pasos`.
  final pictogramasDePaso = <int?>[null];

  /// Foto elegida para cada paso de la creación. Los pasos todavía no
  /// existen, así que esperan aquí hasta que el alta les da número.
  final imagenesDePaso = <(Uint8List, String)?>[null];
  late DateTime fecha;
  TimeOfDay? hora;
  bool guardando = false;
  bool comprobandoSolapes = false;
  bool horaTruncadaParaAlumno = false;

  /// Pictograma de ARASAAC de la tarea. Se guarda solo el número.
  int? pictograma;
  String? error;

  /// Confirmación de lo que se ha hecho sin salir del formulario, como tocar
  /// los pasos: no es un fallo, así que no va como error.
  String? aviso;
  AgendaTask? tareaCreada;
  int pasosGuardados = 0;
  bool revisarPasos = false;
  bool creacionSinConfirmar = false;
  bool editandoPasos = false;
  int pasoActual = 0;

  bool get esNueva => widget.task == null;
  bool get esDeAula => widget.classroom != null;
  bool get esPersonalDelCentro =>
      AppScope.of(context).user!.role == UserRole.staff;

  /// Las tareas de aula conservan la hora elegida para toda la clase. En una
  /// tarea individual, el permiso del alumno decide si se admiten cuartos.
  bool get permiteHorasIntermedias {
    if (esDeAula) return true;
    final alumnos = widget.targetStudents.isNotEmpty
        ? widget.targetStudents
        : widget.student == null
        ? const <AppUser>[]
        : [widget.student!];
    const settingsKey = 'stud_access_task_mod';
    return alumnos.isNotEmpty &&
        alumnos.every((alumno) {
          return alumno.access.knownKeys.contains(settingsKey) &&
              alumno.access.flag('task_mod');
        });
  }

  bool get bloqueado =>
      guardando || tareaCreada != null || creacionSinConfirmar;

  /// Si desde aquí se pueden gestionar los pasos de una tarea que ya existe.
  /// Vale para el personal dentro del horario, para el tutor familiar fuera
  /// de él y para el alumno con permiso de modificación: la regla es la del
  /// repositorio, no una copia de ella.
  bool get permiteGestionarPasos {
    final tarea = widget.task;
    if (tarea == null) return false;
    final repo = AppScope.of(context).repository;
    return repo.canCreateTaskSteps(tarea) ||
        repo.canEditTaskSteps(tarea) ||
        repo.canDeleteTaskSteps(tarea);
  }

  /// Abre la gestión de pasos y, al volver, deja constancia de si cambiaron.
  Future<void> gestionarPasos() async {
    final cambiados = await openPage<bool>(
      context,
      TaskStepsScreen(task: widget.task!, student: widget.student),
    );
    if (!mounted) return;
    setState(() {
      error = null;
      if (cambiados == true) {
        pasosCambiados = true;
        aviso = 'Pasos actualizados.';
      }
    });
  }

  bool get permitePasos {
    final state = AppScope.of(context);
    final user = state.user!;
    return esNueva &&
        state.repository.canCreateTaskSteps(
          AgendaTask(
            id: 0,
            title: '',
            date: fecha,
            duration: 1,
            creator: user.username,
            creatorRole: user.role,
            className: widget.classroom,
            startHour: user.role == UserRole.staff ? '09:00:00' : null,
          ),
        );
  }

  @override
  void initState() {
    super.initState();
    final tarea = widget.task;
    final plantilla = widget.initialTemplate;
    titulo.text = tarea?.title ?? plantilla?.title ?? '';
    duracion.text =
        '${tarea?.duration ?? (plantilla is PredefinedTaskTemplate ? plantilla.duration : 15)}';
    fecha = tarea?.date ?? widget.date;
    hora = widget.initialTime ?? _leerHora(tarea?.startHour);
    pictograma = tarea?.pictogramId ?? plantilla?.pictogramId;
    if (widget.initialImageBytes != null) {
      imagenPendiente = (
        bytes: widget.initialImageBytes!,
        filename: widget.initialImageFilename ?? 'tarea-del-banco.png',
        altText: plantilla?.imageAlt ?? plantilla?.title,
      );
    }
  }

  @override
  void dispose() {
    titulo.dispose();
    duracion.dispose();
    for (final controller in [...pasos, ...retirados]) {
      controller.dispose();
    }
    super.dispose();
  }

  static TimeOfDay? _leerHora(String? valor) {
    if (valor == null) return null;
    final partes = valor.split(':');
    if (partes.length < 2) return null;
    final horas = int.tryParse(partes[0]);
    final minutos = int.tryParse(partes[1]);
    if (horas == null ||
        minutos == null ||
        horas < 0 ||
        horas > 23 ||
        minutos < 0 ||
        minutos > 59) {
      return null;
    }
    return TimeOfDay(hour: horas, minute: minutos);
  }

  String? get horaComoTexto => hora == null
      ? null
      : '${hora!.hour.toString().padLeft(2, '0')}:'
            '${hora!.minute.toString().padLeft(2, '0')}:00';

  Future<void> elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (elegida != null && mounted) setState(() => fecha = elegida);
  }

  Future<void> elegirHora() async {
    FocusScope.of(context).unfocus();
    try {
      final rol = AppScope.of(context).user?.role;
      final esAlumnoCreando = esNueva && rol == UserRole.student;
      final minutos = int.tryParse(duracion.text) ?? 15;
      final rolConHorarioLimitado = switch (rol) {
        UserRole.staff || UserRole.parent => true,
        UserRole.student => esAlumnoCreando,
        _ => false,
      };
      final inicioHorario = rol == UserRole.staff
          ? SchoolSchedule.startMinute
          : SchoolSchedule.endMinute;
      final limiteHorario = rol == UserRole.staff
          ? SchoolSchedule.endMinute
          : SchoolSchedule.bedtimeMinute;
      final horasPermitidas = rolConHorarioLimitado
          ? [
              for (
                var minuto = inicioHorario;
                minuto < limiteHorario;
                minuto += 15
              )
                if (scheduleError(
                      rol!,
                      '${(minuto ~/ 60).toString().padLeft(2, '0')}:${(minuto % 60).toString().padLeft(2, '0')}',
                      minutos > 0 ? minutos : 15,
                    ) ==
                    null)
                  TimeOfDay(hour: minuto ~/ 60, minute: minuto % 60),
            ]
          : null;
      if (horasPermitidas?.isEmpty == true) {
        await showAppErrorDialog(
          context,
          title: 'No hay una hora disponible',
          message:
              'No hay una hora libre dentro del horario permitido para esta tarea.',
          actionLabel: 'Entendido',
          actionIcon: Icons.check_outlined,
          onAction: () => Navigator.of(context).pop(),
        );
        return;
      }
      final elegida = await showQuarterHourPicker(
        context,
        initialTime:
            hora ?? TimeOfDay(hour: esPersonalDelCentro ? 9 : 17, minute: 0),
        allowedTimes: horasPermitidas,
      );
      if (elegida == null || !mounted) return;
      if (!permiteHorasIntermedias && elegida.minute != 0) {
        final horaTruncada = TimeOfDay(hour: elegida.hour, minute: 0);
        setState(() {
          hora = horaTruncada;
          horaTruncadaParaAlumno = true;
          error = null;
        });
        await _avisarHoraTruncada(elegida, horaTruncada);
        return;
      }
      setState(() {
        hora = elegida;
        horaTruncadaParaAlumno = false;
        error = null;
      });
    } on Object {
      if (!mounted) return;
      await showAppErrorDialog(
        context,
        title: 'No se pudo elegir la hora',
        message: 'Cierra este aviso y vuelve a intentarlo.',
        actionLabel: 'Cerrar',
        actionIcon: Icons.close,
        onAction: () => Navigator.of(context).pop(),
      );
    }
  }

  Future<void> _avisarHoraTruncada(
    TimeOfDay solicitada,
    TimeOfDay ajustada,
  ) async {
    final mensaje =
        'La agenda de este alumno usa horas completas. La hora '
        '${_horaLegible(solicitada.hour * 60 + solicitada.minute)} '
        'se ha ajustado a '
        '${_horaLegible(ajustada.hour * 60 + ajustada.minute)}.';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.schedule, size: 40),
        title: const Text('Hora ajustada'),
        content: Text(mensaje, textAlign: TextAlign.center),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size(180, 64)),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  Future<void> guardar() async {
    if (guardando || creacionSinConfirmar) {
      return;
    }
    if (editandoPasos) {
      if (!_validarPasos()) return;
    } else if (!form.currentState!.validate()) {
      return;
    }
    if (!permiteHorasIntermedias && hora != null && hora!.minute != 0) {
      final solicitada = hora!;
      final ajustada = TimeOfDay(hour: solicitada.hour, minute: 0);
      setState(() {
        hora = ajustada;
        horaTruncadaParaAlumno = true;
        error = null;
      });
      await _avisarHoraTruncada(solicitada, ajustada);
      return;
    }
    if (hora != null && hora!.minute % 15 != 0) {
      setState(
        () => error =
            'La hora de inicio debe elegirse en intervalos de 15 minutos.',
      );
      return;
    }
    final state = AppScope.of(context);
    final usuario = state.user!;
    if (widget.task != null) {
      String? errorDePermisos;
      switch (usuario.role) {
        case UserRole.parent:
          if (widget.task!.creatorRole == UserRole.staff ||
              widget.task!.className != null ||
              (widget.task!.creator != usuario.username &&
                  widget.task!.creatorRole != UserRole.student)) {
            errorDePermisos =
                'El tutor solo puede modificar tareas que haya creado o tareas del alumno.';
          }
          break;
        case UserRole.staff:
          if (widget.task!.creator != usuario.username) {
            errorDePermisos =
                'El personal solo puede modificar las tareas que él mismo ha creado.';
          } else if (widget.task!.className != widget.classroom) {
            errorDePermisos = 'La tarea no pertenece a esta aula.';
          }
          break;
        case UserRole.student:
          if (!state.access.flag('task_mod')) {
            errorDePermisos = 'No tienes permiso para modificar tus tareas.';
          } else if (widget.task!.creator != usuario.username) {
            errorDePermisos = 'Solo puedes modificar tus propias tareas.';
          }
          break;
        case UserRole.admin:
          errorDePermisos = 'No tienes permiso para modificar esta tarea.';
          break;
      }
      if (errorDePermisos != null) {
        setState(() => error = errorDePermisos);
        return;
      }
    }
    final minutos = int.parse(duracion.text);
    final problema = scheduleError(usuario.role, horaComoTexto, minutos);
    if (problema != null) {
      setState(() => error = problema);
      return;
    }
    setState(() {
      guardando = true;
      comprobandoSolapes = true;
      error = null;
    });
    try {
      final horaRecreo = await _horaDeRecreo(state.repository);
      if (ClassRecess.overlapsTask(
        taskStart: horaComoTexto,
        taskDuration: minutos,
        recessStart: horaRecreo,
      )) {
        final inicioRecreo = ClassRecess.minuteOfDay(horaRecreo)!;
        final finRecreo = inicioRecreo + ClassRecess.durationMinutes;
        if (mounted) {
          setState(
            () => error =
                'El recreo ocupa de ${_horaLegible(inicioRecreo)} '
                'a ${_horaLegible(finRecreo)}. Elige otro horario.',
          );
        }
        return;
      }
      final conflictos = await _buscarSolapes(
        state.repository,
        minutos,
        mismaHoraVisual: !permiteHorasIntermedias,
      );
      if (conflictos.isNotEmpty) {
        if (horaTruncadaParaAlumno) {
          final conflicto = conflictos.first;
          final horaConflicto = _formatearHora(conflicto.tarea.startHour);
          final mensaje =
              'La hora ajustada se solapa con '
              '«${conflicto.tarea.title}» ($horaConflicto). Elige otra '
              'hora o duración; no se ha guardado.';
          if (mounted) setState(() => error = mensaje);
          return;
        } else if (esDeAula) {
          final continuar = await _confirmarSolapesDeAula(conflictos);
          if (!continuar || !mounted) return;
        } else {
          final conflicto = conflictos.first;
          final hora = _formatearHora(conflicto.tarea.startHour);
          if (mounted) {
            setState(
              () => error =
                  'La tarea se solapa con «${conflicto.tarea.title}» '
                  '($hora). Elige otra hora o duración.',
            );
          }
          return;
        }
      }
      if (mounted) setState(() => comprobandoSolapes = false);
      tareaCreada ??= await state.repository.saveTask(
        widget.student?.username ?? '',
        TaskDraft(
          title: titulo.text.trim(),
          date: fecha,
          duration: minutos,
          startHour: horaComoTexto,
          alternativeId: widget.task?.alternativeId,
          pictogramId: pictograma,
        ),
        previous: widget.task,
        classroom: widget.classroom,
      );
      if (esNueva && permitePasos) {
        final conTexto = [
          for (var i = 0; i < pasos.length; i++)
            if (pasos[i].text.trim().isNotEmpty)
              (pasos[i].text.trim(), pictogramasDePaso[i], imagenesDePaso[i]),
        ];
        final textos = [for (final paso in conTexto) paso.$1];
        if (revisarPasos) {
          // Antes de repetir una escritura, se confirma qué llegó al servidor.
          final actual = await state.repository.taskWithSteps(
            tareaCreada!,
            student: esDeAula ? null : widget.student!.username,
          );
          if (!actual.stepsLoaded ||
              actual.steps.length > textos.length ||
              actual.steps.length < pasosGuardados ||
              actual.steps.indexed.any(
                (entry) => entry.$2.description != textos[entry.$1],
              )) {
            throw const ApiException(
              'Los pasos han cambiado. Vuelve a la agenda y revísalos antes de continuar.',
            );
          }
          pasosGuardados = actual.steps.length;
          revisarPasos = false;
        }
        while (pasosGuardados < textos.length) {
          final creado = await state.repository.createTaskStep(
            tareaCreada!,
            conTexto[pasosGuardados].$1,
            pictogramId: conTexto[pasosGuardados].$2,
          );
          // La foto del paso necesita que el paso exista, así que va justo
          // detrás de su alta.
          final foto = conTexto[pasosGuardados].$3;
          if (foto != null) {
            await state.repository.setTaskStepImage(
              tareaCreada!,
              creado.id,
              foto.$1,
              foto.$2,
            );
          }
          pasosGuardados++;
        }
      }
      // La imagen solo puede subirse cuando la tarea ya tiene número, así que
      // la elegida durante la creación espera hasta aquí.
      final pendiente = imagenPendiente;
      if (pendiente != null && tareaCreada != null) {
        await state.repository.setTaskImage(
          tareaCreada!,
          pendiente.bytes,
          pendiente.filename,
          altText: pendiente.altText,
        );
        imagenPendiente = null;
      }
      if (mounted) {
        Navigator.pop(context, (
          changed: true,
          taskId: tareaCreada?.id ?? widget.task?.id,
        ));
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          if (esNueva && tareaCreada != null) {
            revisarPasos = true;
            error =
                'La tarea ya está creada. Se han confirmado $pasosGuardados pasos. '
                'Puedes continuar guardando los restantes o volver a la agenda. $e';
          } else {
            creacionSinConfirmar =
                esNueva &&
                !(e is ApiException &&
                    (e is FeatureUnavailable ||
                        e.status != null &&
                            e.status! >= 400 &&
                            e.status! < 500 ||
                        e.status == null && e.code != null));
            error = creacionSinConfirmar
                ? 'No se ha podido confirmar si la tarea se ha creado. '
                      'Vuelve a la agenda y compruébalo antes de crear otra. $e'
                : e.toString();
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          guardando = false;
          comprobandoSolapes = false;
        });
      }
    }
  }

  Future<String?> _horaDeRecreo(AutovidaRepository repository) async {
    final aula = widget.classroom;
    if (aula != null) return (await repository.classDetail(aula)).breakTime;
    final alumno = widget.student;
    if (alumno == null) return null;
    return (await repository.agendaDay(alumno.username, fecha)).breakTime;
  }

  String _horaLegible(int minutoDelDia) {
    final hora = (minutoDelDia ~/ 60) % 24;
    final minuto = minutoDelDia % 60;
    return '${hora.toString().padLeft(2, '0')}:'
        '${minuto.toString().padLeft(2, '0')}';
  }

  /// Busca tareas que coincidan en el tiempo. En el caso de un aula, las
  /// agendas se consultan de forma secuencial para no lanzar una ráfaga de
  /// peticiones simultáneas; la interfaz permite continuar explícitamente.
  /// El backend también debería validar la regla para cubrir escrituras API.
  Future<List<_ConflictoTareaAlumno>> _buscarSolapes(
    AutovidaRepository repository,
    int duracionMinutos, {
    bool mismaHoraVisual = false,
  }) async {
    final inicio = _leerHora(horaComoTexto);
    if (inicio == null) return const [];
    final inicioMinuto = inicio.hour * 60 + inicio.minute;
    final finMinuto = inicioMinuto + duracionMinutos;
    final alumnos = esDeAula
        ? widget.targetStudents
        : widget.student == null
        ? const <AppUser>[]
        : [widget.student!];
    final conflictos = <_ConflictoTareaAlumno>[];
    for (final alumno in alumnos) {
      final agenda = await repository.agenda(alumno.username, fecha);
      for (final existente in agenda) {
        if (!sameDay(existente.date, fecha) ||
            existente.id == widget.task?.id) {
          continue;
        }
        final otraHora = _leerHora(existente.startHour);
        if (otraHora == null) continue;
        final otroInicio = otraHora.hour * 60 + otraHora.minute;
        final otroFin = otroInicio + existente.duration;
        final mismaColumnaVisual =
            mismaHoraVisual && inicioMinuto ~/ 60 == otroInicio ~/ 60;
        if (mismaColumnaVisual ||
            inicioMinuto < otroFin && otroInicio < finMinuto) {
          conflictos.add((alumno: alumno, tarea: existente));
        }
      }
    }
    return conflictos;
  }

  Future<bool> _confirmarSolapesDeAula(
    List<_ConflictoTareaAlumno> conflictos,
  ) async {
    final porAlumno = <String, (AppUser, List<AgendaTask>)>{};
    for (final conflicto in conflictos) {
      final entrada = porAlumno.putIfAbsent(
        conflicto.alumno.username,
        () => (conflicto.alumno, <AgendaTask>[]),
      );
      entrada.$2.add(conflicto.tarea);
    }
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded, size: 36),
            title: const Text('Hay tareas que se solapan'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 420),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Esta tarea coincide con el horario de estos alumnos:',
                    ),
                    const SizedBox(height: 12),
                    for (final entrada in porAlumno.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UserAvatar(user: entrada.$1, size: 52),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entrada.$1.displayName,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  for (final tarea in entrada.$2)
                                    Text(
                                      '${_formatearHora(tarea.startHour)} · '
                                      '${tarea.title} '
                                      '(${tarea.duration} min)',
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Solucionar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Ignorar y continuar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  String _formatearHora(String? valor) {
    final hora = _leerHora(valor);
    if (hora == null) return 'Sin hora fija';
    return '${hora.hour.toString().padLeft(2, '0')}:'
        '${hora.minute.toString().padLeft(2, '0')}';
  }

  Future<void> eliminar() async {
    final alcance = esDeAula ? ' de toda el aula' : '';
    final confirmado = await confirmDelete(
      context,
      'Eliminar tarea',
      'Se retirará «${widget.task!.title}» de la agenda$alcance.',
    );
    if (!confirmado || !mounted) return;
    setState(() {
      guardando = true;
      error = null;
    });
    try {
      await AppScope.of(context).repository.deleteTask(
        widget.student?.username ?? '',
        widget.task!,
        classroom: widget.classroom,
      );
      if (mounted) {
        Navigator.pop(context, (changed: true, taskId: widget.task?.id));
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  void continuar() {
    if (bloqueado || !form.currentState!.validate()) return;
    final problema = scheduleError(
      AppScope.of(context).user!.role,
      horaComoTexto,
      int.parse(duracion.text),
    );
    if (problema != null) {
      setState(() => error = problema);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      editandoPasos = true;
      error = null;
    });
  }

  void volverADatos() {
    if (bloqueado) return;
    FocusScope.of(context).unfocus();
    setState(() {
      editandoPasos = false;
      error = null;
    });
  }

  bool _validarPasos() {
    for (var i = 0; i < pasos.length; i++) {
      if (pasos.length == 1 && pasos[i].text.trim().isEmpty) continue;
      if (stepDescriptionError(pasos[i].text) != null) {
        setState(() {
          pasoActual = i;
          error = 'Completa el paso ${i + 1} o quítalo antes de guardar.';
        });
        return false;
      }
    }
    return true;
  }

  void anadirPaso() {
    if (bloqueado) return;
    if (pasos[pasoActual].text.trim().isEmpty) {
      setState(() => error = 'Escribe este paso antes de añadir otro.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      pasos.add(TextEditingController());
      pictogramasDePaso.add(null);
      imagenesDePaso.add(null);
      pasoActual = pasos.length - 1;
      error = null;
    });
  }

  void quitarPaso() {
    if (bloqueado) return;
    FocusScope.of(context).unfocus();
    setState(() {
      retirados.add(pasos.removeAt(pasoActual));
      pictogramasDePaso.removeAt(pasoActual);
      imagenesDePaso.removeAt(pasoActual);
      if (pasos.isEmpty) {
        pasos.add(TextEditingController());
        pictogramasDePaso.add(null);
        imagenesDePaso.add(null);
      }
      pasoActual = pasoActual.clamp(0, pasos.length - 1);
      error = null;
    });
  }

  void cambiarPaso(int indice) {
    FocusScope.of(context).unfocus();
    setState(() {
      pasoActual = indice;
      error = null;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<TaskEditorResult>(
    // Al salir hay que contar si se han tocado los pasos, para que la agenda
    // se recargue aunque no se haya guardado nada del formulario.
    canPop: !guardando && (!editandoPasos || bloqueado) && !pasosCambiados,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) return;
      if (editandoPasos && !bloqueado) {
        volverADatos();
      } else if (pasosCambiados) {
        Navigator.pop(context, (changed: true, taskId: widget.task?.id));
      }
    },
    child: PageShell(
      fitContentToViewport: true,
      maxContentWidth: 1120,
      title: esNueva ? 'Crear tarea' : 'Modificar tarea',
      subtitle: editandoPasos
          ? '2 de 2 · Pasos opcionales'
          : esDeAula
          ? 'Para toda el aula: ${widget.classroom}'
          : 'Para ${widget.student!.displayName}',
      actions: widget.task != null && !esDeAula
          ? [UserAvatar(user: widget.student!, size: 56)]
          : const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (editandoPasos)
                    Form(key: formPasos, child: _camposDePasos())
                  else
                    Form(key: form, child: _datosDeTarea()),
                  if (aviso != null) Notice(aviso!),
                  if (error != null) Notice(error!, error: true),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: _acciones(),
          ),
        ],
      ),
    ),
  );

  Widget _datosDeTarea() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.task != null) _insignias(),
      LayoutBuilder(
        builder: (context, restricciones) {
          final queEs = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const SectionTitle('Tarea'), _campoTitulo()],
          );
          final cuando = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Programación'),
              _camposDeHorario(),
              if (permiteGestionarPasos) _accesoALosPasos(),
            ],
          );
          if (restricciones.maxWidth < Pantalla.compacta) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [queEs, cuando],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: queEs),
              const SizedBox(width: 32),
              Expanded(flex: 2, child: cuando),
            ],
          );
        },
      ),
    ],
  );

  /// Los pasos de una tarea que ya existe no se editan en este formulario
  /// ---cada uno se guarda por su cuenta, con su dibujo y su foto---, así que
  /// desde aquí se entra a su pantalla.
  ///
  /// Va en la columna del horario, que es la más corta de las dos: el
  /// formulario va justo de alto en la tableta y el botón de guardar no puede
  /// quedar fuera de la pantalla.
  Widget _accesoALosPasos() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: guardando ? null : gestionarPasos,
      icon: const Icon(Icons.edit_note),
      label: const Text('Pasos de la tarea'),
    ),
  );

  Widget _acciones() {
    if (esNueva && (tareaCreada != null || creacionSinConfirmar)) {
      return ScreenActions(
        topPadding: 14,
        secondary: [
          OutlinedButton(
            onPressed: guardando
                ? null
                : () => Navigator.pop(context, (
                    changed: true,
                    taskId: tareaCreada?.id,
                  )),
            child: const Text('Volver a la agenda'),
          ),
        ],
        primary: creacionSinConfirmar
            ? null
            : FilledButton.icon(
                onPressed: guardando ? null : guardar,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  guardando ? _mensajeDeEspera : 'Continuar guardando pasos',
                ),
              ),
      );
    }
    if (esNueva && permitePasos) {
      return ScreenActions(
        topPadding: 14,
        secondary: [
          if (editandoPasos)
            OutlinedButton.icon(
              onPressed: guardando ? null : volverADatos,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Volver a los datos'),
            )
          else ...[
            OutlinedButton.icon(
              onPressed: guardando
                  ? null
                  : () => Navigator.pop(
                      context,
                      pasosCambiados
                          ? (changed: true, taskId: widget.task?.id)
                          : null,
                    ),
              icon: const Icon(Icons.close),
              label: const Text('Cancelar'),
            ),
            if (pasos.every((p) => p.text.trim().isEmpty))
              OutlinedButton(
                onPressed: guardando ? null : guardar,
                child: Text(guardando ? _mensajeDeEspera : 'Crear sin pasos'),
              ),
          ],
        ],
        primary: FilledButton.icon(
          onPressed: guardando
              ? null
              : editandoPasos
              ? guardar
              : continuar,
          icon: Icon(editandoPasos ? Icons.check : Icons.arrow_forward),
          label: Text(
            guardando
                ? _mensajeDeEspera
                : editandoPasos
                ? 'Guardar tarea'
                : 'Siguiente: pasos',
          ),
        ),
      );
    }
    return FormActions(
      busy: guardando,
      onSave: guardar,
      label: esNueva ? 'Guardar tarea' : 'Guardar cambios',
      topPadding: 14,
      onDelete: esNueva || !esPersonalDelCentro ? null : eliminar,
      deleteLabel: 'Eliminar tarea',
    );
  }

  String get _mensajeDeEspera =>
      comprobandoSolapes ? 'Comprobando horarios…' : 'Guardando…';

  Widget _insignias() => StatusBadge(
    widget.task!.finished ? 'Completada' : 'Pendiente',
    tone: widget.task!.finished ? BadgeTone.done : BadgeTone.neutral,
    icon: widget.task!.finished
        ? Icons.check_circle_outline
        : Icons.radio_button_unchecked,
  );

  /// Abre el catálogo de ARASAAC partiendo del título ya escrito: casi
  /// siempre es la palabra que se quiere dibujar.
  Future<void> elegirPictograma() async {
    final elegido = await openPage<int>(
      context,
      PictogramPickerScreen(initialSearch: titulo.text),
    );
    if (elegido != null && mounted) setState(() => pictograma = elegido);
  }

  /// Si se han tocado los pasos desde aquí, para avisar al volver de que la
  /// agenda tiene que recargarse.
  bool pasosCambiados = false;

  /// Imagen de apoyo visual elegida antes de que la tarea exista: no hay
  /// todavía a qué tarea subirla, así que se guarda y se sube en cuanto el
  /// servidor confirma la creación.
  ({Uint8List bytes, String filename, String? altText})? imagenPendiente;

  /// Sube la imagen de la tarea, o la recuerda si aún no hay tarea.
  Future<void> ponerImagen(Uint8List bytes, String filename) async {
    final tarea = widget.task ?? tareaCreada;
    if (tarea == null) {
      setState(
        () =>
            imagenPendiente = (bytes: bytes, filename: filename, altText: null),
      );
      return;
    }
    await AppScope.of(context).repository.setTaskImage(tarea, bytes, filename);
    _olvidarLaCache(tarea.imageUrl);
  }

  Future<void> quitarImagen() async {
    final tarea = widget.task ?? tareaCreada;
    if (tarea == null) {
      setState(() => imagenPendiente = null);
      return;
    }
    await AppScope.of(context).repository.removeTaskImage(tarea);
    _olvidarLaCache(tarea.imageUrl);
  }

  /// La dirección de una imagen no cambia al reemplazarla, así que hay que
  /// olvidar la copia guardada para que las demás pantallas la vuelvan a
  /// pedir en vez de enseñar la anterior.
  void _olvidarLaCache(String? url) {
    if (url != null) ContentImages.compartido.olvidarUna(url);
  }

  /// El dibujo de un paso de la creación, con su buscador de ARASAAC.
  Future<void> elegirPictogramaDePaso(int indice) async {
    final elegido = await openPage<int>(
      context,
      PictogramPickerScreen(initialSearch: pasos[indice].text),
    );
    if (elegido != null && mounted) {
      setState(() => pictogramasDePaso[indice] = elegido);
    }
  }

  /// La tarea primero se nombra; sus apoyos visuales van debajo, juntos y con
  /// controles que ya anuncian si permiten elegir, cambiar o quitar.
  Widget _campoTitulo() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        controller: titulo,
        enabled: !bloqueado,
        maxLength: 100,
        validator: requiredText,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Nombre de la tarea *'),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.start,
        spacing: 16,
        runSpacing: 12,
        children: [
          PictogramField(
            pictogramId: pictograma,
            icon: taskIcon(titulo.text),
            enabled: !bloqueado,
            size: 72,
            onPick: elegirPictograma,
            onClear: () => setState(() => pictograma = null),
          ),
          _campoDeFoto(),
        ],
      ),
    ],
  );

  /// La foto propia se elige o cambia desde su recuadro, junto al pictograma.
  Widget _campoDeFoto() {
    final tarea = widget.task ?? tareaCreada;
    return ContentImageField(
      imageUrl: tarea?.imageUrl,
      alt: tarea?.imageAlt,
      bytes: imagenPendiente?.bytes,
      icon: Icons.add_photo_alternate_outlined,
      enabled: !bloqueado,
      size: 72,
      onPick: ponerImagen,
      onClear: quitarImagen,
    );
  }

  Widget _camposDePasos() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        titulo.text.trim(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          NavigationArrowButton(
            previous: true,
            label: 'Paso anterior',
            onPressed: guardando || pasoActual == 0
                ? null
                : () => cambiarPaso(pasoActual - 1),
            size: 64,
            iconSize: 32,
          ),
          StatusBadge(
            'Paso ${pasoActual + 1} de ${pasos.length}',
            tone: BadgeTone.main,
          ),
          NavigationArrowButton(
            previous: false,
            label: 'Siguiente paso',
            onPressed: guardando || pasoActual == pasos.length - 1
                ? null
                : () => cambiarPaso(pasoActual + 1),
            size: 64,
            iconSize: 32,
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PictogramField(
            pictogramId: pictogramasDePaso[pasoActual],
            icon: Icons.image_outlined,
            enabled: !bloqueado,
            size: 72,
            onPick: () => elegirPictogramaDePaso(pasoActual),
            onClear: () => setState(() => pictogramasDePaso[pasoActual] = null),
          ),
          const SizedBox(width: 10),
          // La foto del paso. Aquí el paso todavía no existe, así que se
          // guarda elegida y se sube detrás de su alta, al guardar la tarea.
          ContentImageField(
            key: ObjectKey(pasos[pasoActual]),
            imageUrl: null,
            alt: null,
            bytes: imagenesDePaso[pasoActual]?.$1,
            icon: Icons.add_photo_alternate_outlined,
            enabled: !bloqueado,
            size: 72,
            onPick: (bytes, filename) async {
              setState(() => imagenesDePaso[pasoActual] = (bytes, filename));
            },
            onClear: () async {
              setState(() => imagenesDePaso[pasoActual] = null);
            },
          ),
          const SizedBox(width: 16),
          Expanded(
            child: TextFormField(
              key: ObjectKey(pasos[pasoActual]),
              controller: pasos[pasoActual],
              enabled: !bloqueado,
              minLines: 2,
              maxLines: 3,
              validator: (value) =>
                  pasos.length == 1 && (value ?? '').trim().isEmpty
                  ? null
                  : stepDescriptionError(value),
              decoration: InputDecoration(
                labelText: 'Descripción del paso ${pasoActual + 1}',
                hintText: pasos.length == 1
                    ? 'Opcional: puedes dejarlo vacío.'
                    : null,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: bloqueado ? null : anadirPaso,
            icon: const Icon(Icons.add),
            label: const Text('Añadir paso'),
          ),
          OutlinedButton.icon(
            onPressed: bloqueado ? null : quitarPaso,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Quitar este paso'),
          ),
        ],
      ),
    ],
  );

  Widget _camposDeHorario() => Wrap(
    spacing: 12,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton.icon(
        onPressed: bloqueado ? null : elegirFecha,
        icon: const Icon(Icons.calendar_month_outlined),
        label: Text('Fecha: ${DateFormat('dd/MM/yyyy').format(fecha)}'),
      ),
      OutlinedButton.icon(
        onPressed: bloqueado || widget.lockInitialTime ? null : elegirHora,
        icon: const Icon(Icons.schedule),
        label: Text(
          widget.lockInitialTime && horaComoTexto != null
              ? 'Hora: ${horaComoTexto!.substring(0, 5)}'
              : horaComoTexto == null
              ? 'Elegir hora de inicio'
              : 'Inicio: ${horaComoTexto!.substring(0, 5)}',
        ),
      ),
      SizedBox(
        width: 230,
        child: TextFormField(
          controller: duracion,
          enabled: !bloqueado,
          keyboardType: TextInputType.number,
          validator: positiveInteger,
          decoration: const InputDecoration(labelText: 'Duración (minutos) *'),
        ),
      ),
      if (!esPersonalDelCentro && hora != null)
        OutlinedButton(
          onPressed: bloqueado
              ? null
              : () => setState(() {
                  hora = null;
                  horaTruncadaParaAlumno = false;
                }),
          child: const Text('Quitar hora'),
        ),
    ],
  );
}
