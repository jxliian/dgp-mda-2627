// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Para pictogramas futuros (ARASAAC), facilitar su integración con recursos compartidos; no llamar la API desde cada pantalla.

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../models/task_timer.dart';
import '../ui/widgets/task_countdown.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'task_done_screen.dart';
import 'task_steps_screen.dart';

/// Ejecución de la tarea: muestra un único paso, empezando por el primero.
/// La consulta de todos los pasos y su gestión se abren de forma explícita.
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
  late AgendaTask task;
  TaskTimer? reloj;
  bool pasoRecuperado = false;
  bool cargandoTemporizador = true;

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
  }

  void _prepararReloj() {
    reloj?.dispose();
    reloj = TaskTimer(
      task.duration * 60,
      remainingSeconds: task.remainingSeconds,
      startedAt: !task.finished && task.status == TaskStatus.inProgress
          ? task.startedAt
          : null,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final conNumeros =
        esSuPropiaAgenda && AppScope.of(context).access.flag('timebar');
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

  /// La tarea se pone en marcha desde esta pantalla. Hace falta que sea su
  /// agenda y que la tarea tenga duración: sin duración no hay reloj y no hay
  /// nada que arrancar. El ajuste del alumno no decide esto, solo si el aro
  /// lleva el tiempo escrito dentro.
  bool get hayQueIniciar => esSuPropiaAgenda && task.timed;

  /// Queda por empezar: ni terminada, ni aplazada, ni ya en marcha.
  bool get puedeArrancar =>
      hayQueIniciar && !task.finished && !task.notCompleted && !iniciada;

  /// El paso se enseña al poner la tarea en marcha. Donde no hay nada que
  /// iniciar ---otra persona mirando, o un alumno sin temporizador--- se ve
  /// desde el principio, que es como estaba antes.
  bool get muestraElPaso => !hayQueIniciar || iniciada || task.finished;

  /// El reloj solo aparece si la tarea tiene duración; antes de empezar
  /// enseña el tiempo entero.
  bool get relojVisible => hayQueIniciar && !task.finished;

  /// El alumno va diciendo qué pasos ha hecho, y solo cuando están todos
  /// aparece el botón de terminar. Una tarea de un solo paso es la tarea misma:
  /// ahí no se marca el paso por separado.
  bool get marcaPasos =>
      esSuPropiaAgenda && puedeCompletar && porPasos && muestraElPaso;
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
      !task.finished &&
      (!porPasos || task.canComplete);

  /// Rendirse con la tarea del día: se repite mañana.
  bool get puedeAplazar =>
      esSuPropiaAgenda &&
      puedeCompletar &&
      !task.finished &&
      !task.notCompleted;

  /// Las tareas de aula se gestionan desde el aula. Las individuales las
  /// elimina su alumno (si tiene permiso) o quien le acompaña.
  bool get puedeEliminar {
    if (esDeAula) return false;
    if (!esSuPropiaAgenda) return true;
    return laCreoElAlumno && AppScope.of(context).access.flag('task_mod');
  }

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
    Future<void> Function(AutovidaRepository repositorio) accion,
  ) async {
    if (ocupado) return;
    setState(() {
      ocupado = true;
      error = null;
    });
    try {
      await accion(AppScope.of(context).repository);
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  /// Pone la tarea en marcha: arranca su temporizador y deja a la vista el
  /// paso por el que el servidor dice que toca empezar.
  Future<void> arrancar() => _operar((repositorio) async {
    if (!relojEnElServidor) return _relojLocal(running: true);
    final run = await repositorio.resumeTask(widget.student.username, task);
    if (!mounted) return;
    setState(() {
      task = run.task;
      final destino = pasos.indexWhere((p) => p.id == run.currentStepId);
      paso = destino >= 0 ? destino : _pasoQueFalta;
      // El servidor puede negarse a arrancarla si su tiempo se come la tarea
      // siguiente: entonces sigue pendiente y hay que contárselo.
      error = run.skipped ? _noDaTiempo : null;
      _prepararReloj();
    });
    _recordarPaso();
  });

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

  Future<void> darPorTerminada() => _operar((repositorio) async {
    var actual = task;
    // Sin pasos que marcar, dar la tarea por terminada es cumplir con su único
    // paso: el servidor no acepta completarla hasta que esté cumplido.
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

  Future<void> eliminar() async {
    final confirmado = await confirmDelete(
      context,
      'Eliminar tarea',
      'Se retirará «${task.title}» de la agenda de ${widget.student.displayName}.',
    );
    if (!confirmado || !mounted) return;
    await _operar((repositorio) async {
      await repositorio.deleteTask(widget.student.username, task);
      if (mounted) Navigator.pop(context, true);
    });
  }

  Future<void> gestionarPasos() async {
    final changed = await openPage<bool>(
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
        title: task.title,
        subtitle: _cuando,
        actions: const [],
        headerAvatar: esSuPropiaAgenda
            ? null
            : UserAvatar(user: widget.student, size: 56),
        child: Column(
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
                  ),
                ],
              ),
            ),
            SizedBox(height: Pantalla.letraGrande(context) ? 12 : 22),
            _contenido(state),
            if (esSuPropiaAgenda && task.finished)
              const Notice(_yaEstaHecha)
            else if (esSuPropiaAgenda && task.notCompleted)
              const Notice(_seQuedaParaManana),
            if (!esSuPropiaAgenda && puedeCompletar)
              const Notice(_loMarcaElAlumno),
            if (esDeAula) Notice(_seGestionaEnElAula(task.className!)),
            SizedBox(height: Pantalla.letraGrande(context) ? 12 : 24),
            _acciones(),
          ],
        ),
      ),
    );
  }

  /// La cuenta atrás con su botón de pausa debajo: pausar es cosa del reloj,
  /// no una de las dos salidas de la tarea.
  Widget _reloj() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TaskCountdown(
        timer: reloj!,
        paused: pausada,
        showTime: tiempoEnNumeros,
        diameter: Pantalla.letraGrande(context) ? 96 : 112,
      ),
      if (task.status == TaskStatus.inProgress) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: ocupado || cargandoTemporizador ? null : pausar,
          icon: const Icon(Icons.pause),
          label: const Text('Pausar tarea'),
        ),
      ],
    ],
  );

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
    final titulo = pasoActual!.title.trim();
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
    final hora = task.startHour?.substring(0, 5) ?? 'Sin hora fija';
    return '$fecha · $hora · ${task.duration} min';
  }

  String get _textoParaEscuchar {
    final titulo = pasoActual == null ? task.title : _tituloDelPaso;
    return '$titulo. $_textoDelContenido';
  }

  /// Alto de los dos botones del alumno: el mismo para los dos, que es lo que
  /// los vuelve una elección y no una sugerencia con una salida de emergencia.
  double get _altoBoton =>
      MediaQuery.of(context).size.height < Pantalla.altoHolgado ? 72 : 88;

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
            onPressed: ocupado || cargandoTemporizador ? null : arrancar,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Empezar tarea'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : pausada
        ? FilledButton.icon(
            onPressed: ocupado || cargandoTemporizador ? null : arrancar,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Reanudar tarea'),
            style: FilledButton.styleFrom(minimumSize: Size(0, _altoBoton)),
          )
        : marcaPasos && !pasoActualHecho && !task.finished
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
    destructive: puedeEliminar
        ? OutlinedButton.icon(
            onPressed: ocupado ? null : eliminar,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar tarea'),
          )
        : null,
  );

  static const _noDaTiempo =
      'Ahora no da tiempo de hacerla: te toca la siguiente tarea. Esta se '
      'queda pendiente.';
  static const _yaEstaHecha =
      'Ya la has terminado. Mañana ya no te aparecerá en tus tareas.';
  static const _seQuedaParaManana =
      'Esta tarea se ha quedado sin terminar. Mañana la tendrás otra vez en '
      'tus tareas.';
  static const _loMarcaElAlumno =
      'Puedes consultar la tarea. El alumno la marca como terminada desde su sesión.';
  static String _seGestionaEnElAula(String aula) =>
      'Es una tarea de toda el aula. Se modifica o elimina desde las tareas de $aula.';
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
