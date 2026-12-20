// Pautas de calidad: prioriza accesibilidad, responsive para tablets, evitar scroll y saltos,
// coherencia, reutilización, hardcodeo mínimo, ARASAAC compartido y revisión.
// Preguntar ante ambigüedades; no modificar backend sin petición expresa.
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/domain.dart';
import '../services/content_images.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'class_picker_screen.dart';
import 'predefined_template_form_screen.dart';
import 'task_editor_screen.dart';

/// Catálogo compartido para elegir o crear tareas y pasos predefinidos.
///
/// Crear una plantilla la guarda en el banco común. El alumno vuelve al
/// catálogo y la elige explícitamente para continuar con su agenda o tarea.
class PredefinedCatalogScreen<T extends PredefinedCatalogItem>
    extends StatefulWidget {
  const PredefinedCatalogScreen({
    super.key,
    required this.title,
    required this.loadItems,
    required this.emptyMessage,
    this.selectable = true,
    this.allowClassAssignment = false,
  });

  final String title;
  final Future<List<T>> Function() loadItems;
  final String emptyMessage;
  final bool selectable;
  final bool allowClassAssignment;

  @override
  State<PredefinedCatalogScreen<T>> createState() =>
      _PredefinedCatalogScreenState<T>();
}

class _PredefinedCatalogScreenState<T extends PredefinedCatalogItem>
    extends State<PredefinedCatalogScreen<T>> {
  late Future<List<T>> items = widget.loadItems();
  int? focoPlantillaCreada;
  bool get esTarea => T == PredefinedTaskTemplate;

  Future<void> _crearPlantilla() async {
    final id = await openPage<int>(
      context,
      PredefinedTemplateFormScreen(task: esTarea),
    );
    if (!mounted || id == null) return;
    try {
      final actualizados = await widget.loadItems();
      final indice = actualizados.indexWhere((item) => item.id == id);
      if (!mounted) return;
      setState(() {
        items = Future.value(actualizados);
        focoPlantillaCreada = indice < 0 ? null : indice;
      });
    } on Object catch (_) {
      if (!mounted) return;
      AppScope.of(context).confirm(
        'La plantilla se guardó, pero no se pudo actualizar el banco. Vuelve a abrirlo para verla.',
      );
      return;
    }
    AppScope.of(
      context,
    ).confirm('Plantilla guardada. Elígela en el banco para continuar.');
  }

  Future<void> _editarPlantilla(T item) async {
    final id = await openPage<int>(
      context,
      PredefinedTemplateFormScreen(task: esTarea, template: item),
    );
    if (!mounted || id == null) return;
    await _recargarConFoco(id);
  }

  Future<void> _asignarATodaAula(PredefinedTaskTemplate template) async {
    final className = await openPage<String>(
      context,
      const ClassPickerScreen(title: 'Elige un aula'),
    );
    if (className == null || !mounted) return;
    try {
      final repository = AppScope.of(context).repository;
      final classroom = await repository.classDetail(className);
      if (!mounted) return;
      if (classroom.students.isEmpty) {
        await showAppErrorDialog(
          context,
          title: 'El aula no tiene alumnos',
          message: 'Matricula al menos a un alumno antes de asignar tareas.',
          actionLabel: 'Entendido',
          actionIcon: Icons.check_outlined,
          onAction: () => Navigator.of(context).pop(),
        );
        return;
      }
      final imageUrl = template.imageUrl;
      final bytes = imageUrl == null
          ? null
          : await repository.contentImage(imageUrl);
      if (!mounted) return;
      if (imageUrl != null && bytes == null) {
        await showAppErrorDialog(
          context,
          title: 'No se pudo cargar la imagen',
          message: 'Vuelve a intentarlo antes de asignar la tarea.',
          actionLabel: 'Entendido',
          actionIcon: Icons.check_outlined,
          onAction: () => Navigator.of(context).pop(),
        );
        return;
      }
      final result = await openPage<TaskEditorResult>(
        context,
        TaskEditorScreen(
          student: classroom.students.first,
          targetStudents: classroom.students,
          date: DateTime.now(),
          classroom: className,
          initialTemplate: template,
          initialImageBytes: bytes,
          initialImageFilename: bytes == null
              ? null
              : ContentImages.nombreDeArchivo(
                  Uint8List.fromList(bytes),
                  base: 'tarea-del-banco',
                ),
        ),
      );
      if (result?.changed == true && mounted) {
        AppScope.of(context).confirm('Tarea asignada al aula.');
      }
    } on Object catch (error) {
      if (!mounted) return;
      await showAppErrorDialog(
        context,
        title: 'No se pudo asignar la tarea',
        message: error.toString(),
        actionLabel: 'Entendido',
        actionIcon: Icons.check_outlined,
        onAction: () => Navigator.of(context).pop(),
      );
    }
  }

  Future<void> _eliminarPlantilla(T item) async {
    final nombre = esTarea ? 'la tarea' : 'el paso';
    final confirmado = await confirmDelete(
      context,
      esTarea ? 'Eliminar tarea del banco' : 'Eliminar paso del banco',
      'Se eliminará $nombre «${item.title}» del banco.',
    );
    if (!confirmado || !mounted) return;
    try {
      final repositorio = AppScope.of(context).repository;
      if (item is PredefinedTaskTemplate) {
        await repositorio.deletePredefinedTask(item);
      } else if (item is PredefinedStepTemplate) {
        await repositorio.deletePredefinedStep(item);
      }
      await _recargarConFoco(null, oldItem: item);
    } on Object catch (error) {
      if (!mounted) return;
      await showAppErrorDialog(
        context,
        title: 'No se pudo eliminar la plantilla',
        message: error.toString(),
        actionLabel: 'Entendido',
        actionIcon: Icons.check_outlined,
        onAction: () => Navigator.of(context).pop(),
      );
    }
  }

  Future<void> _recargarConFoco(int? id, {T? oldItem}) async {
    try {
      final actualizados = await widget.loadItems();
      final indice = id == null
          ? oldItem == null
                ? null
                : actualizados.indexWhere((item) => item.id == oldItem.id)
          : actualizados.indexWhere((item) => item.id == id);
      if (!mounted) return;
      setState(() {
        items = Future.value(actualizados);
        focoPlantillaCreada = indice == null || indice < 0
            ? (actualizados.isEmpty ? null : 0)
            : indice;
      });
    } on Object catch (_) {
      if (!mounted) return;
      AppScope.of(context).confirm(
        'El cambio se guardó, pero no se pudo actualizar el banco. Vuelve a abrirlo para verlo.',
      );
    }
  }

  Widget _botonCrear() => Semantics(
    button: true,
    label: esTarea
        ? 'Crear una tarea para el banco'
        : 'Crear un paso para el banco',
    onTap: _crearPlantilla,
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: NavigationArrowButton.heightWithCaption(
        NavigationArrowButton.defaultSize,
      ),
      child: FilledButton(
        onPressed: _crearPlantilla,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
        ),
        child: const Icon(Icons.add, size: 34),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PageShell(
    title: widget.title,
    fitContentToViewport: true,
    maxContentWidth: double.infinity,
    child: LoadPanel<List<T>>(
      key: ObjectKey(items),
      load: () => items,
      builder: (catalogo) => LayoutBuilder(
        builder: (context, constraints) {
          final columns =
              ((constraints.maxWidth + PagedItems.gridSpacing) /
                      (190 + PagedItems.gridSpacing))
                  .floor()
                  .clamp(1, 3)
                  .toInt();
          final pageSize = (columns * 2).clamp(1, 6).toInt();
          final cardHeight = ((constraints.maxHeight - 150) / 2)
              .clamp(150.0, 340.0)
              .toDouble();
          return PagedItems<T>(
            items: catalogo,
            focus: focoPlantillaCreada,
            pageSize: pageSize,
            grid: true,
            maxColumns: 3,
            minCardWidth: 190,
            fillGridWidth: true,
            gridAlignment: WrapAlignment.start,
            gridItemHeight: cardHeight,
            bottomNavigation: true,
            bottomNavigationAlwaysVisible: true,
            bottomNavigationCaptions: true,
            showPageIndicator: true,
            showPageDots: true,
            bottomAction: esTarea
                ? (AppScope.of(context).repository.canCreatePredefinedTasks
                      ? _botonCrear()
                      : null)
                : (AppScope.of(context).repository.canCreatePredefinedSteps
                      ? _botonCrear()
                      : null),
            empty: widget.emptyMessage,
            builder: (item) => _CatalogCard<T>(
              item: item,
              height: cardHeight,
              onSelected: widget.selectable
                  ? () => Navigator.of(context).pop(item)
                  : null,
              onAssign:
                  widget.allowClassAssignment && item is PredefinedTaskTemplate
                  ? () => _asignarATodaAula(item as PredefinedTaskTemplate)
                  : null,
              onEdit: _puedeGestionar ? () => _editarPlantilla(item) : null,
              onDelete: _puedeGestionar ? () => _eliminarPlantilla(item) : null,
            ),
          );
        },
      ),
    ),
  );

  bool get _puedeGestionar {
    final repository = AppScope.of(context).repository;
    return esTarea
        ? repository.canManagePredefinedTasks
        : repository.canManagePredefinedSteps;
  }
}

class _CatalogCard<T extends PredefinedCatalogItem> extends StatelessWidget {
  const _CatalogCard({
    required this.item,
    required this.height,
    this.onSelected,
    this.onAssign,
    this.onEdit,
    this.onDelete,
  });

  final PredefinedCatalogItem item;
  final double height;
  final VoidCallback? onSelected;
  final VoidCallback? onAssign;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pictogramsEnabled = !state.student || state.access.flag('pictograms');
    final scheme = Theme.of(context).colorScheme;
    final accessibleName = [
      item.title,
      if (item.category?.trim().isNotEmpty == true) item.category!.trim(),
    ].join('. ');
    final actionSide = height < 220 ? 52.0 : 64.0;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Semantics(
            button: onSelected != null,
            label: accessibleName,
            onTap: onSelected,
            child: ExcludeSemantics(
              child: SizedBox.expand(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onSelected,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        onAssign == null ? 14 : actionSide + 20,
                        14,
                        onEdit == null ? 14 : actionSide + 20,
                        14,
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final side = constraints.biggest.shortestSide
                                      .clamp(64.0, 230.0)
                                      .toDouble();
                                  return ContentPicture(
                                    imageUrl: item.imageUrl,
                                    alt: item.imageAlt,
                                    pictogramId: pictogramsEnabled
                                        ? item.pictogramId
                                        : null,
                                    icon: taskIcon(item.title),
                                    size: side,
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(color: scheme.onSurface),
                          ),
                          if (item.category?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.category!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (onAssign != null)
            Positioned(
              top: 8,
              left: 8,
              child: _CatalogActionButton(
                side: actionSide,
                tooltip: 'Asignar ${item.title} a un aula',
                icon: Icons.school_outlined,
                onPressed: onAssign!,
              ),
            ),
          if (onEdit != null)
            Positioned(
              top: 8,
              right: 8,
              child: _CatalogActionButton(
                side: actionSide,
                tooltip: 'Modificar ${item.title}',
                icon: Icons.edit_outlined,
                onPressed: onEdit!,
              ),
            ),
          if (onDelete != null)
            Positioned(
              right: 8,
              bottom: 8,
              child: _CatalogActionButton(
                side: actionSide,
                tooltip: 'Eliminar ${item.title}',
                icon: Icons.delete_outline,
                destructive: true,
                onPressed: onDelete!,
              ),
            ),
        ],
      ),
    );
  }
}

class _CatalogActionButton extends StatelessWidget {
  const _CatalogActionButton({
    required this.side,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  final double side;
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final oscuro = scheme.brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: side < 60 ? 25 : 30),
      style: IconButton.styleFrom(
        minimumSize: Size(side, side),
        padding: const EdgeInsets.all(12),
        backgroundColor: destructive
            ? scheme.errorContainer
            : oscuro
            ? scheme.surface
            : Paleta.blanco,
        foregroundColor: destructive
            ? scheme.onErrorContainer
            : scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Medidas.radioControl),
          side: BorderSide(
            color: destructive ? scheme.error : Paleta.trazoControl,
            width: Medidas.trazoGrueso,
          ),
        ),
      ),
    );
  }
}
