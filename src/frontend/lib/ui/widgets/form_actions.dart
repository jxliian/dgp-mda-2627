import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme.dart';
import 'notice.dart';
import 'screen_actions.dart';

/// Cierre de un formulario: cancelar, guardar y, si la hay, la acción que
/// destruye lo que se está editando.
///
/// Es el caso particular de [ScreenActions] para formularios, y sigue su misma
/// regla: guardar a la derecha del todo, cancelar a su izquierda y la acción
/// destructiva sola en una fila debajo.
class FormActions extends StatelessWidget {
  const FormActions({
    super.key,
    required this.busy,
    required this.onSave,
    this.label = 'Guardar',
    this.onDelete,
    this.deleteLabel = 'Eliminar',
    this.topPadding = 30,
    this.canSave = true,
    this.responsive = false,
    this.errorMessage,
  });

  final bool busy;
  final VoidCallback onSave;
  final String label;
  final bool canSave;

  /// Acción destructiva de la pantalla; `null` si no la hay.
  final VoidCallback? onDelete;
  final String deleteLabel;

  /// Separación con el contenido de arriba. Se reduce en los formularios que
  /// van justos de alto en la tablet.
  final double topPadding;
  final bool responsive;

  /// Error shown above the actions when a responsive form save fails.
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    if (responsive && onDelete == null) {
      return _accionesAdaptables(context);
    }
    return _accionesEstandar(context);
  }

  Widget _accionesEstandar(BuildContext context) => ScreenActions(
    topPadding: topPadding,
    secondary: [
      OutlinedButton.icon(
        onPressed: busy ? null : () => Navigator.pop(context),
        icon: const Icon(Icons.close),
        label: const Text('Cancelar'),
      ),
    ],
    primary: FilledButton.icon(
      onPressed: busy || !canSave ? null : onSave,
      icon: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Guardando',
              ),
            )
          : const Icon(Icons.check),
      label: Text(busy ? 'Guardando…' : label),
    ),
    destructive: onDelete == null
        ? null
        : OutlinedButton.icon(
            onPressed: busy ? null : onDelete,
            icon: const Icon(Icons.delete_outline),
            label: Text(deleteLabel),
          ),
  );

  Widget _accionesAdaptables(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = MediaQuery.sizeOf(context);
      final ancho = constraints.maxWidth;
      final anchoBoton = math.min((ancho - 16) / 2, 360.0).toDouble();
      final altoBoton = viewport.height < 680
          ? Medidas.alturaBotonMenor
          : viewport.height < 860
          ? 72.0
          : Medidas.alturaBoton;
      final compacto = ancho < 520;
      final estilo = ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, altoBoton)),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: compacto ? 12 : 20, vertical: 10),
        ),
      );
      final cancelar = OutlinedButton.icon(
        style: estilo,
        onPressed: busy ? null : () => Navigator.pop(context),
        icon: const Icon(Icons.close),
        label: const Text('Cancelar'),
      );
      final guardar = FilledButton.icon(
        style: errorMessage == null
            ? estilo
            : estilo.copyWith(
                backgroundColor: WidgetStatePropertyAll(
                  Theme.of(context).colorScheme.error,
                ),
                foregroundColor: WidgetStatePropertyAll(
                  Theme.of(context).colorScheme.onError,
                ),
              ),
        onPressed: busy || !canSave ? null : onSave,
        icon: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: 'Guardando',
                ),
              )
            : const Icon(Icons.check),
        label: Text(busy ? 'Guardando…' : label),
      );
      return SizedBox(
        width: ancho,
        child: EscalaTextoPerfil.limitarTextoDeControl(
          context,
          Column(
            children: [
              if (errorMessage != null) ...[
                Notice(errorMessage!, error: true),
                const SizedBox(height: 10),
              ],
              Padding(
                padding: EdgeInsets.only(
                  top: math.min(topPadding, 16.0).toDouble(),
                ),
                child: compacto
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          cancelar,
                          if (errorMessage != null) ...[
                            const SizedBox(height: 8),
                            _indicadorError(context),
                          ],
                          const SizedBox(height: 10),
                          guardar,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: anchoBoton,
                                child: cancelar,
                              ),
                            ),
                          ),
                          if (errorMessage != null) ...[
                            _indicadorError(context),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: SizedBox(
                                width: anchoBoton,
                                child: guardar,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
          maxFactor: 1.4,
        ),
      );
    },
  );

  Widget _indicadorError(BuildContext context) => Semantics(
    label: 'No se pudieron guardar los cambios',
    child: ExcludeSemantics(
      child: Icon(
        Icons.close,
        size: 38,
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );
}

/// Pide confirmación antes de una acción que no se deshace sola. Devuelve
/// `true` solo si se confirma.
Future<bool> confirmDelete(
  BuildContext context,
  String title,
  String message, {
  String confirmLabel = 'Eliminar',
}) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmado ?? false;
}
