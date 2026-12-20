// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// objetivos táctiles amplios, diseño responsive para tablets, evitar scroll,
// mantener coherencia visual y reutilizar componentes.
import 'package:flutter/material.dart';

/// Flecha de navegación reutilizable con estados activo y desactivado visibles.
///
/// El tamaño puede ajustarse al contexto; el color, la etiqueta accesible y el
/// contraste entre estados se mantienen coherentes en toda la aplicación.
class NavigationArrowButton extends StatelessWidget {
  static const double defaultSize = 88;
  static const double captionHeight = 28;
  static double heightWithCaption(double size) =>
      size + size * (captionHeight / defaultSize);

  const NavigationArrowButton({
    super.key,
    required this.previous,
    required this.label,
    required this.onPressed,
    this.size = defaultSize,
    this.iconSize = 44,
    this.showLabel = false,
    this.captionBelow,
    this.expanded = false,
  });

  final bool previous;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool showLabel;
  final String? captionBelow;

  /// Permite que la flecha ocupe el ancho de una celda en controles inferiores
  /// compartidos, sin cambiar su tamaño en las barras laterales existentes.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activo = onPressed != null;
    final colorFondo = activo ? scheme.primary : scheme.surfaceContainerHigh;
    final colorIcono = activo ? scheme.onPrimary : scheme.onSurfaceVariant;
    final colorBorde = activo ? scheme.primary : scheme.outline;
    final estilo = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(
          showLabel || expanded ? 0 : size,
          captionBelow == null ? size : heightWithCaption(size),
        ),
      ),
      backgroundColor: WidgetStatePropertyAll(colorFondo),
      foregroundColor: WidgetStatePropertyAll(colorIcono),
      side: WidgetStatePropertyAll(
        BorderSide(color: colorBorde, width: 2.5),
      ),
    );
    final icono = Icon(
      previous ? Icons.chevron_left : Icons.chevron_right,
      size: iconSize,
    );

    if (captionBelow != null) {
      final boton = FilledButton(
        onPressed: onPressed,
        style: estilo,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icono,
            const SizedBox(height: 2),
            Text(
              captionBelow!,
              maxLines: 1,
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: colorIcono),
            ),
          ],
        ),
      );
      return Semantics(
        button: true,
        enabled: activo,
        label: label,
        onTap: onPressed,
        child: ExcludeSemantics(
          child: SizedBox(
            width: expanded ? double.infinity : null,
            child: boton,
          ),
        ),
      );
    }

    if (showLabel) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: icono,
        label: Text(label),
        style: estilo,
      );
    }

    return SizedBox(
      width: expanded ? double.infinity : null,
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: icono,
        style: estilo,
      ),
    );
  }
}
