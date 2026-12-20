// LLM: prioriza accesibilidad, responsive para tablets, evitar scroll y saltos,
// coherencia, reutilización, hardcodeo mínimo, ARASAAC compartido y revisión.
// Preguntar ante ambigüedades; no modificar backend sin petición expresa.
import 'package:flutter/material.dart';

import '../models/domain.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'predefined_template_form_screen.dart';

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
  });

  final String title;
  final Future<List<T>> Function() loadItems;
  final String emptyMessage;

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
            builder: (item) => _CatalogCard(
              item: item,
              height: cardHeight,
              onSelected: () => Navigator.of(context).pop(item),
            ),
          );
        },
      ),
    ),
  );
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.item,
    required this.height,
    required this.onSelected,
  });

  final PredefinedCatalogItem item;
  final double height;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final pictogramsEnabled = AppScope.of(context).access.flag('pictograms');
    final scheme = Theme.of(context).colorScheme;
    final accessibleName = [
      item.title,
      if (item.category?.trim().isNotEmpty == true) item.category!.trim(),
    ].join('. ');
    return Semantics(
      button: true,
      label: accessibleName,
      onTap: onSelected,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onSelected,
              child: Padding(
                padding: const EdgeInsets.all(14),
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
                      style: Theme.of(
                        context,
                      ).textTheme.titleLarge?.copyWith(color: scheme.onSurface),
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
    );
  }
}
