// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Para pictogramas futuros (ARASAAC), facilitar su integración con recursos compartidos; no llamar la API desde cada pantalla.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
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

  List<AgendaTask> _filtrar(List<AgendaTask> tareas) => switch (filtro) {
    'Pendientes' =>
      tareas.where((t) => !t.finished && !t.notCompleted).toList(),
    'Sin terminar' => tareas.where((t) => t.notCompleted).toList(),
    'Completadas' => tareas.where((t) => t.finished).toList(),
    _ => tareas,
  };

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
      subtitle: _subtitulo,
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
      child: Column(
        children: [
          // Los filtros son una herramienta de quien acompaña al alumno; en
          // su propia agenda solo añaden ruido. El aula ya está en el
          // subtítulo y el día se elige desde la barra de arriba.
          if (!esSuPropiaAgenda) ...[_filtrosDeEstado(), _filtrosDeOrigen()],
          if (aviso != null) Notice(aviso!),
          const SizedBox(height: 12),
          if (state.repository.canReadAgenda)
            _listaDeTareas(state)
          else
            const Notice(_servidorSinAgenda),
          ScreenActions(
            topPadding: 16,
            // Solo el «+». El nombre sigue estando para los lectores de
            // pantalla y al mantener el puntero encima, igual que en la barra.
            primary: !esSuPropiaAgenda || ajustes.flag('task_mod')
                ? Tooltip(
                    message: esSuPropiaAgenda
                        ? 'Añadir mi tarea'
                        : 'Crear tarea',
                    child: Semantics(
                      button: true,
                      label: esSuPropiaAgenda
                          ? 'Añadir mi tarea'
                          : 'Crear tarea',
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
                  )
                : null,
          ),
        ],
      ),
    );
  }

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

  Widget _listaDeTareas(AppState state) => LoadPanel<List<AgendaTask>>(
    key: ValueKey('$revision/${isoDate(dia)}/${filtros.toQuery()}'),
    load: () async {
      final tasks = await state.repository.agenda(
        widget.student.username,
        dia,
        filters: filtros,
      );
      return esSuPropiaAgenda
          ? Future.wait(tasks.map(state.savedTaskTimer))
          : tasks;
    },
    builder: (tareas) {
      final visibles = _filtrar(tareas);
      final siguiente = _posicionDeLaSiguiente(visibles);
      return PagedItems<AgendaTask>(
        items: visibles,
        focus: siguiente,
        pageSize: _tareasPorPagina(visibles.length),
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

  /// Cuántas tareas se enseñan a la vez.
  ///
  /// «Todas» no puede significar más de las que caben: una ficha con la letra
  /// enorme ocupa el doble, y una agenda que hay que desplazar es justo lo que
  /// no queremos para quien más necesita la letra grande. Así que, sin número
  /// configurado, el límite lo pone el alto de la pantalla.
  int _tareasPorPagina(int total) {
    final configuradas = ajustes.number('ntasks_visible');
    if (configuradas > 0) return configuradas;
    if (total == 0) return 1;
    final escala = Pantalla.escalaDeTexto(context);
    final pantalla = MediaQuery.sizeOf(context);
    final libre = pantalla.height - _altoFueraDeLaLista * escala;
    // En vertical la ficha es más estrecha, el texto se parte en más líneas y
    // crece a lo alto: caben menos de las que cabrían en apaisado.
    final ficha = (pantalla.height > pantalla.width ? 243.0 : 190.0) * escala;
    return (libre / ficha).floor().clamp(1, total);
  }

  /// Lo que no es lista y también ocupa: la cabecera de la pantalla, sus
  /// márgenes, la fila de filtros y la de las flechas con el número de
  /// página. Medido sobre la tablet del centro.
  static const _altoFueraDeLaLista = 380.0;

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
