// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con texto legible y
// objetivos táctiles amplios, diseño responsive para tablets, evitar scroll,
// conservar posiciones estables y reutilizar componentes y pictogramas ARASAAC.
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
import '../services/content_images.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'predefined_catalog_screen.dart';
import 'task_editor_screen.dart';
import 'task_steps_screen.dart';

/// Tareas de un aula completa: consultar, crear, modificar y eliminar
/// (SCRUM-321, 336, 337 y 338).
class ClassTasksScreen extends StatefulWidget {
  const ClassTasksScreen({super.key, required this.classroom});

  final Classroom classroom;

  @override
  State<ClassTasksScreen> createState() => _ClassTasksScreenState();
}

class _ClassTasksScreenState extends State<ClassTasksScreen> {
  int revision = 0;
  bool ocupado = false;
  String? aviso;
  String? error;

  /// Crear requiere matrícula; editar y gestionar pasos usan directamente el aula.
  AppUser? get _alumnoDeReferencia => widget.classroom.students.firstOrNull;

  Future<void> editar({
    AgendaTask? tarea,
    PredefinedTaskTemplate? plantilla,
    Uint8List? imagenInicial,
    String? nombreImagenInicial,
  }) async {
    final alumno = _alumnoDeReferencia;
    if (alumno == null && tarea == null) {
      setState(
        () => error = 'Matricula al menos un alumno antes de asignar tareas.',
      );
      return;
    }
    final resultado = await openPage<TaskEditorResult>(
      context,
      TaskEditorScreen(
        student: alumno,
        date: tarea?.date ?? DateTime.now(),
        targetStudents: widget.classroom.students,
        classroom: widget.classroom.name,
        task: tarea,
        initialTemplate: plantilla,
        initialImageBytes: imagenInicial,
        initialImageFilename: nombreImagenInicial,
      ),
    );
    if (resultado?.changed == true && mounted) {
      setState(() {
        revision++;
        aviso = 'Tarea del aula guardada.';
      });
    }
  }

  Future<void> crearTareaDeAula() async {
    final repositorio = AppScope.of(context).repository;
    if (!repositorio.canReadPredefinedTasks) {
      await editar();
      return;
    }
    final desdeBanco = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        final pantalla = MediaQuery.sizeOf(dialogContext);
        final lado = ((pantalla.width - 96) / 2).clamp(112.0, 250.0).toDouble();
        return Dialog(
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Crear tarea para toda el aula',
                    style: Theme.of(dialogContext).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _opcionOrigen(
                        dialogContext,
                        lado: lado,
                        concepto: 'crear_tarea',
                        respaldo: Icons.edit_outlined,
                        etiqueta: 'Crear',
                        desdeBanco: false,
                      ),
                      const SizedBox(width: 16),
                      _opcionOrigen(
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
    if (!mounted || desdeBanco == null) return;
    if (desdeBanco) {
      await _elegirTareaDelBanco();
    } else {
      await editar();
    }
  }

  Widget _opcionOrigen(
    BuildContext dialogContext, {
    required double lado,
    required String concepto,
    required IconData respaldo,
    required String etiqueta,
    required bool desdeBanco,
  }) => Semantics(
    button: true,
    label: desdeBanco ? 'Elegir del banco de tareas' : 'Crear desde cero',
    child: ExcludeSemantics(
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
                children: [
                  Expanded(
                    child: PictogramIcon(
                      concept: concepto,
                      icon: respaldo,
                      size: (lado * .58).clamp(40.0, 150.0).toDouble(),
                    ),
                  ),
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
    ),
  );

  Future<void> _elegirTareaDelBanco() async {
    final repositorio = AppScope.of(context).repository;
    if (_alumnoDeReferencia == null) {
      setState(
        () => error = 'Matricula al menos un alumno antes de asignar tareas.',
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
    if (plantilla == null || !mounted) return;
    Uint8List? imagen;
    if (plantilla.imageUrl != null) {
      try {
        imagen = await repositorio.contentImage(plantilla.imageUrl!);
      } on Object catch (e) {
        if (mounted) setState(() => error = e.toString());
        return;
      }
      if (!mounted) return;
      if (imagen == null || imagen.isEmpty) {
        setState(() => error = 'No se pudo cargar la imagen de la plantilla.');
        return;
      }
    }
    await editar(
      plantilla: plantilla,
      imagenInicial: imagen,
      nombreImagenInicial: imagen == null
          ? null
          : ContentImages.nombreDeArchivo(imagen, base: 'tarea-del-banco'),
    );
  }

  Future<void> eliminar(AgendaTask tarea) async {
    final confirmado = await confirmDelete(
      context,
      'Eliminar tarea del aula',
      'Se retirará «${tarea.title}» de las agendas de esta aula.',
    );
    if (!confirmado || !mounted) return;
    setState(() {
      ocupado = true;
      error = null;
    });
    try {
      await AppScope.of(context).repository.deleteTask(
        _alumnoDeReferencia?.username ?? '',
        tarea,
        classroom: widget.classroom.name,
      );
      if (mounted) {
        setState(() {
          revision++;
          aviso = 'Tarea del aula eliminada.';
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> verPasos(AgendaTask tarea) async {
    final added = await openPage<bool>(context, TaskStepsScreen(task: tarea));
    if (mounted) {
      setState(() {
        revision++;
        if (added == true) {
          aviso = AppScope.of(context).demo
              ? 'Pasos del aula actualizados en la demostración.'
              : 'Pasos del aula actualizados en el servidor.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Tareas de ${widget.classroom.name}',
    subtitle: 'Se asignan a todos los alumnos del aula',
    child: Column(
      children: [
        if (error != null) Notice(error!, error: true),
        if (aviso != null) Notice(aviso!),
        LoadPanel<List<AgendaTask>>(
          key: ValueKey(revision),
          load: () =>
              AppScope.of(context).repository.classTasks(widget.classroom.name),
          builder: (tareas) => PagedItems<AgendaTask>(
            items: tareas,
            empty: 'Todavía no hay tareas de aula.',
            builder: _ficha,
          ),
        ),
        ScreenActions(
          topPadding: 20,
          primary: FilledButton.icon(
            onPressed: ocupado ? null : crearTareaDeAula,
            icon: const Icon(Icons.add),
            label: const Text('Crear tarea para toda el aula'),
          ),
        ),
      ],
    ),
  );

  Widget _ficha(AgendaTask tarea) => ActionTile(
    title: tarea.title,
    subtitle:
        '${tarea.startHour?.substring(0, 5) ?? 'Sin hora fija'} · '
        '${tarea.duration} min · Toca para modificarla',
    icon: taskIcon(tarea.title),
    showEdge: false,
    badges: [
      if (sameDay(tarea.date, DateTime.now()))
        const StatusBadge(
          'Hoy',
          tone: BadgeTone.attention,
          icon: Icons.today_outlined,
        ),
      StatusBadge(
        DateFormat('d MMM', 'es').format(tarea.date),
        tone: BadgeTone.main,
        icon: Icons.event_outlined,
      ),
    ],
    onTap: ocupado ? null : () => editar(tarea: tarea),
    trailing: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.format_list_numbered,
          label: 'Pasos de la tarea ${tarea.title}',
          onPressed: ocupado ? null : () => verPasos(tarea),
        ),
        IconAction(
          icon: Icons.delete_outline,
          label: 'Eliminar la tarea ${tarea.title}',
          onPressed: ocupado ? null : () => eliminar(tarea),
        ),
      ],
    ),
  );
}
