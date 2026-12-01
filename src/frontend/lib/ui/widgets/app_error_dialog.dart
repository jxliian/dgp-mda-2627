import 'package:flutter/material.dart';

/// Muestra un error en un diálogo adaptable y accesible con una acción clara.
///
/// Las pantallas pueden reutilizarlo para fallos de carga, conexión o envío,
/// cambiando el mensaje y la acción según el contexto.
Future<void> showAppErrorDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
  IconData icon = Icons.error_outline,
  IconData actionIcon = Icons.home_outlined,
  bool barrierDismissible = false,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (_) => AppErrorDialog(
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      icon: icon,
      actionIcon: actionIcon,
    ),
  );
}

/// Contenido compartido de los diálogos de error de la aplicación.
class AppErrorDialog extends StatelessWidget {
  const AppErrorDialog({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.icon = Icons.error_outline,
    this.actionIcon = Icons.home_outlined,
  });

  static const _maxWidth = 720.0;
  static const _maxHeightFactor = .88;
  static const _inset = 24.0;
  static const _contentPadding = 32.0;
  static const _iconSize = 76.0;
  static const _actionHeight = 76.0;

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final IconData icon;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Dialog(
      insetPadding: const EdgeInsets.all(_inset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * _maxHeightFactor,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(_contentPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  icon,
                  size: _iconSize,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                liveRegion: true,
                label: '$title. $message',
                excludeSemantics: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  autofocus: true,
                  onPressed: onAction,
                  icon: Icon(actionIcon, size: 30),
                  label: Text(actionLabel, textAlign: TextAlign.center),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(_actionHeight),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 18,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
