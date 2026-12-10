import 'package:flutter/material.dart';
import '../theme.dart';
import 'icon_action.dart';

/// Acceso entre las dos rutas públicas de la aplicación.
///
/// Mantiene la navegación de cabecera como pictograma y ofrece su nombre a
/// lectores de pantalla y al pasar el puntero. Los conceptos se resuelven por
/// el proveedor compartido, listos para pictogramas ARASAAC.
class AccessRouteButton extends StatelessWidget {
  const AccessRouteButton({
    super.key,
    required this.accessibleLabel,
    required this.concept,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
    this.busy = false,
    this.busyLabel = 'Comprobando conexión',
  });

  final String accessibleLabel;
  final String concept;
  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;
  final bool busy;
  final String busyLabel;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compacto =
        size.width < Pantalla.media ||
        size.height < Pantalla.altoHolgado ||
        Pantalla.letraGrande(context);
    final dimension = compacto ? 64.0 : 76.0;
    return Semantics(
      liveRegion: busy,
      child: IconAction(
        // Al comprobar la conexión se conserva el pictograma; solo se
        // desactiva el control para evitar pulsaciones duplicadas.
        concept: concept,
        icon: icon,
        label: busy ? busyLabel : accessibleLabel,
        onPressed: enabled && !busy ? onPressed : null,
        size: dimension,
        iconSize: compacto ? 38 : Medidas.dibujoDeBarra,
      ),
    );
  }
}
