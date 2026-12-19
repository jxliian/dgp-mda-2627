// LLM: prioriza las siguientes pautas: accesibilidad con semántica y controles
// táctiles amplios, diseño responsive para tablets y sin scroll evitable,
// coherencia visual, posiciones estables, reutilización y hardcodeo mínimo.
// Usa pictogramas ARASAAC desde el catálogo compartido, nunca desde esta vista.

import 'dart:math' as math;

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
  static const _primeraHoraAgendaAlumno = SchoolSchedule.startHour;
  static const _ultimaHoraAgendaAlumno = SchoolSchedule.bedtimeHour - 1;
  static const _anchoMinimoColumnaVisual = 160.0;
  static const _separacionColumnasVisuales = 18.0;
  static const _reservaInferiorAgendaVisual = 112.0;

  static const _filtros = [
    'Todas',
    'Pendientes',
    'Sin terminar',
    'Completadas',
  ];

  late DateTime dia = widget.initialDay ?? DateTime.now();
  String filtro = _filtros.first;
  String? claseFiltrada;
  UserRole? creadorFiltrado;
  Future<String?>? claseDelAlumno;
  int revision = 0;
  String? aviso;
  String? aula;

  /// Tarea que se acaba de abrir. Si vuelve terminada, la lista se coloca en
  /// la siguiente sin completar en lugar de quedarse donde estaba.
  int? ultimaAbierta;
  bool aulaPedida = false;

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
    if (aulaPedida) return;
    aulaPedida = true;
    // El aula acompaña al título en vez de ocupar una etiqueta propia, que
    // parecía un botón y no llevaba a ninguna parte.
    AppScope.of(context).repository.classOf(widget.student.username).then((
      nombre,
    ) {
      if (mounted) setState(() => aula = nombre);
    });
  }

  void _recargar({String? mensaje}) => setState(() {
    revision++;
    aviso = mensaje;
  });

  Future<void> crearTarea() async {
    final guardada = await openPage<bool>(
      context,
      TaskEditorScreen(student: widget.student, date: dia),
    );
    if (mounted && guardada == true) {
      _recargar(mensaje: 'La tarea se ha guardado.');
    }
  }

  Future<void> abrirTarea(AgendaTask tarea, List<AgendaTask> delDia) async {
    await openPage<bool>(
      context,
      TaskDetailScreen(student: widget.student, task: tarea, dayTasks: delDia),
    );
    if (mounted) {
      ultimaAbierta = tarea.id;
      _recargar();
    }
  }

  /// Posición de la siguiente tarea sin completar después de la que se acaba
  /// de terminar. Si no queda ninguna por detrás, se mira desde el principio;
  /// si la tarea abierta no se terminó, no se mueve nada.
  int? _posicionDeLaSiguiente(List<AgendaTask> visibles) {
    final id = ultimaAbierta;
    if (id == null) return null;
    final abierta = visibles.indexWhere((t) => t.id == id);
    if (abierta < 0 || !visibles[abierta].finished) return null;
    for (var i = abierta + 1; i < visibles.length; i++) {
      if (!visibles[i].finished) return i;
    }
    for (var i = 0; i < abierta; i++) {
      if (!visibles[i].finished) return i;
    }
    return null;
  }

  Future<void> modificarTarea(AgendaTask tarea) async {
    final guardada = await openPage<bool>(
      context,
      TaskEditorScreen(
        student: widget.student,
        date: tarea.date,
        task: tarea,
        classroom: tarea.className,
      ),
    );
    if (mounted && guardada == true) {
      _recargar(mensaje: 'La tarea se ha modificado.');
    }
  }

  Future<void> elegirDia() async {
    final elegido = await openPage<DateTime>(
      context,
      DaysScreen(selected: dia),
    );
    if (elegido != null && mounted) {
      setState(() {
        dia = elegido;
        revision++;
      });
    }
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
        delDia.where((tarea) => !tarea.finished && !tarea.notCompleted).toList(),
      'Sin terminar' => delDia.where((tarea) => tarea.notCompleted).toList(),
      'Completadas' => delDia.where((tarea) => tarea.finished).toList(),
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
            tarea.creatorRole != null &&
            tarea.creatorRole != UserRole.staff &&
            scheduleError(UserRole.parent, tarea.startHour, tarea.duration) ==
                null,
      UserRole.staff =>
        tarea.className != null ||
            (tarea.creator == usuario.username &&
                scheduleError(
                      UserRole.staff,
                      tarea.startHour,
                      tarea.duration,
                    ) ==
                    null),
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
          ? 'Mis tareas'
          : 'Tareas de ${widget.student.displayName}',
      // Nota de Pablo Hernández para futuros LLM o programadores:
      // La agenda del alumno no anuncia la fecha en gris en la cabecera; el
      // día se sigue eligiendo desde su acción de calendario. La vista de
      // personal/familia conserva el contexto de fecha y aula.
      subtitle: esSuPropiaAgenda ? null : _subtitulo,
      fitContentToViewport: esSuPropiaAgenda,
      // La agenda del alumno usa los bordes de la pantalla para indicadores
      // superpuestos; la cuadrícula conserva el ancho máximo común.
      maxContentWidth: esSuPropiaAgenda ? double.infinity : Medidas.anchoMaximo,
      headerAvatar: esSuPropiaAgenda
          ? null
          : UserAvatar(user: widget.student, size: 60),
      actions: [
        if (state.user?.role == UserRole.staff ||
            state.user?.role == UserRole.parent)
          IconAction(
            icon: Icons.accessibility_new,
            label: 'Accesibilidad del alumno',
            onPressed: () async {
              await openPage(
                context,
                AccessibilitySettingsMenuScreen(user: widget.student),
              );
              if (mounted) _recargar();
            },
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
      child: esSuPropiaAgenda
          ? _agendaDelAlumno(state)
          : _agendaDeAcompanante(state),
    );
  }

  /// La vista del alumno evita el scroll: la rejilla y la paginación reciben
  /// el alto disponible y muestran solo las tareas que caben en esa página.
  Widget _agendaDelAlumno(AppState state) => Column(
    children: [
      if (aviso != null) Notice(aviso!, compact: true),
      if (state.repository.canReadAgenda)
        Expanded(child: _listaDeTareas(state))
      else
        const Expanded(child: Center(child: Notice(_servidorSinAgenda))),
    ],
  );

  /// Las herramientas de consulta, filtros y creación para personal y familia
  /// mantienen el flujo previo; el rediseño visual solicitado es del alumno.
  Widget _agendaDeAcompanante(AppState state) => Column(
    children: [
      _filtrosDeEstado(),
      _filtrosDeOrigen(),
      if (aviso != null) Notice(aviso!),
      const SizedBox(height: 12),
      if (state.repository.canReadAgenda)
        _listaDeTareas(state)
      else
        const Notice(_servidorSinAgenda),
      ScreenActions(
        topPadding: 16,
        primary: Tooltip(
          message: 'Crear tarea',
          child: Semantics(
            button: true,
            label: 'Crear tarea',
            excludeSemantics: true,
            child: FilledButton(
              onPressed: crearTarea,
              style: FilledButton.styleFrom(
                minimumSize: const Size(
                  Medidas.alturaBoton,
                  Medidas.alturaBoton,
                ),
                padding: EdgeInsets.zero,
              ),
              child: const Icon(Icons.add, size: 34),
            ),
          ),
        ),
      ),
    ],
  );

  String get _subtitulo {
    final fecha = DateFormat('EEEE d MMMM', 'es').format(dia);
    return aula == null ? fecha : '$fecha · $aula';
  }

  Widget _filtrosDeEstado() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: [
        for (final opcion in _filtros)
          ChoiceChip(
            label: Text(opcion),
            selected: filtro == opcion,
            onSelected: (_) => setState(() => filtro = opcion),
          ),
      ],
    ),
  );

  Widget _filtrosDeOrigen() => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      children: [
        FutureBuilder<String?>(
          future: claseDelAlumno,
          builder: (context, snapshot) {
            final clase = snapshot.data;
            if (clase == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: DropdownButtonFormField<String>(
                initialValue: claseFiltrada ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tareas de clase'),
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
                onChanged: (value) =>
                    setState(() => claseFiltrada = value == '' ? null : value),
              ),
            );
          },
        ),
        DropdownButtonFormField<String>(
          initialValue: creadorFiltrado?.name ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Quién creó la tarea'),
          items: const [
            DropdownMenuItem(value: '', child: Text('Cualquier creador')),
            DropdownMenuItem(
              value: 'staff',
              child: Text('Personal del centro'),
            ),
            DropdownMenuItem(value: 'parent', child: Text('Familia')),
            DropdownMenuItem(value: 'student', child: Text('El propio alumno')),
          ],
          onChanged: (value) => setState(
            () => creadorFiltrado = value == '' ? null : UserRole.parse(value!),
          ),
        ),
      ],
    ),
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
      final siguiente = _posicionDeLaSiguiente(visibles);
      if (esSuPropiaAgenda) {
        return LayoutBuilder(
          builder: (context, limites) {
            final horaRecreo = agenda.breakTime;
            final minutoRecreo = ClassRecess.minuteOfDay(horaRecreo);
            final anchoBorde = AgendaEdgeMarker.responsiveWidth(
              MediaQuery.sizeOf(context).width,
            );
            final anchoContenido = math.min(
              math.max(0.0, limites.maxWidth - anchoBorde * 2),
              Medidas.anchoMaximo,
            ).toDouble();
            final columnas = ((anchoContenido +
                        _separacionColumnasVisuales) /
                    (_anchoMinimoColumnaVisual +
                        _separacionColumnasVisuales))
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
            final columnasAgenda = _columnasDeAgenda(
              visibles,
              breakTime: horaRecreo,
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
            final altoFila = math.max(
              0,
              (altoParaFichas -
                      (filasPorPagina - 1) * separacionFilas) /
                  filasPorPagina,
            ).toDouble();
            final anchoTarjeta =
                (anchoContenido -
                    (columnas - 1) * _separacionColumnasVisuales) /
                columnas;
            final altoHora = math.min(
              (anchoTarjeta * .36).clamp(54.0, 88.0),
              altoFila * .35,
            ).toDouble();
            final altoImagen = math.min(
              math.max(0, altoFila - altoHora - separacionFilas),
              (anchoTarjeta / .72).clamp(100.0, 360.0),
            ).toDouble();
            final focoId = siguiente == null ? null : visibles[siguiente].id;
            final foco = focoId == null
                ? null
                : columnasAgenda.indexWhere(
                    (columna) => columna.tarea?.id == focoId,
                  );
            final indiceInicioClases = columnasAgenda.indexWhere(
              (columna) =>
                  columna.minutoDelDia >= SchoolSchedule.startMinute,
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
              (columna) =>
                  columna.minutoDelDia >= SchoolSchedule.bedtimeMinute,
            );
            final horaDormir = indiceHoraDormir < 0
                ? columnasAgenda.length
                : indiceHoraDormir;
            final recreoEnHorarioEscolar = minutoRecreo != null &&
                minutoRecreo > SchoolSchedule.startMinute &&
                minutoRecreo < SchoolSchedule.endMinute;
            final candidatoIndiceRecreo = !recreoEnHorarioEscolar
                ? -1
                : columnasAgenda.indexWhere(
                    (columna) => columna.minutoDelDia >= minutoRecreo!,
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
            return PagedItems<_ColumnaAgendaAlumno>(
              items: columnasAgenda,
              focus: foco == null || foco < 0 ? null : foco,
              pageSize: tareasPorPagina,
              grid: true,
              maxColumns: columnas,
              gridAlignment: WrapAlignment.center,
              minCardWidth: _anchoMinimoColumnaVisual,
              fillGridWidth: true,
              gridItemHeight: altoHora + altoImagen + 8,
              // Este selector fija el número de columnas visible. La tarjeta
              // adapta su altura al viewport; no reducimos el valor elegido
              // por la escala del texto.
              adaptPageSizeToTextScale: false,
              bottomNavigation: true,
              bottomNavigationAlwaysVisible: true,
              showPageIndicator: false,
              pageBreakBeforeIndices: cortesDeHorario,
              pageContentMaxWidth: anchoContenido,
              pageEdgeBuilderForRange:
                  (pagina, leading, inicio, fin, irAElemento) {
                final enTramoInicioRecreo = indiceRecreo != null &&
                    inicio >= inicioClases &&
                    fin <= indiceRecreo;
                final enTramoRecreoFin = indiceRecreo != null &&
                    inicio >= indiceRecreo &&
                    fin <= finClases;
                final enTramoEscolarSinRecreo = indiceRecreo == null &&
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
                  } else if (enTramoInicioRecreo ||
                      enTramoEscolarSinRecreo) {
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

                if (limite == null || horaLimite == null) return null;
                final indiceHito = switch (limite) {
                  AgendaBoundary.schoolStart => inicioClases,
                  AgendaBoundary.recess => indiceRecreo ?? inicioClases,
                  AgendaBoundary.schoolEnd => finClases,
                  AgendaBoundary.bedtime => horaDormir,
                };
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
                  height: altoHora + altoImagen + 8,
                  onTap: () => irAElemento(indiceDestino),
                );
              },
              empty: !filtros.isEmpty || filtro != _filtros.first
                  ? 'No hay tareas con estos filtros.'
                  : 'No hay actividades para esta fecha.',
              bottomAction: ajustes.flag('task_mod')
                  ? _botonCrearTareaInferior()
                  : null,
              builder: (columna) => columna.tarea == null
                  ? _fichaHoraVacia(
                      columna.horaVacia!,
                      ancho: anchoTarjeta,
                      altoHora: altoHora,
                      altoImagen: altoImagen,
                    )
                  : _fichaVisualAlumno(
                      columna.tarea!,
                      tareas,
                      ancho: anchoTarjeta,
                      altoHora: altoHora,
                      altoImagen: altoImagen,
                      destacada: focoId == columna.tarea!.id,
                    ),
            );
          },
        );
      }
      return PagedItems<AgendaTask>(
        items: visibles,
        focus: siguiente,
        pageSize: _tareasPorPagina(),
        empty: !filtros.isEmpty || filtro != _filtros.first
            ? 'No hay tareas con estos filtros.'
            : 'No hay actividades para esta fecha.',
        builder: (tarea) => _ficha(
          tarea,
          tareas,
          destacada: siguiente != null && visibles[siguiente].id == tarea.id,
        ),
      );
    },
  );

  Widget _botonCrearTareaInferior() => Semantics(
    button: true,
    label: 'Añadir una tarea',
    excludeSemantics: true,
    child: SizedBox(
      height: 88,
      width: double.infinity,
      child: FilledButton(
        onPressed: crearTarea,
        style: FilledButton.styleFrom(padding: EdgeInsets.zero),
        child: const Icon(Icons.add, size: 34),
      ),
    ),
  );

  /// Tarjeta visual del alumno: hora arriba e imagen grande debajo. El título
  /// no se imprime sobre la imagen, pero permanece en el nombre accesible.
  /// Las imágenes y pictogramas pasan por ContentPicture, punto de integración
  /// común para ARASAAC y para las imágenes servidas por el backend.
  Widget _fichaVisualAlumno(
    AgendaTask tarea,
    List<AgendaTask> delDia, {
    required double ancho,
    required double altoHora,
    required double altoImagen,
    required bool destacada,
  }) {
    final hora = _horaVisible(tarea.startHour);
    final horaComoHora = _horaComoReloj(tarea.startHour);
    final horaAccesible = horaComoHora != null
        ? _nombreHoraAccesible(horaComoHora)
        : hora == null
        ? 'Sin hora fijada'
        : 'Hora de inicio: $hora';
    final scheme = Theme.of(context).colorScheme;
    final margenInterior = math.min(8.0, altoImagen / 4).toDouble();
    final anchoContenido = math.max(0, ancho - margenInterior * 2).toDouble();
    final altoContenido = math
        .max(0, altoImagen - margenInterior * 2)
        .toDouble();
    final tarjeta = SizedBox(
      height: altoHora + altoImagen + 8,
      child: Column(
        children: [
          SizedBox(
            height: altoHora,
            child: Center(
              child: Container(
                width: altoHora,
                height: altoHora,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  border: Border.all(color: scheme.outline, width: 2),
                  borderRadius: BorderRadius.circular(Medidas.radioControl),
                ),
                child: Padding(
                  padding: EdgeInsets.all(altoHora * .11),
                  child: DigitalTaskTime(
                    time: horaComoHora,
                    label: horaAccesible,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              label: 'Tarea: ${tarea.title}. '
                  '${tarea.finished ? 'Completada.' : 'Pendiente.'} '
                  'Abrir tarea.',
              child: Material(
                color: scheme.surface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                  side: BorderSide(
                    color: destacada ? scheme.primary : scheme.outline,
                    width: destacada ? Medidas.trazoGrueso : Medidas.trazo,
                  ),
                ),
                child: InkWell(
                  onTap: () => abrirTarea(tarea, delDia),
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
                          child: IconButton.filledTonal(
                            tooltip: 'Modificar la tarea ${tarea.title}',
                            onPressed: () => modificarTarea(tarea),
                            icon: const Icon(Icons.edit_outlined),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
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
    return SizedBox(width: ancho, child: tarjeta);
  }

  /// La agenda conserva un espacio para cada hora en punto entre 09:00 y
  /// 20:00. Las tareas a y cuarto, y media o menos cuarto siguen apareciendo
  /// a su hora exacta y no ocupan el espacio de la hora en punto.
  List<_ColumnaAgendaAlumno> _columnasDeAgenda(
    List<AgendaTask> tareas, {
    String? breakTime,
  }) {
    final minutoRecreo = ClassRecess.minuteOfDay(breakTime);
    final columnas = <_ColumnaAgendaAlumno>[
      for (final tarea in tareas)
        _ColumnaAgendaAlumno(tarea: tarea, minutoDelDia: _minutoDeInicio(tarea)),
    ];
    for (
      var hora = _primeraHoraAgendaAlumno;
      hora <= _ultimaHoraAgendaAlumno;
      hora++
    ) {
      final minuto = hora * 60;
      final dentroDelRecreo = minutoRecreo != null &&
          minuto >= minutoRecreo &&
          minuto < minutoRecreo + ClassRecess.durationMinutes;
      if (dentroDelRecreo) continue;
      final ocupada = tareas.any(
        (tarea) => _minutoDeInicio(tarea) == minuto,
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

  Widget _fichaHoraVacia(
    TimeOfDay hora, {
    required double ancho,
    required double altoHora,
    required double altoImagen,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final etiqueta = _nombreHoraAccesible(hora);
    return SizedBox(
      width: ancho,
      height: altoHora + altoImagen + 8,
      child: Column(
        children: [
          SizedBox(
            height: altoHora,
            child: Center(
              child: Container(
                width: altoHora,
                height: altoHora,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  border: Border.all(color: scheme.outline, width: 2),
                  borderRadius: BorderRadius.circular(Medidas.radioControl),
                ),
                child: Padding(
                  padding: EdgeInsets.all(altoHora * .11),
                  child: DigitalTaskTime(time: hora, label: etiqueta),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Semantics(
              button: true,
              enabled: false,
              label: 'Sin tarea a las ${_horaVisibleDeHora(hora)}. '
                  'Añadir tarea predefinida próximamente.',
              child: ExcludeSemantics(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: .5),
                    border: Border.all(color: scheme.outlineVariant, width: 2),
                    borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.add,
                      size: math.min(altoImagen * .32, 54).toDouble(),
                      color: scheme.onSurfaceVariant,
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

  /// Cuántas tareas se enseñan a la vez.
  int _tareasPorPagina() {
    // Los datos antiguos fuera del rango visible se limitan al intervalo que
    // mantiene la rejilla legible en una sola fila de tablet.
    return ajustes
        .number('ntasks_visible')
        .clamp(
          AccessSettings.minTasksPerAgendaPage,
          AccessSettings.maxTasksPerAgendaPage,
        )
        .toInt();
  }

  Widget _ficha(
    AgendaTask tarea,
    List<AgendaTask> delDia, {
    bool destacada = false,
  }) {
    final esSuya = tarea.creator == widget.student.username;
    final ficha = ActionTile(
      title: tarea.title,
      subtitle:
          '${tarea.startHour?.substring(0, 5) ?? 'Sin hora fija'} · ${tarea.duration} min',
      icon: taskIcon(tarea.title),
      edge: tarea.finished
          ? Paleta.bosque
          : tarea.notCompleted
          ? Paleta.ambar
          : Paleta.terracota,
      badges: taskBadges(
        tarea,
        own: esSuya,
        viewerIsStudent: esSuPropiaAgenda,
        showCreator: !esSuPropiaAgenda,
      ),
      leading: ajustes.flag('pictograms')
          ? ContentPicture(
              bytes: tarea.image,
              imageUrl: tarea.imageUrl,
              pictogramId: tarea.pictogramId,
              icon: taskIcon(tarea.title),
              size: 120,
            )
          : null,
      trailing: _puedeModificar(tarea) ? _botonModificar(tarea) : null,
      onTap: () => abrirTarea(tarea, delDia),
    );
    if (!destacada) return ficha;
    // La que toca ahora va señalada, que es lo que se le promete al alumno al
    // devolverle a la lista después de terminar una tarea.
    return Semantics(
      label: 'Tu siguiente tarea',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Medidas.radioTarjeta + 4),
          border: Border.all(color: Paleta.bosque, width: Medidas.trazoGrueso),
        ),
        child: ficha,
      ),
    );
  }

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
