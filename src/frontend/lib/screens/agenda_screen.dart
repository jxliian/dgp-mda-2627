// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con semántica y controles
// táctiles amplios, diseño responsive para tablets y sin scroll evitable,
// coherencia visual, posiciones estables, reutilización y hardcodeo mínimo.
// Usa pictogramas ARASAAC desde el catálogo compartido, nunca desde esta vista.

import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../models/class_recess.dart';
import '../models/school_schedule.dart';
import '../models/validation.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import '../ui/widgets/agenda_edge_marker.dart';
import 'days_screen.dart';
import 'task_detail_screen.dart';
import 'task_editor_screen.dart';
import 'accessibility_settings_menu_screen.dart';
import 'predefined_catalog_screen.dart';

typedef _SeleccionFiltrosAgenda = ({
  String estado,
  String? clase,
  UserRole? creador,
});

/// Agenda de un alumno para un día: la ve él mismo o quien le acompaña.
///
/// Las tareas ocupan el centro de la pantalla. Todo lo demás ---elegir día,
/// la foto, inicio, ajustes y salir--- vive en la única barra de arriba.
class AgendaScreen extends StatefulWidget {
  const AgendaScreen({
    super.key,
    required this.student,
    this.isHomeScreen = false,
    this.initialDay,
  });

  final AppUser student;
  final bool isHomeScreen;

  /// Día que se abre. Sin indicar nada, hoy.
  final DateTime? initialDay;

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  static const _ultimaHoraAgendaAlumno = SchoolSchedule.bedtimeHour - 1;
  static const _anchoMinimoColumnaVisual = 160.0;
  static const _separacionColumnasVisuales = 18.0;
  static const _altoEspacioAhora = 24.0;
  static const _reservaInferiorAgendaVisual = 132.0;

  static const _filtros = [
    'Todas',
    'Pendientes',
    'Sin terminar',
    'Completadas',
  ];

  late DateTime dia = widget.initialDay ?? DateTime.now();
  late DateTime _instanteEntradaAgenda = DateTime.now();
  late DateTime _ahora = DateTime.now();
  Timer? _relojActual;
  String filtro = _filtros.first;
  String? claseFiltrada;
  UserRole? creadorFiltrado;
  Future<String?>? claseDelAlumno;
  int revision = 0;
  int? tareaAEnfocar;
  String? aviso;
  int _generacionFoco = 0;

  /// Vuelve a situar la agenda en la hora actual, o en una tarea recién creada.
  /// La clave del paginador cambia para que también se reinicie su página local.
  void _registrarEntradaAgenda({int? tareaCreadaId}) {
    final ahora = DateTime.now();
    _instanteEntradaAgenda = _ahora = ahora;
    _programarActualizacionDelReloj(ahora);
    tareaAEnfocar = tareaCreadaId;
    _generacionFoco++;
    revision++;
    aviso = null;
  }

  @override
  void initState() {
    super.initState();
    final ahora = DateTime.now();
    _ahora = ahora;
    _instanteEntradaAgenda = ahora;
    _programarActualizacionDelReloj(ahora);
  }

