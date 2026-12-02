import 'package:flutter/material.dart';
import '../theme.dart';
import 'pictogram_icon.dart';

/// Acción secundaria compacta, para cuando un botón con texto no cabe.
///
/// El texto descriptivo es obligatorio: es el nombre que anuncian los lectores
/// de pantalla y el que aparece al mantener el puntero encima. Conserva el
/// objetivo táctil mínimo de 56 dp.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = Medidas.alturaBotonMenor,
    this.iconSize = 24,
    this.concept,
  });

  final IconData icon;

  /// Concepto del catálogo de pictogramas; sin él se queda el icono.
  final String? concept;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: label,
    onPressed: onPressed,
    icon: concept == null
        ? Icon(icon, size: iconSize)
        : PictogramIcon(concept: concept!, icon: icon, size: iconSize),
    style: IconButton.styleFrom(
      minimumSize: Size(size, size),
      side: const BorderSide(
        color: Paleta.trazoControl,
        width: Medidas.trazoGrueso,
      ),
    ),
  );
}
