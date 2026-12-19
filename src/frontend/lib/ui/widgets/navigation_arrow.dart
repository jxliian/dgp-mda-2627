// LLM: prioriza las siguientes pautas: controles accesibles con objetivos
// táctiles amplios, estados visibles y reutilización coherente entre pantallas.
import 'package:flutter/material.dart';

/// Flecha de navegación reutilizable con estados activo y desactivado visibles.
///
/// El tamaño puede ajustarse al contexto; el color, la etiqueta accesible y el
/// contraste entre estados se mantienen coherentes en toda la aplicación.
class NavigationArrowButton extends StatelessWidget {
  const NavigationArrowButton({
    super.key,
    required this.previous,
    required this.label,
    required this.onPressed,
    this.size = 88,
    this.iconSize = 44,
    this.showLabel = false,
    this.expanded = false,
  });

  final bool previous;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool showLabel;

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
        Size(showLabel ? 0 : size, size),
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