  void _programarActualizacionDelReloj(DateTime ahora) {
    _relojActual?.cancel();
    final hastaElSiguienteMinuto = Duration(
      seconds: 60 - ahora.second,
      milliseconds: -ahora.millisecond,
    );
    _relojActual = Timer(hastaElSiguienteMinuto, () {
      if (!mounted) return;
      setState(() => _ahora = DateTime.now());
      _relojActual = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() => _ahora = DateTime.now());
      });
    });
  }

  @override
  void dispose() {
    _relojActual?.cancel();
    super.dispose();
  }

  AgendaFilters get filtros => AgendaFilters(
    finished: switch (filtro) {
      'Pendientes' => false,
      'Sin terminar' => false,
      'Completadas' => true,
      _ => null,
    },
    className: claseFiltrada,
    creatorRole: creadorFiltrado,
  );

  /// La sesión es la del propio alumno (y no la de quien le acompaña).
  bool get esSuPropiaAgenda => AppScope.of(context).student;

  AccessSettings get ajustes =>
      esSuPropiaAgenda ? AppScope.of(context).access : widget.student.access;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    claseDelAlumno ??= AppScope.of(
      context,
    ).repository.classOf(widget.student.username);
  }

  Future<void> crearTarea({String? horaFija}) async {
    final resultado = await openPage<TaskEditorResult>(
      context,
      TaskEditorScreen(
        student: widget.student,
        date: dia,
        initialTime: horaFija == null ? null : _horaComoReloj(horaFija),
        lockInitialTime: horaFija != null,
      ),
    );
    if (mounted) {
      setState(() {
        _registrarEntradaAgenda(
          tareaCreadaId: resultado?.changed == true ? resultado?.taskId : null,
        );
      });
    }
  }

  Future<void> _abrirBancoDeTareas({String? horaFija}) async {
    if (esSuPropiaAgenda &&
        !ajustes.flag('task_mod') &&
        ajustes.flag('predefined_tasks')) {
      return;
    }
    final repositorio = AppScope.of(context).repository;
    if (!repositorio.canReadPredefinedTasks ||
        !repositorio.canAddPredefinedTasks) {
      await _mostrarErrorBanco(
        'El banco de tareas no está disponible en este servidor.',
      );
      return;
    }
    final plantilla = await openPage<PredefinedTaskTemplate>(
      context,
      PredefinedCatalogScreen<PredefinedTaskTemplate>(
        title: 'Elige una tarea',
        loadItems: repositorio.predefinedTasks,
        emptyMessage: 'Todavía no hay tareas en el banco.',
      ),
    );
    if (mounted) setState(_registrarEntradaAgenda);
    if (plantilla == null || !mounted) return;

    try {
      var agendaActual = await repositorio.agenda(widget.student.username, dia);
      if (!mounted) return;
      String? horaElegida = horaFija;
      final rolCreador = esSuPropiaAgenda
          ? UserRole.student
          : AppScope.of(context).user!.role;
      if (horaElegida == null) {
        final primeraHoraPermitida = rolCreador == UserRole.staff
            ? SchoolSchedule.startMinute
            : SchoolSchedule.endMinute;
        final limiteHorario = rolCreador == UserRole.staff
            ? SchoolSchedule.endMinute
            : SchoolSchedule.bedtimeMinute;
        final horasDisponibles = <TimeOfDay>[
          for (
            var minuto = primeraHoraPermitida;
            minuto < limiteHorario;
            minuto += 15
          )
            if (scheduleError(
                      rolCreador,
                      _horaDesdeMinutos(minuto),
                      plantilla.duration,
                    ) ==
                    null &&
                !_seSolapaConAgenda(minuto, plantilla.duration, agendaActual))
              TimeOfDay(hour: minuto ~/ 60, minute: minuto % 60),
        ];
        if (horasDisponibles.isEmpty) {
          await _mostrarErrorBanco(
            'No hay una hora libre dentro del horario permitido para esta tarea.',
          );
          return;
        }
        final ahora = DateTime.now();
        final elegida = await showQuarterHourPicker(
          context,
          initialTime: TimeOfDay(hour: ahora.hour, minute: ahora.minute),
          allowedTimes: horasDisponibles,
        );
        if (elegida == null || !mounted) return;
        horaElegida = _horaDesdeMinutos(elegida.hour * 60 + elegida.minute);
      }

      final errorHorario = scheduleError(
        rolCreador,
        horaElegida,
        plantilla.duration,
      );
      if (errorHorario != null) {
        await _mostrarErrorBanco(errorHorario);
        return;
      }
      // Se actualiza la agenda tras elegir la hora para detectar cambios
      // recientes antes de enviar la asignación al backend.
      agendaActual = await repositorio.agenda(widget.student.username, dia);
      if (_seSolapaConAgenda(
        _minutosDesdeHora(horaElegida),
        plantilla.duration,
        agendaActual,
      )) {
        await _mostrarErrorBanco(
          'Esta tarea se solaparía con otra de tu agenda. Elige otra hora.',
        );
        return;
      }
      final tareaCreada = await repositorio.addPredefinedTask(
        widget.student.username,
        plantilla,
        dia,
        startHour: horaElegida,
      );
      if (mounted) {
        setState(() {
          _registrarEntradaAgenda(tareaCreadaId: tareaCreada.id);
        });
      }
    } on Object catch (error) {
      if (mounted) await _mostrarErrorBanco(error.toString());
    }
  }

  String _horaDesdeMinutos(int minuto) =>
      '${(minuto ~/ 60).toString().padLeft(2, '0')}:${(minuto % 60).toString().padLeft(2, '0')}';

  int _minutosDesdeHora(String? hora) {
    final parsed = _horaComoReloj(hora);
    return parsed == null ? 0 : parsed.hour * 60 + parsed.minute;
  }

  bool _seSolapaConAgenda(
    int startMinute,
    int duration,
    List<AgendaTask> tasks,
  ) => tasks.any((task) {
    if (task.notCompleted) return false;
    final otherStart = _minutoDeInicio(task);
    if (otherStart >= 24 * 60) return false;
    final otherEnd = otherStart + task.duration;
    return startMinute < otherEnd && otherStart < startMinute + duration;
  });

  Future<void> _mostrarErrorBanco(String mensaje) => showAppErrorDialog(
    context,
    title: 'No se pudo añadir la tarea',
    message: mensaje,
    actionLabel: 'Entendido',
    actionIcon: Icons.check_outlined,
    onAction: () => Navigator.of(context).pop(),
  );

  Future<void> _elegirAccionDeCrear({String? horaFija}) async {
    final repositorio = AppScope.of(context).repository;
    final bancoDisponible =
        repositorio.canReadPredefinedTasks && repositorio.canAddPredefinedTasks;
    if (esSuPropiaAgenda && !ajustes.flag('task_mod')) {
      if (bancoDisponible) await _abrirBancoDeTareas(horaFija: horaFija);
      return;
    }
    if (!bancoDisponible) {
      await crearTarea(horaFija: horaFija);
      return;
    }
    final accion = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        final pantalla = MediaQuery.sizeOf(dialogContext);
        final lado = math
            .min(
              320.0,
              math.min((pantalla.width - 120) / 2, pantalla.height - 200),
            )
            .clamp(96.0, 320.0)
            .toDouble();
        final theme = Theme.of(dialogContext);
        return Dialog(
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Añadir una tarea',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _opcionCrearTarea(
                        dialogContext,
                        lado: lado,
                        concepto: 'crear_tarea',
                        icono: Icons.edit_outlined,
                        etiqueta: 'Crear',
                        resultado: false,
                      ),
                      const SizedBox(width: 20),
                      _opcionCrearTarea(
                        dialogContext,
                        lado: lado,
                        concepto: 'banco_tareas',
                        icono: Icons.collections_bookmark_outlined,
                        etiqueta: 'Banco',
                        resultado: true,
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
    if (accion == true && mounted) {
      await _abrirBancoDeTareas(horaFija: horaFija);
    }
    if (accion == false && mounted) await crearTarea(horaFija: horaFija);
  }

  Widget _opcionCrearTarea(
    BuildContext dialogContext, {
    required double lado,
    required String concepto,
    required IconData icono,
    required String etiqueta,
    required bool resultado,
  }) => Semantics(
    button: true,
    label: etiqueta,
    onTap: () => Navigator.of(dialogContext).pop(resultado),
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: lado,
      child: Material(
        color: Theme.of(dialogContext).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
          side: const BorderSide(color: Paleta.trazoControl, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(dialogContext).pop(resultado),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: PictogramIcon(
                    concept: concepto,
                    icon: icono,
                    size: math.min(lado * .42, 176).toDouble(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  etiqueta,
                  style: Theme.of(dialogContext).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> abrirTarea(AgendaTask tarea, List<AgendaTask> delDia) async {
    await openPage<bool>(
      context,
      TaskDetailScreen(student: widget.student, task: tarea, dayTasks: delDia),
    );
    if (mounted) {
      setState(_registrarEntradaAgenda);
    }
  }

  Future<void> modificarTarea(AgendaTask tarea) async {
    await openPage<TaskEditorResult>(
      context,
      TaskEditorScreen(
        student: widget.student,
        date: tarea.date,
        task: tarea,
        classroom: tarea.className,
      ),
    );
    if (mounted) setState(_registrarEntradaAgenda);
  }

  bool _puedeEliminarTarea(AgendaTask tarea) => _puedeModificar(tarea);

  Future<void> eliminarTarea(AgendaTask tarea) async {
    final confirmado = await confirmDelete(
      context,
      'Eliminar tarea',
      'Se retirará «${tarea.title}» de la agenda.',
    );
    if (!confirmado || !mounted) return;
    try {
      await AppScope.of(
        context,
      ).repository.deleteTask(widget.student.username, tarea);
      // La agenda confirma la eliminación actualizando la lista; no añadimos
      // un aviso que cambie la altura disponible o desplace sus controles.
      if (mounted) setState(_registrarEntradaAgenda);
    } on Object catch (error) {
      if (!mounted) return;
      await showAppErrorDialog(
        context,
        title: 'No se pudo eliminar la tarea',
        message: error.toString(),
        actionLabel: 'Entendido',
        actionIcon: Icons.check_outlined,
        onAction: () => Navigator.of(context).pop(),
      );
    }
  }

  Future<void> elegirDia() async {
    final elegido = await openPage<DateTime>(
      context,
      DaysScreen(selected: dia),
    );
    if (mounted) {
      setState(() {
        if (elegido != null) dia = elegido;
        _registrarEntradaAgenda();
      });
    }
  }

  Future<void> _abrirAjustesDelAlumno() async {
    await openPage(
      context,
      AccessibilitySettingsMenuScreen(user: widget.student),
    );
    if (mounted) setState(_registrarEntradaAgenda);
  }

  Future<void> _abrirFiltros() async {
    var filtroTemporal = filtro;
    var claseTemporal = claseFiltrada;
    var creadorTemporal = creadorFiltrado;
    final seleccion = await showDialog<_SeleccionFiltrosAgenda>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, actualizarDialogo) => AlertDialog(
          title: const Text('Filtrar agenda'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Estado', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opcion in _filtros)
                      ChoiceChip(
                        label: Text(opcion),
                        selected: filtroTemporal == opcion,
                        onSelected: (_) => actualizarDialogo(() {
                          filtroTemporal = opcion;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FutureBuilder<String?>(
                  future: claseDelAlumno,
                  builder: (context, snapshot) {
                    final clase = snapshot.data;
                    if (clase == null) return const SizedBox.shrink();
                    return DropdownButtonFormField<String>(
                      initialValue: claseTemporal ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tareas de clase',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Todas las tareas'),
                        ),
                        DropdownMenuItem(
                          value: clase,
                          child: Text('Solo la clase $clase'),
                        ),
                      ],
                      onChanged: (value) => actualizarDialogo(
                        () => claseTemporal = value == '' ? null : value,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: creadorTemporal?.name ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Quién creó la tarea',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: '',
                      child: Text('Cualquier creador'),
                    ),
                    DropdownMenuItem(
                      value: 'staff',
                      child: Text('Personal del centro'),
                    ),
                    DropdownMenuItem(value: 'parent', child: Text('Familia')),
                    DropdownMenuItem(
                      value: 'student',
                      child: Text('El propio alumno'),
                    ),
                  ],
                  onChanged: (value) => actualizarDialogo(
                    () => creadorTemporal = value == ''
                        ? null
                        : UserRole.parse(value!),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, (
                estado: filtroTemporal,
                clase: claseTemporal,
                creador: creadorTemporal,
              )),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (seleccion == null || !mounted) return;
    setState(() {
      filtro = seleccion.estado;
      claseFiltrada = seleccion.clase;
      creadorFiltrado = seleccion.creador;
      revision++;
    });
  }

  List<AgendaTask> _filtrar(List<AgendaTask> tareas) {
    // El servidor conserva en la fecha original el estado «no completada» y
    // crea el traslado para mañana. En la agenda propia se enseña solo ese
    // traslado del día siguiente; la fila original no vuelve a mostrarse hoy.
    final delDia = esSuPropiaAgenda
        ? tareas.where((tarea) => !tarea.notCompleted)
        : tareas;
    return switch (filtro) {
      'Pendientes' =>
        delDia
            .where((tarea) => !tarea.completed && !tarea.notCompleted)
            .toList(),
      'Sin terminar' => delDia.where((tarea) => tarea.notCompleted).toList(),
      'Completadas' => delDia.where((tarea) => tarea.completed).toList(),
      _ => delDia.toList(),
    };
  }

  bool get _puedeElegirDia =>
      !esSuPropiaAgenda || ajustes.number('ndays_visible') > 0;

  bool _puedeModificar(AgendaTask tarea) {
    final usuario = AppScope.of(context).user;
    if (usuario == null) return false;
    return switch (usuario.role) {
      UserRole.parent =>
        tarea.className == null &&
            (tarea.creator == usuario.username ||
                tarea.creatorRole == UserRole.student) &&
            scheduleError(UserRole.parent, tarea.startHour, tarea.duration) ==
                null,
      UserRole.staff =>
        tarea.creator == usuario.username &&
            scheduleError(UserRole.staff, tarea.startHour, tarea.duration) ==
                null,
      UserRole.student =>
        esSuPropiaAgenda &&
            tarea.className == null &&
            tarea.creator == usuario.username &&
            ajustes.flag('task_mod') &&
            scheduleError(UserRole.student, tarea.startHour, tarea.duration) ==
                null,
      UserRole.admin => false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageShell(
      showBackButton: !widget.isHomeScreen,
      title: esSuPropiaAgenda
          ? 'Mis tareas (${DateFormat('dd/MM').format(dia)})'
          : 'Tareas de ${widget.student.displayName} '
                '(${DateFormat('dd/MM').format(dia)})',
      // Nota de Pablo Hernández para futuros programadores:
      // La fecha forma parte del título principal para no usar un subtítulo
      // gris; el día sigue cambiándose desde la acción de calendario.
      subtitle: null,
      fitContentToViewport: true,
      // La cuadrícula compartida usa los bordes para los hitos y ocupa el
      // ancho disponible, con límites internos para conservar columnas legibles.
      maxContentWidth: double.infinity,
      headerAvatar: esSuPropiaAgenda
          ? null
          : Semantics(
              button: true,
              label: 'Abrir accesibilidad de ${widget.student.displayName}',
              onTap: _abrirAjustesDelAlumno,
              excludeSemantics: true,
              child: Tooltip(
                message: 'Accesibilidad de ${widget.student.displayName}',
                child: InkWell(
                  onTap: _abrirAjustesDelAlumno,
                  borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: UserAvatar(user: widget.student, size: 60),
                  ),
                ),
              ),
            ),
      actions: [
        if (state.user?.role == UserRole.staff ||
            state.user?.role == UserRole.parent)
          IconAction(
            icon: Icons.filter_alt_outlined,
            label: 'Filtrar agenda',
            onPressed: _abrirFiltros,
          ),
        if (_puedeElegirDia)
          IconAction(
            icon: Icons.calendar_month_outlined,
            concept: 'elegir_dia',
            label: 'Elegir día',
            iconSize: Medidas.dibujoDeBarra,
            onPressed: elegirDia,
          ),
      ],
      child: _agendaCompartida(state),
    );
  }

  /// La agenda visual es compartida. Los permisos siguen dependiendo de la
  /// sesión: el alumno conserva sus flujos y los adultos mantienen alta,
  /// edición, eliminación y consulta de la agenda del alumno.
  Widget _agendaCompartida(AppState state) => Column(
    children: [
      if (aviso != null) Notice(aviso!, compact: true),
      if (state.repository.canReadAgenda)
        Expanded(child: _listaDeTareas(state))
      else
        const Expanded(child: Center(child: Notice(_servidorSinAgenda))),
    ],
  );

  static const _servidorSinAgenda =
      'Este servidor todavía no permite consultar la lista de tareas de un '
      'alumno. Puedes crear tareas nuevas y se guardarán en su agenda.';

  Widget _listaDeTareas(AppState state) => LoadPanel<AgendaDay>(
    key: ValueKey('$revision/${isoDate(dia)}/${filtros.toQuery()}'),
    load: () async {
      final agenda = await state.repository.agendaDay(
        widget.student.username,
        dia,
        filters: filtros,
      );
      final tasks = esSuPropiaAgenda
          ? await Future.wait(agenda.tasks.map(state.savedTaskTimer))
          : agenda.tasks;
      return AgendaDay(
        tasks: tasks,
        className: agenda.className,
        breakTime: agenda.breakTime,
      );
    },
    builder: (agenda) {
      final tareas = agenda.tasks;
      final visibles = _filtrar(tareas);
      return LayoutBuilder(
        builder: (context, limites) {
          final horaRecreo = agenda.breakTime;
          final minutoRecreo = ClassRecess.minuteOfDay(horaRecreo);
          final anchoBorde = AgendaEdgeMarker.responsiveWidth(
            MediaQuery.sizeOf(context).width,
          );
          final anchoContenido = math
              .min(
                math.max(0.0, limites.maxWidth - anchoBorde * 2),
                Medidas.anchoMaximo,
              )
              .toDouble();
          final columnas =
              ((anchoContenido + _separacionColumnasVisuales) /
                      (_anchoMinimoColumnaVisual + _separacionColumnasVisuales))
                  .floor()
                  .clamp(
                    AccessSettings.minTasksPerAgendaPage,
                    AccessSettings.maxTasksPerAgendaPage,
                  )
                  .toInt();
          // El ajuste define las columnas por página. Su altura se adapta
          // al espacio disponible para conservar las opciones de 1 a 4.
          const separacionFilas = 8.0;
          final altoParaFichas =
              (limites.maxHeight - _reservaInferiorAgendaVisual)
                  .clamp(0.0, double.infinity)
                  .toDouble();
          final cantidadConfigurada = ajustes.number('ntasks_visible');
          // Tanto las columnas como la presencia del + central siguen el
          // permiso del alumno; las franjas vacías son su vía alternativa.
          final permiteHorasIntermedias = ajustes.flag('task_mod');
          final puedeUsarBotonCentral = permiteHorasIntermedias;
          final rolSesion = AppScope.of(context).user?.role;
          final primeraHoraVacia =
              !esSuPropiaAgenda && rolSesion == UserRole.staff
              ? SchoolSchedule.startHour
              : SchoolSchedule.endHour;
          final limiteHoraVacia =
              !esSuPropiaAgenda && rolSesion == UserRole.staff
              ? SchoolSchedule.endHour
              : _ultimaHoraAgendaAlumno + 1;
          final columnasAgenda = _columnasDeAgenda(
            visibles,
            breakTime: horaRecreo,
            permitirHorasIntermedias: permiteHorasIntermedias,
            primeraHoraVacia: primeraHoraVacia,
            limiteHoraVacia: limiteHoraVacia,
          );
          // Una sola fila evita que una tarjeta adicional salte debajo y
          // reduzca el alto de las columnas. En pantallas estrechas cuenta
          // solo las columnas que caben con un ancho táctil razonable.
          final tareasPorPagina = math
              .min(
                cantidadConfigurada.clamp(
                  AccessSettings.minTasksPerAgendaPage,
                  AccessSettings.maxTasksPerAgendaPage,
                ),
                columnas,
              )
              .toInt();
          final filasPorPagina = (tareasPorPagina / columnas).ceil();
          final altoFila = math
              .max(
                0,
                (altoParaFichas - (filasPorPagina - 1) * separacionFilas) /
                    filasPorPagina,
              )
              .toDouble();
          final anchoTarjeta =
              (anchoContenido - (columnas - 1) * _separacionColumnasVisuales) /
              columnas;
          final altoHora = math
              .min((anchoTarjeta * .36).clamp(54.0, 88.0), altoFila * .35)
              .toDouble();
          final altoImagen = math
              .min(
                math.max(
                  0,
                  altoFila - altoHora - separacionFilas - _altoEspacioAhora,
                ),
                (anchoTarjeta / .72).clamp(100.0, 360.0),
              )
              .toDouble();
          final indiceInicioClases = columnasAgenda.indexWhere(
            (columna) => columna.minutoDelDia >= SchoolSchedule.startMinute,
          );
          final inicioClases = indiceInicioClases < 0
              ? columnasAgenda.length
              : indiceInicioClases;
          final indiceFinClases = columnasAgenda.indexWhere(
            (columna) => columna.minutoDelDia >= SchoolSchedule.endMinute,
          );
          final finClases = indiceFinClases < 0
              ? columnasAgenda.length
              : indiceFinClases;
          final indiceHoraDormir = columnasAgenda.indexWhere(
            (columna) => columna.minutoDelDia >= SchoolSchedule.bedtimeMinute,
          );
          final horaDormir = indiceHoraDormir < 0
              ? columnasAgenda.length
              : indiceHoraDormir;
          final recreoEnHorarioEscolar =
              minutoRecreo != null &&
              minutoRecreo > SchoolSchedule.startMinute &&
              minutoRecreo < SchoolSchedule.endMinute;
          final candidatoIndiceRecreo = !recreoEnHorarioEscolar
              ? -1
              : columnasAgenda.indexWhere(
                  (columna) => columna.minutoDelDia >= minutoRecreo,
                );
          final indiceRecreo = candidatoIndiceRecreo < 0
              ? null
              : candidatoIndiceRecreo;
          final cortesDeHorario = <int>{
            inicioClases,
            if (indiceRecreo != null && indiceRecreo >= 0) indiceRecreo,
            finClases,
            horaDormir,
          }.toList();
          final horaInicioClases =
              '${SchoolSchedule.startHour.toString().padLeft(2, '0')}:00';
          final horaFinClases =
              '${SchoolSchedule.endHour.toString().padLeft(2, '0')}:00';
          final horaDeDormir =
              '${SchoolSchedule.bedtimeHour.toString().padLeft(2, '0')}:00';
          // Al abrir la agenda de hoy, enfoca la franja temporal actual.
          // Si el reloj coincide con un hito, enfoca su intervalo anterior
          // y resalta el pictograma del hito, sin modificar la paginación
          // que el alumno elija después manualmente.
          ({AgendaBoundary boundary, int index})? hitoPara(int minuto) {
            if (minuto == SchoolSchedule.startMinute) {
              return (
                boundary: AgendaBoundary.schoolStart,
                index: inicioClases,
              );
            }
            if (indiceRecreo != null &&
                minutoRecreo != null &&
                minuto >= minutoRecreo &&
                minuto < minutoRecreo + ClassRecess.durationMinutes) {
              return (boundary: AgendaBoundary.recess, index: indiceRecreo);
            }
            if (minuto == SchoolSchedule.endMinute) {
              return (boundary: AgendaBoundary.schoolEnd, index: finClases);
            }
            if (minuto >= SchoolSchedule.bedtimeMinute ||
                minuto < SchoolSchedule.startMinute) {
              return (boundary: AgendaBoundary.bedtime, index: horaDormir);
            }
            return null;
          }

          final esAgendaDeHoy = sameDay(dia, _ahora);
          final minutoActual = _ahora.hour * 60 + _ahora.minute;
          final minutoEntrada =
              _instanteEntradaAgenda.hour * 60 + _instanteEntradaAgenda.minute;
          final hitoActual = esAgendaDeHoy ? hitoPara(minutoActual) : null;
          final hitoAlEntrar = esAgendaDeHoy ? hitoPara(minutoEntrada) : null;
          final focoId = tareaAEnfocar;
          final indiceHoraAhora = esAgendaDeHoy && hitoActual == null
              ? columnasAgenda.lastIndexWhere(
                  (columna) => columna.minutoDelDia <= minutoActual,
                )
              : -1;
          final focoTarea = tareaAEnfocar == null
              ? null
              : columnasAgenda.indexWhere(
                  (columna) => columna.tarea?.id == tareaAEnfocar,
                );
          final indiceHoraAlEntrar = esAgendaDeHoy && hitoAlEntrar == null
              ? columnasAgenda.lastIndexWhere(
                  (columna) => columna.minutoDelDia <= minutoEntrada,
                )
              : -1;
          final focoInicialHoy = esAgendaDeHoy
              ? hitoAlEntrar != null
                    ? hitoAlEntrar.index - 1
                    : indiceHoraAlEntrar < 0
                    ? 0
                    : indiceHoraAlEntrar
              : null;
          final foco = focoTarea != null && focoTarea >= 0
              ? focoTarea
              : focoInicialHoy;
          return PagedItems<_ColumnaAgendaAlumno>(
            key: ValueKey(_generacionFoco),
            items: columnasAgenda,
            focus: foco == null || foco < 0 ? null : foco,
            pageSize: tareasPorPagina,
            grid: true,
            maxColumns: columnas,
            gridAlignment: WrapAlignment.center,
            minCardWidth: _anchoMinimoColumnaVisual,
            fillGridWidth: true,
            gridItemHeight: _altoEspacioAhora + altoHora + altoImagen + 8,
            // Este selector fija el número de columnas visible. La tarjeta
            // adapta su altura al viewport; no reducimos el valor elegido
            // por la escala del texto.
            adaptPageSizeToTextScale: false,
            bottomNavigation: true,
            bottomNavigationAlwaysVisible: true,
            bottomNavigationCaptions: true,
            showPageIndicator: false,
            pageBreakBeforeIndices: cortesDeHorario,
            pageContentMaxWidth: anchoContenido,
            pageEdgeBuilderForRange:
                (pagina, leading, inicio, fin, irAElemento) {
                  final enTramoInicioRecreo =
                      indiceRecreo != null &&
                      inicio >= inicioClases &&
                      fin <= indiceRecreo;
                  final enTramoRecreoFin =
                      indiceRecreo != null &&
                      inicio >= indiceRecreo &&
                      fin <= finClases;
                  final enTramoEscolarSinRecreo =
                      indiceRecreo == null &&
                      inicio >= inicioClases &&
                      fin <= finClases;
                  final enTramoFinDormir =
                      inicio >= finClases && fin <= horaDormir;
                  final despuesDeDormir = inicio >= horaDormir;
                  AgendaBoundary? limite;
                  String? horaLimite;

                  if (leading) {
                    if (enTramoFinDormir) {
                      limite = AgendaBoundary.schoolEnd;
                      horaLimite = horaFinClases;
                    } else if (enTramoRecreoFin) {
                      limite = AgendaBoundary.recess;
                      horaLimite = horaRecreo;
                    } else if (enTramoInicioRecreo || enTramoEscolarSinRecreo) {
                      // Cada página del tramo conserva el hito de inicio.
                      limite = AgendaBoundary.schoolStart;
                      horaLimite = horaInicioClases;
                    } else if (despuesDeDormir) {
                      limite = AgendaBoundary.bedtime;
                      horaLimite = horaDeDormir;
                    }
                  } else if (enTramoInicioRecreo) {
                    limite = AgendaBoundary.recess;
                    horaLimite = horaRecreo;
                  } else if (enTramoRecreoFin || enTramoEscolarSinRecreo) {
                    limite = AgendaBoundary.schoolEnd;
                    horaLimite = horaFinClases;
                  } else if (enTramoFinDormir) {
                    limite = AgendaBoundary.bedtime;
                    horaLimite = horaDeDormir;
                  }

                  // Si este día no tiene tareas ni huecos horarios (vista con
                  // task_mod), la agenda muestra su estado vacío. No hay un
                  // índice de página al que enlazar los hitos de los bordes.
                  if (limite == null ||
                      horaLimite == null ||
                      columnasAgenda.isEmpty) {
                    return null;
                  }
                  final indiceHito = switch (limite) {
                    AgendaBoundary.schoolStart => inicioClases,
                    AgendaBoundary.recess => indiceRecreo ?? inicioClases,
                    AgendaBoundary.schoolEnd => finClases,
                    AgendaBoundary.bedtime => horaDormir,
                  };
                  final esBordeAhora =
                      hitoActual?.boundary == limite &&
                      (limite == AgendaBoundary.schoolStart
                          ? leading
                          : !leading);
                  // Un hito a la izquierda está detrás de la página: retrocede
                  // al elemento anterior. A la derecha está por delante: avanza
                  // al primer elemento del intervalo siguiente. En los extremos
                  // de la agenda, el destino queda limitado a una página válida.
                  final indiceDestino = (indiceHito - (leading ? 1 : 0))
                      .clamp(0, columnasAgenda.length - 1)
                      .toInt();
                  return AgendaEdgeMarker(
                    boundary: limite,
                    time: horaLimite,
                    leading: leading,
                    height: _altoEspacioAhora + altoHora + altoImagen + 8,
                    isNow: esBordeAhora,
                    onTap: () => irAElemento(indiceDestino),
                  );
                },
            empty: !filtros.isEmpty || filtro != _filtros.first
                ? 'No hay tareas con estos filtros.'
                : 'No hay actividades para esta fecha.',
            emptyContent:
                columnasAgenda.isEmpty &&
                    filtros.isEmpty &&
                    filtro == _filtros.first &&
                    puedeUsarBotonCentral
                ? _agendaVaciaApuntandoAlBoton()
                : null,
            bottomAction: puedeUsarBotonCentral
                ? _botonCrearTareaInferior()
                : null,
            builder: (columna) => columna.tarea == null
                ? _fichaHoraVacia(
                    columna.horaVacia!,
                    ancho: anchoTarjeta,
                    altoHora: altoHora,
                    altoImagen: altoImagen,
                    ahora: indiceHoraAhora == columnasAgenda.indexOf(columna),
                    onAddTask:
                        !puedeUsarBotonCentral &&
                            filtros.isEmpty &&
                            (!esSuPropiaAgenda ||
                                !ajustes.flag('predefined_tasks')) &&
                            (!esSuPropiaAgenda ||
                                scheduleError(
                                      UserRole.student,
                                      _horaDesdeMinutos(columna.minutoDelDia),
                                      15,
                                    ) ==
                                    null) &&
                            AppScope.of(
                              context,
                            ).repository.canAddPredefinedTasks
                        ? () => _elegirAccionDeCrear(
                            horaFija: _horaDesdeMinutos(columna.minutoDelDia),
                          )
                        : null,
                  )
                : _fichaVisualAlumno(
                    columna.tarea!,
                    tareas,
                    horaVisual: _horaDeAgenda(columna.minutoDelDia),
                    ancho: anchoTarjeta,
                    altoHora: altoHora,
                    altoImagen: altoImagen,
                    destacada: focoId == columna.tarea!.id,
                    ahora: indiceHoraAhora == columnasAgenda.indexOf(columna),
                  ),
          );
        },
      );
    },
  );

  Widget _botonCrearTareaInferior() => Semantics(
    button: true,
    label: 'Añadir una tarea',
    onTap: _elegirAccionDeCrear,
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: NavigationArrowButton.heightWithCaption(
        NavigationArrowButton.defaultSize,
      ),
      child: FilledButton(
        onPressed: _elegirAccionDeCrear,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
        ),
        child: const Icon(Icons.add, size: 34),
      ),
    ),
  );

  /// La agenda vacía indica de forma breve dónde puede empezar el alumno.
  /// El botón + permanece en su sitio habitual, centrado entre las flechas.
  Widget _agendaVaciaApuntandoAlBoton() {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      label: 'Agenda vacía. Pulsa el botón más de abajo para añadir una tarea.',
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: const Alignment(0, -0.08),
              child: Text(
                'Agenda vacía',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Icon(Icons.south_rounded, size: 44, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }

  /// Tarjeta visual del alumno: hora arriba e imagen grande debajo. El título
  /// no se imprime sobre la imagen, pero permanece en el nombre accesible.
  /// Las imágenes y pictogramas pasan por ContentPicture, punto de integración
  /// común para ARASAAC y para las imágenes servidas por el backend.
  Widget _fichaVisualAlumno(
    AgendaTask tarea,
    List<AgendaTask> delDia, {
    required TimeOfDay? horaVisual,
    required double ancho,
    required double altoHora,
    required double altoImagen,
    required bool destacada,
    required bool ahora,
  }) {
    final hora = horaVisual == null ? _horaVisible(tarea.startHour) : null;
    final horaComoHora = horaVisual;
    final horaAccesible = horaComoHora != null
        ? _nombreHoraAccesible(horaComoHora)
        : hora == null
        ? 'Sin hora fijada'
        : 'Hora de inicio: $hora';
    final scheme = Theme.of(context).colorScheme;
    final ocultadaAlAlumno = !tarea.visibleToStudent;
    final pendienteParaManana = tarea.notCompleted;
    final colorEstado = ocultadaAlAlumno || pendienteParaManana
        ? scheme.error
        : scheme.tertiary;
    final etiquetaEstado = ocultadaAlAlumno
        ? 'No visible para el alumno.'
        : pendienteParaManana
        ? 'Pendiente para mañana.'
        : tarea.completed
        ? 'Completada.'
        : 'Pendiente.';
    final margenInterior = math.min(8.0, altoImagen / 4).toDouble();
    final anchoContenido = math.max(0, ancho - margenInterior * 2).toDouble();
    final altoContenido = math
        .max(0, altoImagen - margenInterior * 2)
        .toDouble();
    final tarjeta = SizedBox(
      height: _altoEspacioAhora + altoHora + altoImagen + 8,
      child: Column(
        children: [
          _encabezadoHoraAgenda(
            hora: horaComoHora,
            etiqueta: horaAccesible,
            tamano: altoHora,
            ahora: ahora,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Semantics(
              container: true,
              button: !(esSuPropiaAgenda && tarea.completed),
              label:
                  'Tarea: ${tarea.title}. $etiquetaEstado'
                  '${esSuPropiaAgenda && tarea.completed ? '' : ' Abrir tarea.'}',
              child: Material(
                color: scheme.surface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                  side: BorderSide(
                    color: destacada
                        ? scheme.primary
                        : ocultadaAlAlumno || pendienteParaManana
                        ? scheme.error
                        : tarea.completed
                        ? scheme.tertiary
                        : scheme.outline,
                    width: destacada || ocultadaAlAlumno || pendienteParaManana
                        ? Medidas.trazoGrueso
                        : Medidas.trazo,
                  ),
                ),
                child: InkWell(
                  onTap: esSuPropiaAgenda && tarea.completed
                      ? null
                      : () => abrirTarea(tarea, delDia),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Padding(
                        padding: EdgeInsets.all(margenInterior),
                        child: Center(
                          child: ajustes.flag('pictograms')
                              ? ContentPicture(
                                  bytes: tarea.image,
                                  imageUrl: tarea.imageUrl,
                                  alt: tarea.imageAlt,
                                  pictogramId: tarea.pictogramId,
                                  icon: taskIcon(tarea.title),
                                  size: anchoContenido,
                                  height: altoContenido,
                                )
                              : Text(
                                  tarea.title,
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                        ),
                      ),
                      if (_puedeModificar(tarea))
                        Positioned(
                          top: 4,
                          right: 4,
                          child: _botonModificar(tarea),
                        ),
                      if (_puedeEliminarTarea(tarea))
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: _botonEliminar(tarea),
                        ),
                      // La capa de estado va después de la imagen: si se pinta
                      // antes, el fondo opaco del pictograma la tapa.
                      if (ocultadaAlAlumno ||
                          pendienteParaManana ||
                          tarea.completed)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Semantics(
                            label: etiquetaEstado,
                            child: ExcludeSemantics(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: ocultadaAlAlumno || pendienteParaManana
                                      ? scheme.errorContainer
                                      : scheme.tertiaryContainer,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colorEstado,
                                    width: Medidas.trazoGrueso,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(
                                    ocultadaAlAlumno
                                        ? Icons.visibility_off_outlined
                                        : pendienteParaManana
                                        ? Icons.schedule_outlined
                                        : Icons.check,
                                    color:
                                        ocultadaAlAlumno || pendienteParaManana
                                        ? scheme.onErrorContainer
                                        : scheme.onTertiaryContainer,
                                    size: 30,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final contenido = SizedBox(width: ancho, child: tarjeta);
    if (!destacada || tareaAEnfocar != tarea.id) return contenido;
    // La clave por tarea hace que la tarjeta recién guardada aparezca con una
    // animación breve al incorporarse a la agenda, sin repetirla al reconstruir.
    return TweenAnimationBuilder<double>(
      key: ValueKey('tarea-agenda-${tarea.id}'),
      tween: Tween(begin: .92, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, escala, child) =>
          Transform.scale(scale: escala, child: child),
      child: contenido,
    );
  }

  /// La agenda añade huecos de hora en punto cuando el alumno no puede crear
  /// tareas. El intervalo vacío sigue el horario permitido a quien la consulta.
  List<_ColumnaAgendaAlumno> _columnasDeAgenda(
    List<AgendaTask> tareas, {
    String? breakTime,
    required bool permitirHorasIntermedias,
    required int primeraHoraVacia,
    required int limiteHoraVacia,
  }) {
    final minutoRecreo = ClassRecess.minuteOfDay(breakTime);
    final columnas = <_ColumnaAgendaAlumno>[
      for (final tarea in tareas)
        _ColumnaAgendaAlumno(
          tarea: tarea,
          // Una tarea para toda el aula mantiene su hora exacta incluso en
          // agendas que, para tareas individuales, solo usan horas completas.
          minutoDelDia: _minutoDeInicioVisible(
            tarea,
            permitirHorasIntermedias: permitirHorasIntermedias,
          ),
        ),
    ];
    if (!permitirHorasIntermedias) {
      for (var hora = primeraHoraVacia; hora < limiteHoraVacia; hora++) {
        final minuto = hora * 60;
        final dentroDelRecreo =
            minutoRecreo != null &&
            minuto >= minutoRecreo &&
            minuto < minutoRecreo + ClassRecess.durationMinutes;
        if (dentroDelRecreo) continue;
        final ocupada = tareas.any(
          (tarea) =>
              _minutoDeInicioVisible(
                tarea,
                permitirHorasIntermedias: permitirHorasIntermedias,
              ) ==
              minuto,
        );
        if (!ocupada) {
          columnas.add(
            _ColumnaAgendaAlumno(
              horaVacia: TimeOfDay(hour: hora, minute: 0),
              minutoDelDia: minuto,
            ),
          );
        }
      }
    }
    columnas.sort((a, b) {
      final porHora = a.minutoDelDia.compareTo(b.minutoDelDia);
      if (porHora != 0) return porHora;
      // Si dos tareas empiezan a la misma hora, mantenemos ambas antes de
      // cualquier placeholder (que nunca se añade cuando la hora está ocupada).
      return (a.tarea?.id ?? 0).compareTo(b.tarea?.id ?? 0);
    });
    return columnas;
  }

  int _minutoDeInicio(AgendaTask tarea) {
    final hora = _horaComoReloj(tarea.startHour);
    return hora == null ? 24 * 60 : hora.hour * 60 + hora.minute;
  }

  int _minutoDeInicioEnPunto(AgendaTask tarea) {
    final minuto = _minutoDeInicio(tarea);
    if (minuto >= 24 * 60) return minuto;
    return minuto ~/ 60 * 60;
  }

  int _minutoDeInicioVisible(
    AgendaTask tarea, {
    required bool permitirHorasIntermedias,
  }) => permitirHorasIntermedias || tarea.className != null
      ? _minutoDeInicio(tarea)
      : _minutoDeInicioEnPunto(tarea);

  TimeOfDay? _horaDeAgenda(int minuto) => minuto < 24 * 60
      ? TimeOfDay(hour: minuto ~/ 60, minute: minuto % 60)
      : null;

  Widget _indicadorHoraAgenda({
    required TimeOfDay? hora,
    required String etiqueta,
    required double tamano,
    required bool ahora,
  }) => DigitalTaskTimeCard(
    time: hora,
    label: '$etiqueta${ahora ? '. Ahora.' : ''}',
    size: tamano,
    highlighted: ahora,
  );

  Widget _encabezadoHoraAgenda({
    required TimeOfDay? hora,
    required String etiqueta,
    required double tamano,
    required bool ahora,
  }) => SizedBox(
    height: _altoEspacioAhora + tamano,
    child: Column(
      children: [
        SizedBox(
          height: _altoEspacioAhora,
          child: Align(
            alignment: Alignment.topCenter,
            child: ahora
                ? ExcludeSemantics(
                    child: Text(
                      'Ahora',
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        SizedBox(
          height: tamano,
          child: Center(
            child: _indicadorHoraAgenda(
              hora: hora,
              etiqueta: etiqueta,
              tamano: tamano,
              ahora: ahora,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _fichaHoraVacia(
    TimeOfDay hora, {
    required double ancho,
    required double altoHora,
    required double altoImagen,
    required bool ahora,
    required VoidCallback? onAddTask,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final etiqueta = _nombreHoraAccesible(hora);
    return SizedBox(
      width: ancho,
      height: _altoEspacioAhora + altoHora + altoImagen + 8,
      child: Column(
        children: [
          _encabezadoHoraAgenda(
            hora: hora,
            etiqueta: etiqueta,
            tamano: altoHora,
            ahora: ahora,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Semantics(
              button: onAddTask != null,
              enabled: onAddTask != null,
              label: onAddTask == null
                  ? 'Sin tarea a las ${_horaVisibleDeHora(hora)}'
                  : 'Añadir una tarea del banco a las ${_horaVisibleDeHora(hora)}',
              onTap: onAddTask,
              child: ExcludeSemantics(
                child: Material(
                  color: scheme.surfaceContainerHighest.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                  child: InkWell(
                    onTap: onAddTask,
                    borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: scheme.outlineVariant,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(
                          Medidas.radioTarjeta,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.add,
                          size: math.min(altoImagen * .32, 54).toDouble(),
                          color: onAddTask == null
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _horaVisibleDeHora(TimeOfDay hora) =>
      '${hora.hour.toString().padLeft(2, '0')}:${hora.minute.toString().padLeft(2, '0')}';

  String? _horaVisible(String? valor) {
    if (valor == null || valor.trim().isEmpty) return null;
    final partes = valor.trim().split(':');
    if (partes.length < 2) return valor.trim();
    return '${partes[0]}:${partes[1]}';
  }

  TimeOfDay? _horaComoReloj(String? valor) {
    final partes = valor?.trim().split(':');
    if (partes == null || partes.length < 2) return null;
    final hora = int.tryParse(partes[0]);
    final minuto = int.tryParse(partes[1]);
    if (hora == null ||
        minuto == null ||
        hora < 0 ||
        hora > 23 ||
        minuto < 0 ||
        minuto > 59) {
      return null;
    }
    return TimeOfDay(hour: hora, minute: minuto);
  }

  String _nombreHoraAccesible(TimeOfDay hora) {
    final digital =
        '${hora.hour.toString().padLeft(2, '0')}:'
        '${hora.minute.toString().padLeft(2, '0')}';
    final frase = _fraseHora(hora);
    return frase == null ? 'Hora de inicio: $digital' : '$frase ($digital)';
  }

  String? _fraseHora(TimeOfDay hora) {
    if (![0, 15, 30, 45].contains(hora.minute)) {
      return null;
    }
    final horaDeReloj = hora.hour % 12 == 0 ? 12 : hora.hour % 12;
    final siguienteHora = (horaDeReloj % 12) + 1;
    return switch (hora.minute) {
      0 =>
        '${_articuloHora(horaDeReloj)} ${_nombreNumeroHora(horaDeReloj)} en punto',
      15 =>
        '${_articuloHora(horaDeReloj)} ${_nombreNumeroHora(horaDeReloj)} y cuarto',
      30 =>
        '${_articuloHora(horaDeReloj)} ${_nombreNumeroHora(horaDeReloj)} y media',
      45 =>
        '${_articuloHora(siguienteHora)} ${_nombreNumeroHora(siguienteHora)} menos cuarto',
      _ => null,
    };
  }

  String _articuloHora(int hora) => hora == 1 ? 'La' : 'Las';

  String _nombreNumeroHora(int hora) => switch (hora) {
    1 => 'una',
    2 => 'dos',
    3 => 'tres',
    4 => 'cuatro',
    5 => 'cinco',
    6 => 'seis',
    7 => 'siete',
    8 => 'ocho',
    9 => 'nueve',
    10 => 'diez',
    11 => 'once',
    _ => 'doce',
  };

  /// Botón táctil pensado para tablet: objetivo amplio de 72 × 72 dp, icono
  /// nítido y contorno de alto contraste separado del área principal de la
  /// ficha para evitar pulsaciones accidentales.
  Widget _botonModificar(AgendaTask tarea) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final oscuro = esquema.brightness == Brightness.dark;
    final bordeBase = oscuro ? esquema.outline : Paleta.trazoControl;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: IconButton.outlined(
        tooltip: 'Modificar la tarea ${tarea.title}',
        onPressed: () => modificarTarea(tarea),
        icon: const Icon(Icons.edit_outlined, size: 30),
        style:
            IconButton.styleFrom(
              minimumSize: const Size(72, 72),
              padding: const EdgeInsets.all(18),
              backgroundColor: oscuro ? esquema.surface : Paleta.blanco,
              foregroundColor: esquema.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Medidas.radioControl),
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (estados) => estados.contains(WidgetState.focused)
                    ? BorderSide(
                        color: tema.focusColor,
                        width: Medidas.anilloFoco,
                      )
                    : BorderSide(color: bordeBase, width: Medidas.trazoGrueso),
              ),
            ),
      ),
    );
  }

  Widget _botonEliminar(AgendaTask tarea) {
    final esquema = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: IconButton.filled(
        tooltip: 'Eliminar la tarea ${tarea.title}',
        onPressed: () => eliminarTarea(tarea),
        icon: const Icon(Icons.delete_outline, size: 30),
        style: IconButton.styleFrom(
          minimumSize: const Size(72, 72),
          padding: const EdgeInsets.all(18),
          backgroundColor: esquema.errorContainer,
          foregroundColor: esquema.onErrorContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Medidas.radioControl),
            side: BorderSide(color: esquema.error, width: Medidas.trazoGrueso),
          ),
        ),
      ),
    );
  }
}

/// Elemento de la rejilla horaria: tarea real o hueco disponible a la hora en
/// punto. Mantiene una lista tipada para que la paginación cuente ambas cosas.
class _ColumnaAgendaAlumno {
  const _ColumnaAgendaAlumno({
    required this.minutoDelDia,
    this.tarea,
    this.horaVacia,
  });

  final AgendaTask? tarea;
  final TimeOfDay? horaVacia;
  final int minutoDelDia;
}
