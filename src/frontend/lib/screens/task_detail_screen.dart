// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con semántica clara,
// diseño responsive para tablets, evitar scroll, mantener coherencia visual,
// reutilizar componentes y usar pictogramas ARASAAC desde el catálogo común.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../models/school_schedule.dart';
import '../models/task_timer.dart';
import '../services/api_client.dart';
import '../services/content_images.dart';
import '../ui/widgets/task_countdown.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'task_done_screen.dart';
import 'task_steps_screen.dart';
import 'predefined_catalog_screen.dart';

/// Detalle y ejecución de una tarea.
/// La vista previa del alumno pagina sus pasos antes de empezar; al iniciar o
/// reanudar, conserva el flujo existente de ejecución paso a paso.
class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({
    super.key,
    required this.student,
    required this.task,
    this.dayTasks = const [],
  });

  final AppUser student;
  final AgendaTask task;

  /// Tareas del día, en orden. Sirven para encadenar con la siguiente al
  /// terminar y para localizar la tarea alternativa.
  final List<AgendaTask> dayTasks;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  static const _anchoMinimoPasoPreview = 170.0;

  late AgendaTask task;
  TaskTimer? reloj;
  Timer? _actualizarHorarioDeInicio;
  bool pasoRecuperado = false;
  bool cargandoTemporizador = true;
  bool inicioBloqueado = false;
  bool botonInicioEnError = false;

  /// El ajuste «Temporizador» del alumno: escribe el tiempo dentro del aro.
  bool tiempoEnNumeros = false;
  int paso = 0;
  bool ocupado = false;
  String? error;
  final contenidoKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    task = widget.task;
    _prepararReloj();
    _actualizarHorarioDeInicio = Timer.periodic(const Duration(seconds: 30), (
      _,
    ) {
      if (mounted) setState(() {});
    });
  }

  void _prepararReloj() {
    reloj?.dispose();
    reloj = TaskTimer(
      task.duration * 60,
      remainingSeconds: task.remainingSeconds,
      startedAt: !task.completed && task.status == TaskStatus.inProgress
          ? task.startedAt
          : null,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final conNumeros =
        !esSuPropiaAgenda || AppScope.of(context).access.flag('timebar');
    tiempoEnNumeros = conNumeros;
    if (pasoRecuperado) return;
    pasoRecuperado = true;
    if (!esSuPropiaAgenda) return;
    final state = AppScope.of(context);
    Future.wait([state.savedTaskStep(task), state.savedTaskTimer(task)]).then((
      saved,
    ) {
      if (!mounted) return;
      setState(() {
        task = saved[1] as AgendaTask;
        final encontrado = pasos.indexWhere((step) => step.id == saved[0]);
        if (encontrado >= 0) paso = encontrado;
        if (pasos.isNotEmpty && pasos[paso].finished) paso = _pasoQueFalta;
        cargandoTemporizador = false;
        _prepararReloj();
      });
    });
  }

  void _recordarPaso() {
    if (esSuPropiaAgenda && pasoActual != null) {
      AppScope.of(context).saveTaskStep(task, pasoActual!.id);
    }
  }

  @override
  void dispose() {
    _actualizarHorarioDeInicio?.cancel();
    reloj?.dispose();
    super.dispose();
  }

  bool get esSuPropiaAgenda => AppScope.of(context).student;
  bool get laCreoElAlumno => task.creator == widget.student.username;
  bool get esDeAula => task.className != null;

  /// Marcar una tarea como hecha necesita que el servidor guarde el progreso.
  bool get puedeCompletar => AppScope.of(context).repository.canTrackProgress;

  /// El servidor sabe poner tareas en marcha y pausarlas.
  bool get relojEnElServidor =>
      AppScope.of(context).repository.canTimeTasks && esSuPropiaAgenda;

  /// La tarea ya se ha iniciado hoy: está corriendo o en pausa.
  bool get iniciada =>
      task.status == TaskStatus.inProgress || task.status == TaskStatus.paused;
  bool get pausada => hayQueIniciar && task.status == TaskStatus.paused;

  /// La vista previa permite revisar la tarea y sus pasos antes de iniciarla,
  /// y vuelve a aparecer al reanudar una tarea pausada.
  bool get mostrarVistaPrevia =>
      !esSuPropiaAgenda ||
      (!task.completed && !task.notCompleted && (puedeArrancar || pausada));

  /// La tarea se pone en marcha desde esta pantalla. Hace falta que sea su
  /// agenda y que la tarea tenga duración: sin duración no hay reloj y no hay
  /// nada que arrancar. El ajuste del alumno no decide esto, solo si el aro
  /// lleva el tiempo escrito dentro.
  bool get hayQueIniciar => esSuPropiaAgenda && task.timed;

  /// Queda por empezar: ni terminada, ni aplazada, ni ya en marcha.
  bool get puedeArrancar =>
      hayQueIniciar && !task.completed && !task.notCompleted && !iniciada;

  /// La agenda del alumno solo permite iniciar y reanudar tareas entre las
  /// 09:00 y las 23:00. Adultos que consultan la agenda no heredan ese límite.
  bool get horarioDeInicioPermitido {
    if (!esSuPropiaAgenda) return true;
    final ahora = DateTime.now();
    final minutoActual = ahora.hour * 60 + ahora.minute;
    return minutoActual >= SchoolSchedule.startMinute &&
        minutoActual < SchoolSchedule.bedtimeMinute;
  }

  bool get puedeAgregarPasoDelBanco =>
      !task.completed &&
      !task.notCompleted &&
      task.status == TaskStatus.pending &&
      AppScope.of(context).repository.canReadPredefinedSteps &&
      (esSuPropiaAgenda
          ? AppScope.of(context).repository.canAddPredefinedSteps
          : AppScope.of(context).repository.canCreateTaskSteps(task));

  bool get puedeCrearPasoEnTarea {
    final repositorio = AppScope.of(context).repository;
    return !task.completed &&
        !task.notCompleted &&
        task.status == TaskStatus.pending &&
        repositorio.canCreateTaskSteps(task);
  }

  bool get puedeAnadirPaso => puedeCrearPasoEnTarea || puedeAgregarPasoDelBanco;

  bool get puedeGestionarPasosAdulto {
    final repositorio = AppScope.of(context).repository;
    return !esSuPropiaAgenda &&
        (repositorio.canCreateTaskSteps(task) ||
            repositorio.canEditTaskSteps(task) ||
            repositorio.canDeleteTaskSteps(task));
  }

  /// El paso se enseña al poner la tarea en marcha. Donde no hay nada que
  /// iniciar ---otra persona mirando, o un alumno sin temporizador--- se ve
  /// desde el principio, que es como estaba antes.
  bool get muestraElPaso => !hayQueIniciar || iniciada || task.completed;

  /// El reloj solo aparece si la tarea tiene duración; antes de empezar
  /// enseña el tiempo entero.
  bool get relojVisible => hayQueIniciar && !task.completed;

  /// El alumno va diciendo qué pasos ha hecho, y solo cuando están todos
  /// aparece el botón de terminar. Una tarea de un solo paso es la tarea misma:
  /// ahí no se marca el paso por separado.
  bool get marcaPasos =>
      esSuPropiaAgenda &&
      puedeCompletar &&
      porPasos &&
      muestraElPaso &&
      !inicioBloqueado &&
      !task.notCompleted;
  bool get pasoActualHecho => pasoActual?.finished ?? true;

  /// Primer paso sin hacer. Si están todos, el último, que es donde aparece
  /// el botón de terminar la tarea.
  int get _pasoQueFalta {
    if (pasos.isEmpty) return 0;
    final falta = pasos.indexWhere((step) => !step.finished);
    return falta >= 0 ? falta : pasos.length - 1;
  }

  bool get puedeDarPorTerminada =>
      esSuPropiaAgenda &&
      puedeCompletar &&
      !task.completed &&
      !task.notCompleted &&
      !inicioBloqueado &&
      (!porPasos || task.canComplete);

  /// Rendirse con la tarea del día: se repite mañana.
  bool get puedeAplazar =>
      esSuPropiaAgenda &&
      puedeCompletar &&
      !task.completed &&
      !task.notCompleted;

  /// Pasos reales de la tarea. Una tarea sin pasos guardados se maneja como un
  /// paso único con su descripción.
  List<TaskStep> get pasos => task.steps.isEmpty ? const [] : task.steps;
  bool get porPasos => pasos.length > 1;
  TaskStep? get pasoActual => pasos.isEmpty ? null : pasos[paso];

  /// La tarea alternativa, si está puesta y es una de las del día.
  AgendaTask? get alternativa {
    final id = task.alternativeId;
    if (id == null) return null;
    for (final otra in widget.dayTasks) {
      if (otra.id == id) return otra;
    }
    return null;
  }

  /// Siguiente tarea pendiente del día, para encadenar al terminar.
  AgendaTask? get siguientePendiente {
    final pendientes = widget.dayTasks
        .where((otra) => otra.id != task.id && !otra.finished)
        .toList();
    if (pendientes.isEmpty) return null;
    final posicion = widget.dayTasks.indexWhere((otra) => otra.id == task.id);
    for (final otra in pendientes) {
      if (widget.dayTasks.indexOf(otra) > posicion) return otra;
    }
    return pendientes.first;
  }

  Future<void> _operar(
    Future<void> Function(AutovidaRepository repositorio) accion, {
    bool errorEnBotonInicio = false,
  }) async {
    if (ocupado) return;
    setState(() {
      ocupado = true;
      error = null;
    });
    try {
      await accion(AppScope.of(context).repository);
    } on Object catch (e) {
      if (!mounted) return;
      if (errorEnBotonInicio) {
        setState(() {
          botonInicioEnError = true;
          inicioBloqueado = true;
          error = null;
        });
        await _mostrarErrorDeInicio(_mensajeDeError(e));
      } else {
        setState(() => error = _mensajeDeError(e));
      }
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  /// Añade un paso del banco. Al alumno se lo asigna el endpoint personal;
  /// los adultos usan el alta de pasos que ya permite la tarea, sin ampliar
  /// permisos ni endpoints del backend.
  Future<void> _agregarPasoDelBanco() async {
    final repositorio = AppScope.of(context).repository;
    if (!puedeAgregarPasoDelBanco ||
        !repositorio.canReadPredefinedSteps ||
        (esSuPropiaAgenda && !repositorio.canAddPredefinedSteps)) {
      return;
    }
    final plantilla = await openPage<PredefinedStepTemplate>(
      context,
      PredefinedCatalogScreen<PredefinedStepTemplate>(
        title: 'Elige un paso',
        loadItems: repositorio.predefinedSteps,
        emptyMessage: 'Todavía no hay pasos en el banco.',
      ),
    );
    if (plantilla == null || !mounted || ocupado) return;
    Uint8List? bytesImagen;
    if (plantilla.imageUrl != null) {
      try {
        bytesImagen = await repositorio.contentImage(plantilla.imageUrl!);
      } on Object {
        bytesImagen = null;
      }
      if (!mounted) return;
      if (bytesImagen == null || bytesImagen.isEmpty) {
        await _mostrarDialogoError(
          title: 'No se pudo cargar la imagen',
          message: 'Vuelve a elegir el paso antes de añadirlo.',
        );
        return;
      }
    }
    setState(() {
      ocupado = true;
      error = null;
    });
    try {
      final AgendaTask actualizada;
      if (esSuPropiaAgenda) {
        actualizada = await repositorio.addPredefinedStep(
          widget.student.username,
          task,
          plantilla,
        );
      } else {
        final nuevoPaso = await repositorio.createTaskStep(
          task,
          plantilla.title,
          pictogramId: plantilla.pictogramId,
        );
        if (bytesImagen != null) {
          await repositorio.setTaskStepImage(
            task,
            nuevoPaso.id,
            bytesImagen,
            ContentImages.nombreDeArchivo(bytesImagen, base: 'paso-del-banco'),
            altText: plantilla.imageAlt?.trim().isNotEmpty == true
                ? plantilla.imageAlt
                : plantilla.title,
          );
        }
        actualizada = await repositorio.taskWithSteps(
          task,
          student: task.className == null ? widget.student.username : null,
        );
      }
      if (!mounted) return;
      setState(() {
        task = actualizada;
        paso = _pasoQueFalta;
        _prepararReloj();
      });
      AppScope.of(context).confirm('Se añadió el paso a la tarea.');
    } on Object catch (e) {
      await _mostrarDialogoError(
        title: 'No se pudo añadir el paso',
        message: _mensajeDeError(e),
      );
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  /// La configuración del alumno decide si se ofrece crear directamente,
  /// elegir del banco o ambas opciones. El backend sigue validando cada alta.
  Future<void> _elegirComoAnadirPaso() async {
    final crear = puedeCrearPasoEnTarea;
    final banco = puedeAgregarPasoDelBanco;
    if (!crear && !banco) return;
    if (crear && !banco) {
      await gestionarPasos(crearDirectamente: true);
      return;
    }
    if (banco && !crear) {
      await _agregarPasoDelBanco();
      return;
    }
    final accion = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        final anchoVentana = MediaQuery.sizeOf(dialogContext).width;
        final lado = ((anchoVentana - 100) / 2).clamp(110.0, 230.0).toDouble();
        return Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: EdgeInsets.all(anchoVentana < 500 ? 16 : 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Añadir un paso',
                    style: Theme.of(dialogContext).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _opcionAnadirPaso(
                        dialogContext,
                        lado: lado,
                        concepto: 'crear_paso',
                        respaldo: Icons.edit_outlined,
                        etiqueta: 'Crear',
                        desdeBanco: false,
                      ),
                      const SizedBox(width: 20),
                      _opcionAnadirPaso(
                        dialogContext,
                        lado: lado,
                        concepto: 'banco_tareas',
                        respaldo: Icons.collections_bookmark_outlined,
                        etiqueta: 'Banco',
                        desdeBanco: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (!mounted || accion == null) return;
    if (accion) {
      await _agregarPasoDelBanco();
    } else {
      await gestionarPasos(crearDirectamente: true);
    }
  }

  Widget _opcionAnadirPaso(
    BuildContext dialogContext, {
    required double lado,
    required String concepto,
    required IconData respaldo,
    required String etiqueta,
    required bool desdeBanco,
  }) => Semantics(
    button: true,
    label: etiqueta == 'Banco' ? 'Elegir del banco de pasos' : 'Crear un paso',
    onTap: () => Navigator.of(dialogContext).pop(desdeBanco),
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: lado,
      child: Material(
        color: Theme.of(dialogContext).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
          side: BorderSide(
            color: Theme.of(dialogContext).colorScheme.outline,
            width: Medidas.trazoGrueso,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(dialogContext).pop(desdeBanco),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: PictogramIcon(
                    concept: concepto,
                    icon: respaldo,
                    size: math.min(lado * .42, 176).toDouble(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  etiqueta,
                  style: Theme.of(dialogContext).textTheme.titleLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// Pone la tarea en marcha: arranca su temporizador y deja a la vista el
  /// paso por el que el servidor dice que toca empezar.
  Future<void> arrancar() async {
    if (!horarioDeInicioPermitido) {
      await _mostrarErrorDeInicio(_fueraDelHorarioDeInicio);
      return;
    }
    await _operar((repositorio) async {
      if (!relojEnElServidor) return _relojLocal(running: true);
      final run = await repositorio.resumeTask(widget.student.username, task);
      if (!mounted) return;
      setState(() {
        task = run.task;
        final destino = pasos.indexWhere((p) => p.id == run.currentStepId);
        paso = destino >= 0 ? destino : _pasoQueFalta;
        // Si ya no queda tiempo suficiente, se mantiene la vista y se desactiva
        // iniciar y se explica el motivo en un diálogo que no mueve el contenido.
        inicioBloqueado = run.skipped;
        botonInicioEnError = run.skipped;
        error = null;
        _prepararReloj();
      });
      _recordarPaso();
      if (run.skipped && mounted) {
        await _mostrarErrorDeInicio(_noDaTiempo);
        // El backend ya creó la repetición de mañana y marcó esta instancia
        // como no completada/oculta. Volver fuerza la recarga de la agenda de hoy.
        if (mounted) Navigator.of(context).pop(true);
      }
    }, errorEnBotonInicio: true);
  }

  String _mensajeDeError(Object error) =>
      error is ApiException && error.message.trim().isNotEmpty
      ? error.message
      : error.toString();

  Future<void> _mostrarErrorDeInicio(String mensaje) => _mostrarDialogoError(
    title: 'No se pudo iniciar la tarea',
    message: mensaje,
  );

  Future<void> _mostrarDialogoError({
    required String title,
    required String message,
  }) async {
    if (!mounted) return;
    await showAppErrorDialog(
      context,
      title: title,
      message: message,
      actionLabel: 'Cerrar',
      actionIcon: Icons.close,
      onAction: () => Navigator.of(context, rootNavigator: true).pop(),
    );
  }

  Future<void> pausar() => _operar((repositorio) async {
    reloj!.pause();
    if (!relojEnElServidor) return _relojLocal(running: false);
    final actualizada = await repositorio.pauseTask(
      widget.student.username,
      task,
    );
    if (!mounted) return;
    setState(() {
      task = actualizada;
      _prepararReloj();
    });
  });

  /// Respaldo para un servidor que no sabe de temporizadores: el reloj vive en
  /// el dispositivo y no altera el horario de nadie.
  Future<void> _relojLocal({required bool running}) async {
    final actualizada = await AppScope.of(context).saveTaskTimer(
      task,
      running: running,
      remainingSeconds: reloj!.remainingSeconds,
    );
    if (!mounted) return;
    setState(() {
      task = actualizada;
      _prepararReloj();
    });
  }

  /// Guarda que el alumno ha hecho el paso que tiene delante y le lleva al
  /// siguiente, si queda alguno.
  Future<void> marcarPasoHecho() => _operar((repositorio) async {
    final actual = pasoActual;
    if (actual == null) return;
    final actualizada = await repositorio.markStep(
      widget.student.username,
      task,
      actual.id,
    );
    if (!mounted) return;
    // El avance va aquí dentro: `cambiarPaso` no se mueve mientras la pantalla
    // está ocupada guardando, que es justo este momento.
    setState(() {
      task = actualizada;
      paso = _pasoQueFalta;
    });
    _recordarPaso();
  });

  /// La tarea se repite mañana. Se avisa antes, porque cambia su agenda.
  Future<void> marcarNoCompletada() async {
    final confirmado = await confirmDelete(
      context,
      'Hoy no has podido',
      'La tarea «${task.title}» se quedará sin terminar y mañana te volverá '
          'a aparecer. ¿Lo dejamos para mañana?',
      confirmLabel: 'Dejarla para mañana',
    );
    if (!confirmado || !mounted) return;
    await _operar((repositorio) async {
      final actualizada = await repositorio.markTaskNotCompleted(
        widget.student.username,
        task,
      );
      if (!mounted) return;
      setState(() {
        task = actualizada;
        _prepararReloj();
      });
    });
  }

  Future<void> darPorTerminada() {
    final state = AppScope.of(context);
    return _operar((repositorio) async {
      var actual = task;
      // Sin pasos que marcar, dar la tarea por terminada es cumplir con su
      // único paso: el servidor no acepta completarla hasta que esté cumplido.
      if (!porPasos) {
        for (final pendiente in actual.pendingSteps) {
          actual = await repositorio.markStep(
            widget.student.username,
            actual,
            pendiente.id,
          );
        }
      }
      final actualizada = await repositorio.completeTask(
        widget.student.username,
        actual,
      );
      await state.clearTaskTimer(actualizada);
      if (!mounted) return;
      setState(() {
        task = actualizada;
        _prepararReloj();
      });
      // El refuerzo va en su propia pantalla, no en una ventana emergente.
      final siguiente = siguientePendiente;
      await openPage<void>(
        context,
        TaskDoneScreen(task: task.title, next: siguiente?.title),
      );
      if (!mounted) return;
      // Y de ahí se vuelve a la lista de tareas, que es la que se coloca en la
      // siguiente sin completar; entrar derecho en ella saltaba ese paso.
      Navigator.pop(context, true);
    });
  }

  void _irA(AgendaTask otra) => Navigator.pushReplacement(
    context,
    MaterialPageRoute(
      builder: (_) => TaskDetailScreen(
        student: widget.student,
        task: otra,
        dayTasks: widget.dayTasks,
      ),
    ),
  );

  Future<void> verLosPasos() async {
    final elegido = await openPage<int>(
      context,
      TaskStepsScreen.select(task: task, current: paso),
    );
    if (elegido != null && mounted) {
      setState(() => paso = elegido);
      _recordarPaso();
    }
  }

  Future<void> gestionarPasos({bool crearDirectamente = false}) async {
    final changed = crearDirectamente
        ? await TaskStepsScreen.createStep(context, task) != null
        : await openPage<bool>(
            context,
            TaskStepsScreen(task: task, student: widget.student),
          );
    if (!mounted) return;
    final repoState = AppScope.of(context);
    await _operar((repo) async {
      final fresh = await repo.taskWithSteps(
        task,
        student: widget.student.username,
      );
      final actualizada = esSuPropiaAgenda
          ? await repoState.savedTaskTimer(fresh)
          : fresh;
      if (!mounted) return;
      setState(() {
        task = actualizada;
        paso = paso.clamp(0, fresh.steps.isEmpty ? 0 : fresh.steps.length - 1);
        _prepararReloj();
      });
      if (changed == true) AppScope.of(context).confirm('Pasos actualizados');
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PopScope(
      canPop: !ocupado,
      child: PageShell(
        title: esSuPropiaAgenda ? 'Mis tareas' : task.title,
        subtitle: esSuPropiaAgenda ? null : _cuando,
        actions: const [],
        headerAvatar: esSuPropiaAgenda
            ? null
            : UserAvatar(user: widget.student, size: 56),
        maxContentWidth: mostrarVistaPrevia
            ? double.infinity
            : Medidas.anchoMaximo,
        fitContentToViewport: mostrarVistaPrevia,
        child: mostrarVistaPrevia
            ? _vistaPrevia(state)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error != null) Notice(error!, error: true),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.4,
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ...taskBadges(
                          task,
                          own: laCreoElAlumno,
                          viewerIsStudent: esSuPropiaAgenda,
                          showOrigin: false,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: Pantalla.letraGrande(context) ? 12 : 22),
                  _contenido(state),
                  if (!esSuPropiaAgenda && puedeCompletar)
                    const Notice(_loMarcaElAlumno),
                  SizedBox(height: Pantalla.letraGrande(context) ? 12 : 24),
                  _acciones(),
                ],
              ),
      ),
    );
  }

  /// Resumen de tarea y pasos por páginas. PagedItems comparte la navegación
  /// inferior, los indicadores y las flechas de la agenda del alumno.
  Widget _vistaPrevia(AppState state) => LayoutBuilder(
    builder: (context, viewport) {
      final conPictogramas =
          !esSuPropiaAgenda || state.access.flag('pictograms');
      final alturaDisponible = viewport.maxHeight;
      final tamanoNavegacion = (alturaDisponible * .11)
          .clamp(72.0, NavigationArrowButton.defaultSize)
          .toDouble();
      final diametroAcciones = NavigationArrowButton.heightWithCaption(
        tamanoNavegacion,
      );
      final alturaFranja = (alturaDisponible * .26)
          .clamp(180.0, 240.0)
          .toDouble();
      final separacionFranja = (alturaDisponible * .015)
          .clamp(6.0, 14.0)
          .toDouble();
      final pasosVisibles = state.access
          .number('ntasks_visible')
          .clamp(
            AccessSettings.minTasksPerAgendaPage,
            AccessSettings.maxTasksPerAgendaPage,
          )
          .toInt();

      return Column(
        children: [
          _franjaResumenTarea(conPictogramas, alto: alturaFranja),
          SizedBox(height: separacionFranja),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final anchura = constraints.maxWidth;
                final columnas =
                    ((anchura + PagedItems.gridSpacing) /
                            (_anchoMinimoPasoPreview + PagedItems.gridSpacing))
                        .floor()
                        .clamp(1, pasosVisibles)
                        .toInt();
                final anchuraTarjeta =
                    (anchura - (columnas - 1) * PagedItems.gridSpacing) /
                    columnas;
                final filas = pasos.isEmpty
                    ? 1
                    : (pasosVisibles / columnas).ceil();
                // Las tarjetas aprovechan el alto disponible sin forzar scroll
                // en tablets. La reserva coincide con las flechas rotuladas y
                // el espacio previo que añade PagedItems.
                final reservaInferior =
                    diametroAcciones + PagedItems.bottomNavigationSpacing;
                final altoMaximoTarjeta = math
                    .max(
                      0.0,
                      math.min(
                        360.0,
                        (constraints.maxHeight - reservaInferior) / filas,
                      ),
                    )
                    .toDouble();
                final altoMinimoTarjeta = math.min(80.0, altoMaximoTarjeta);
                final altoTarjeta = (anchuraTarjeta * 1.08)
                    .clamp(altoMinimoTarjeta, altoMaximoTarjeta)
                    .toDouble();
                final cards = [
                  for (var index = 0; index < pasos.length; index++)
                    _tarjetaPasoPreview(
                      paso: pasos[index],
                      orden: index + 1,
                      conPictogramas: conPictogramas,
                      alto: altoTarjeta,
                    ),
                ];
                return PagedItems<Widget>(
                  items: cards,
                  builder: (card) => card,
                  pageSize: pasosVisibles,
                  grid: true,
                  gridAlignment: WrapAlignment.center,
                  maxColumns: pasosVisibles,
                  pageContentAlignment: Alignment.topCenter,
                  minCardWidth: _anchoMinimoPasoPreview,
                  fillGridWidth: true,
                  gridItemHeight: altoTarjeta,
                  bottomNavigation: true,
                  bottomNavigationAlwaysVisible: true,
                  bottomAction: esSuPropiaAgenda
                      ? _accionesDeVistaPrevia(
                          diametro: diametroAcciones,
                          conPictogramas: conPictogramas,
                        )
                      : _accionesDeVistaPreviaAcompanante(
                          diametro: diametroAcciones,
                        ),
                  bottomNavigationButtonSize: tamanoNavegacion,
                  bottomActionWidthFactor: .24,
                  bottomActionMinWidth: diametroAcciones * 2 + 8,
                  bottomActionMaxWidth: diametroAcciones * 2 + 8,
                  bottomPreviousLabel: 'Pasos anteriores',
                  bottomNextLabel: 'Pasos siguientes',
                  bottomNavigationCaptions: true,
                  // La navegación por los pasos queda indicada por las flechas;
                  // no mostramos contador ni cuadrados en esta vista previa.
                  showPageIndicator: false,
                  showPageDots: false,
                  adaptPageSizeToTextScale: false,
                  empty: '',
                  emptyContent: pasos.isEmpty ? _tarjetaSinPasos() : null,
                );
              },
            ),
          ),
        ],
      );
    },
  );

  /// La franja superior conserva el resumen habitual. En el área inferior se
  /// muestra una tarjeta vacía con «Sin pasos», sin crear una página de aviso.
  Widget _tarjetaSinPasos() => LayoutBuilder(
    builder: (context, constraints) {
      final alto = (constraints.maxHeight * .5)
          .clamp(0.0, constraints.maxHeight)
          .toDouble();
      return Center(
        child: SizedBox(
          width: double.infinity,
          height: alto,
          child: Card(
            child: Center(
              child: Semantics(
                label: 'Sin pasos',
                child: Text(
                  'Sin pasos',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _franjaResumenTarea(bool conPictogramas, {required double alto}) {
    return SizedBox(
      height: alto,
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(Pantalla.letraGrande(context) ? 10 : 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final ladoMaximo = (constraints.maxHeight * .9)
                  .clamp(48.0, 132.0)
                  .toDouble();
              final lado = (constraints.maxWidth * .14)
                  .clamp(48.0, ladoMaximo)
                  .toDouble();
              final diametroMaximoTiempo = (constraints.maxWidth * .20)
                  .clamp(72.0, 128.0)
                  .toDouble();
              final diametroTiempo = (alto * .55)
                  .clamp(72.0, diametroMaximoTiempo)
                  .toDouble();
              final anchoTiempo = (constraints.maxWidth * .24)
                  .clamp(diametroTiempo + 16, 200.0)
                  .toDouble();
              return Row(
                children: [
                  SizedBox(
                    width: lado,
                    height: lado,
                    child: conPictogramas
                        ? ContentPicture(
                            bytes: task.image,
                            imageUrl: task.imageUrl,
                            alt: task.imageAlt,
                            pictogramId: task.pictogramId,
                            icon: taskIcon(task.title),
                            size: lado,
                          )
                        : const SizedBox.shrink(),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          task.title,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: anchoTiempo,
                    child: _informacionTemporal(diametro: diametroTiempo),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _informacionTemporal({required double diametro}) => Align(
    alignment: Alignment.centerRight,
    child: _reloj(diameter: diametro),
  );

  Widget _tarjetaPasoPreview({
    required TaskStep paso,
    required int orden,
    required bool conPictogramas,
    double? alto,
  }) => Semantics(
    container: true,
    label: 'Paso $orden: ${paso.displayTitle}',
    child: ExcludeSemantics(
      child: SizedBox(
        height: alto,
        child: Card(
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    if (conPictogramas)
                      Expanded(
                        child: Center(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final lado = constraints.biggest.shortestSide
                                  .clamp(56.0, 190.0)
                                  .toDouble();
                              return ContentPicture(
                                bytes: paso.image,
                                imageUrl: paso.imageUrl,
                                alt: paso.imageAlt,
                                pictogramId: paso.pictogramId,
                                icon: taskIcon(paso.displayTitle),
                                size: lado,
                              );
                            },
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        paso.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$orden',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _botonIniciarVistaPrevia({
    required double diametro,
    required bool conPictogramas,
  }) {
    final texto = pausada ? 'Reanudar tarea' : 'Empezar tarea';
    final puedeIniciar =
        (puedeArrancar || pausada) &&
        horarioDeInicioPermitido &&
        !inicioBloqueado;
    final habilitado = puedeIniciar && !ocupado && !cargandoTemporizador;
    return Semantics(
      button: true,
      label: texto,
      hint: !horarioDeInicioPermitido
          ? 'Solo puedes empezar tareas entre las 09:00 y las 23:00.'
          : inicioBloqueado
          ? 'No se puede iniciar esta tarea ahora.'
          : null,
      enabled: habilitado && !botonInicioEnError,
      onTap: habilitado && !botonInicioEnError ? arrancar : null,
      child: ExcludeSemantics(
        child: IconButton.filled(
          tooltip: texto,
          onPressed: habilitado && !botonInicioEnError ? arrancar : null,
          icon: const Icon(Icons.play_arrow, size: 44),
          style: IconButton.styleFrom(
            minimumSize: Size(diametro, diametro),
            fixedSize: Size(diametro, diametro),
            shape: const CircleBorder(),
            backgroundColor: botonInicioEnError || inicioBloqueado
                ? Theme.of(context).colorScheme.error
                : null,
            foregroundColor: botonInicioEnError || inicioBloqueado
                ? Theme.of(context).colorScheme.onError
                : null,
          ),
        ),
      ),
    );
  }

  Widget _accionesDeVistaPrevia({
    required double diametro,
    required bool conPictogramas,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (puedeAnadirPaso)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            button: true,
            label: 'Añadir un paso',
            enabled: !ocupado,
            onTap: ocupado ? null : _agregarPasoDelBanco,
            child: ExcludeSemantics(
              child: IconButton.filled(
                onPressed: ocupado ? null : _elegirComoAnadirPaso,
                tooltip: 'Añadir un paso',
                icon: const Icon(Icons.add, size: 34),
                style: IconButton.styleFrom(
                  minimumSize: Size(diametro, diametro),
                  fixedSize: Size(diametro, diametro),
                  shape: const CircleBorder(),
                ),
              ),
            ),
          ),
        ),
      _botonIniciarVistaPrevia(
        diametro: diametro,
        conPictogramas: conPictogramas,
      ),
    ],
  );

  /// La persona adulta puede revisar los pasos y entrar a editarlos cuando el
  /// repositorio autoriza la tarea. El «+» ofrece crear un paso o elegirlo del
  /// banco; el lápiz abre la gestión y ordenación de los pasos existentes.
  Widget _accionesDeVistaPreviaAcompanante({required double diametro}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (puedeCrearPasoEnTarea)
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Semantics(
            button: true,
            label: 'Añadir un paso a la tarea',
            enabled: !ocupado,
            child: ExcludeSemantics(
              child: IconButton.filled(
                tooltip: 'Añadir un paso',
                onPressed: ocupado ? null : _elegirComoAnadirPaso,
                icon: const Icon(Icons.add, size: 34),
                style: IconButton.styleFrom(
                  minimumSize: Size(diametro, diametro),
                  fixedSize: Size(diametro, diametro),
                  shape: const CircleBorder(),
                ),
              ),
            ),
          ),
        ),
      Tooltip(
        message: puedeGestionarPasosAdulto
            ? 'Editar pasos'
            : 'No puedes editar los pasos de esta tarea',
        child: Semantics(
          button: true,
          enabled: puedeGestionarPasosAdulto && !ocupado,
          label: puedeGestionarPasosAdulto
              ? 'Editar los pasos de la tarea'
              : 'No puedes editar los pasos de esta tarea',
          child: ExcludeSemantics(
            child: IconButton.filled(
              onPressed: !puedeGestionarPasosAdulto || ocupado
                  ? null
                  : gestionarPasos,
              icon: const Icon(Icons.edit_outlined, size: 28),
              style: IconButton.styleFrom(
                minimumSize: Size(diametro, diametro),
                fixedSize: Size(diametro, diametro),
                shape: const CircleBorder(),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  /// La cuenta atrás con su botón de pausa debajo: pausar es cosa del reloj,
  /// no una de las dos salidas de la tarea.
  Widget _reloj({double? diameter}) {
    final context = this.context;
    final muestraPausa = task.status == TaskStatus.inProgress;
    final preferido = diameter ?? (Pantalla.letraGrande(context) ? 96 : 112);
    // El texto de pausa y el botón pueden crecer con el tamaño de letra. El
    // ajuste de escala solo entra cuando la altura disponible no alcanza.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TaskCountdown(
            timer: reloj!,
            paused: pausada,
            showTime: tiempoEnNumeros,
            diameter: preferido,
          ),
          if (muestraPausa) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: ocupado || cargandoTemporizador ? null : pausar,
              icon: const Icon(Icons.pause),
              label: const Text('Pausar tarea'),
            ),
          ],
        ],
      ),
    );
  }

  /// Se mantiene toda la anchura para la instrucción, también en móvil.
  Widget _contenido(AppState state) {
    final conPictograma = !esSuPropiaAgenda || state.access.flag('pictograms');
    final puedeEscuchar = !esSuPropiaAgenda || state.access.flag('talkback');
    return Semantics(
      key: contenidoKey,
      container: true,
      liveRegion: true,
      child: _TarjetaDeInstrucciones(
        contador: pasoActual == null || !muestraElPaso
            ? null
            : 'Paso ${paso + 1} de ${pasos.length}',
        titulo: _tituloDelPaso,
        texto: _textoDelContenido,
        imagen: (muestraElPaso ? pasoActual?.image : null) ?? task.image,
        // La imagen propia del paso que se está viendo y, si ese paso no
        // tiene, la de la tarea entera: el apoyo nunca desaparece por cambiar
        // de paso.
        imagenUrl:
            (muestraElPaso ? pasoActual?.imageUrl : null) ?? task.imageUrl,
        textoDeLaImagen:
            (muestraElPaso ? pasoActual?.imageAlt : null) ?? task.imageAlt,
        icono: taskIcon(task.title),
        conPictograma: conPictograma,
        escuchar: puedeEscuchar ? _textoParaEscuchar : null,
        reloj: relojVisible ? _reloj() : null,
        pictograma:
            (muestraElPaso ? pasoActual?.pictogramId : null) ??
            task.pictogramId,
      ),
    );
  }

  String get _tituloDelPaso {
    if (pasoActual == null || !muestraElPaso) return '¿Qué hay que hacer?';
    final titulo = pasoActual!.displayTitle;
    return titulo.isEmpty ? 'Paso ${paso + 1}' : titulo;
  }

  bool get hayPasoSiguiente => paso < pasos.length - 1;

  void cambiarPaso(int destino) {
    if (ocupado || pausada || destino < 0 || destino >= pasos.length) return;
    setState(() => paso = destino);
    _recordarPaso();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final contenido = contenidoKey.currentContext;
      if (mounted && contenido != null) {
        Scrollable.ensureVisible(
          contenido,
          alignment: 0.1,
          duration: const Duration(milliseconds: 180),
        );
      }
    });
  }

  String get _textoDelContenido {
    final texto = muestraElPaso
        ? (pasoActual?.description ?? task.description)
        : task.description;
    if (texto.trim().isNotEmpty) return texto;
    return 'Realiza la actividad indicada en el título: ${task.title}.';
  }

  String get _cuando {
    final fecha = DateFormat('EEEE d MMMM', 'es').format(task.date);
    return '$fecha · ${task.duration} min';
  }

  String get _textoParaEscuchar {
    final titulo = pasoActual == null ? task.title : _tituloDelPaso;
    return '$titulo. $_textoDelContenido';
  }

  /// Alto de los dos botones del alumno: el mismo para los dos, que es lo que
  /// los vuelve una elección y no una sugerencia con una salida de emergencia.
  double get _altoBoton =>
      MediaQuery.sizeOf(context).height < Pantalla.altoHolgado ? 72 : 88;

  Widget _acciones() => ScreenActions(
    topPadding: 0,
    symmetric: esSuPropiaAgenda,
    secondary: [
      // Recorrer y gestionar los pasos es cosa de quien acompaña. En la
      // pantalla del alumno estorba: con cuatro botones más alrededor, decir
      // «he hecho este paso» deja de ser lo evidente que tiene que ser.
      if (porPasos && !esSuPropiaAgenda)
        OutlinedButton.icon(
          onPressed: ocupado || pausada || paso == 0
              ? null
              : () => cambiarPaso(paso - 1),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Paso anterior'),
        ),
      if (!esSuPropiaAgenda &&
          (AppScope.of(context).repository.canCreateTaskSteps(task) ||
              AppScope.of(context).repository.canEditTaskSteps(task) ||
              AppScope.of(context).repository.canDeleteTaskSteps(task)))
        OutlinedButton.icon(
          onPressed: ocupado ? null : gestionarPasos,
          icon: const Icon(Icons.edit_note),
          label: const Text('Pasos de la tarea'),
        ),
      if (porPasos && !esSuPropiaAgenda)
        OutlinedButton.icon(
          onPressed: ocupado || pausada ? null : verLosPasos,
          icon: const Icon(Icons.list_alt_outlined),
          label: const Text('Ver los pasos'),
        ),
      if (puedeAgregarPasoDelBanco && !mostrarVistaPrevia)
        OutlinedButton.icon(
          onPressed: ocupado ? null : _agregarPasoDelBanco,
          icon: const Icon(Icons.add_task_outlined),
          label: const Text('Añadir paso del banco'),
        ),
      if (puedeAplazar)
        OutlinedButton.icon(
          onPressed: ocupado ? null : marcarNoCompletada,
          icon: const Icon(Icons.event_repeat_outlined),
          label: const Text('Hoy no he podido'),
          style: OutlinedButton.styleFrom(minimumSize: Size(0, _altoBoton)),
        ),
      // La alternativa es de la tarea, no de cada paso: por eso vive aquí.
      if (alternativa != null)
        OutlinedButton.icon(
          onPressed: ocupado ? null : () => _irA(alternativa!),
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Hacer la tarea alternativa'),
        ),
    ],
    primary: puedeArrancar
        ? FilledButton.icon(
            onPressed:
                ocupado || cargandoTemporizador || !horarioDeInicioPermitido
                ? null
                : arrancar,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar tarea'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : pausada
        ? FilledButton.icon(
            onPressed:
                ocupado || cargandoTemporizador || !horarioDeInicioPermitido
                ? null
                : arrancar,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Reanudar tarea'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : marcaPasos && !pasoActualHecho && !task.completed
        ? FilledButton.icon(
            onPressed: ocupado ? null : marcarPasoHecho,
            icon: const Icon(Icons.check),
            label: const Text('He hecho este paso'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : puedeDarPorTerminada
        ? FilledButton.icon(
            onPressed: ocupado ? null : darPorTerminada,
            icon: const Icon(Icons.check),
            label: const Text('He terminado la tarea'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : hayPasoSiguiente
        ? FilledButton.icon(
            onPressed: ocupado ? null : () => cambiarPaso(paso + 1),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Siguiente paso'),
          )
        : pasoActual != null
        ? FilledButton.icon(
            onPressed: ocupado ? null : () => Navigator.maybePop(context),
            icon: const Icon(Icons.check),
            label: const Text('Volver a las tareas'),
          )
        : null,
  );

  static const _noDaTiempo =
      'Ahora no da tiempo de hacerla: te toca la siguiente tarea. '
      'Esta se queda pendiente.';
  static const _fueraDelHorarioDeInicio =
      'Solo puedes empezar tareas entre las 09:00 y las 23:00.';
  static const _loMarcaElAlumno =
      'Puedes consultar la tarea. El alumno la marca como terminada desde su sesión.';
}

class _TarjetaDeInstrucciones extends StatelessWidget {
  const _TarjetaDeInstrucciones({
    required this.titulo,
    required this.texto,
    required this.icono,
    required this.conPictograma,
    this.imagen,
    this.imagenUrl,
    this.textoDeLaImagen,
    this.escuchar,
    this.contador,
    this.reloj,
    this.pictograma,
  });

  final String titulo;
  final String? contador;
  final String texto;
  final IconData icono;
  final bool conPictograma;
  final Uint8List? imagen;

  /// Imagen de apoyo visual propia del paso o de la tarea, y el texto que la
  /// describe para quien no la ve.
  final String? imagenUrl;
  final String? textoDeLaImagen;

  /// Texto que lee el botón de escuchar; `null` si la sesión no lo tiene.
  final String? escuchar;

  /// Cuenta atrás de la tarea, en la esquina de la tarjeta: el tiempo que
  /// queda se lee a la vez que lo que hay que hacer.
  final Widget? reloj;

  /// Pictograma de ARASAAC del paso que se está viendo o, si no tiene, el de
  /// la tarea entera.
  final int? pictograma;

  @override
  Widget build(BuildContext context) {
    final escala = Pantalla.escalaDeTexto(context);
    final apretado = Pantalla.letraGrande(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(apretado ? 16 : 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (reloj != null || conPictograma) ...[
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ?reloj,
                  if (reloj != null && conPictograma)
                    SizedBox(height: apretado ? 10 : 16),
                  if (conPictograma)
                    ContentPicture(
                      bytes: imagen,
                      imageUrl: imagenUrl,
                      alt: textoDeLaImagen,
                      pictogramId: pictograma,
                      icon: icono,
                      size: apretado ? 96 : 150,
                    ),
                ],
              ),
              SizedBox(width: apretado ? 14 : 22),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // El encabezado no crece tanto como el texto: lo que hay que
                  // poder leer es la explicación, no el rótulo.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final encabezado = Semantics(
                          header: true,
                          child: Text(
                            titulo,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        );
                        if (contador == null) return encabezado;
                        final posicion = Text(
                          contador!,
                          style: Theme.of(context).textTheme.titleMedium,
                        );
                        if (constraints.maxWidth >= 500) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: encabezado),
                              const SizedBox(width: 16),
                              posicion,
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            posicion,
                            const SizedBox(height: 8),
                            encabezado,
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(height: apretado ? 6 : 10),
                  // El texto que lee el alumno no se estira a lo ancho de una
                  // tablet apaisada: una línea de cien caracteres se pierde al
                  // volver al renglón siguiente.
                  // El ancho cómodo de lectura se mide en caracteres, no en
                  // píxeles: si la letra es el doble de grande, la línea puede
                  // ser el doble de larga sin dejar de ser la misma frase.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: Pantalla.anchoDeLectura * escala,
                    ),
                    child: Text(
                      texto,
                      style: const TextStyle(fontSize: 19, height: 1.6),
                    ),
                  ),
                  if (escuchar != null) ...[
                    SizedBox(height: apretado ? 10 : 18),
                    SpeechButton(text: escuchar!),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
