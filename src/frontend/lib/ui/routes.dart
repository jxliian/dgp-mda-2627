import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import 'widgets/app_error_dialog.dart';

/// Abre una pantalla encima de la actual y espera su resultado.
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Sustituye la pila actual por un destino raíz, sin dejar pantallas de acceso
/// intermedias que puedan reaparecer al usar atrás.
void replaceStackWithPage(BuildContext context, Widget page) =>
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => page),
      (_) => false,
    );

/// Comprueba el acceso al backend antes de abrir un formulario de credenciales.
/// Los modos de demostración no necesitan conexión.
Future<bool> ensureBackendConnection(BuildContext context) async {
  final repository = AppScope.of(context).repository;
  if (repository.isDemo) return true;
  try {
    await repository.checkConnection();
    return true;
  } on Object catch (error) {
    if (!context.mounted) return false;
    final message = error is ApiException && error.message.trim().isNotEmpty
        ? error.message
        : 'No se ha podido comprobar la conexión. Comprueba el servidor e inténtalo de nuevo.';
    await showAppErrorDialog(
      context,
      title: 'No se pudo conectar con el servidor',
      message: message,
      actionLabel: 'Entendido',
      actionIcon: Icons.check_outlined,
      onAction: () => Navigator.of(context).pop(),
    );
    return false;
  }
}

/// Vuelve a la pantalla de inicio de la sesión actual.
void goHome(BuildContext context) =>
    Navigator.of(context).popUntil((route) => route.isFirst);
