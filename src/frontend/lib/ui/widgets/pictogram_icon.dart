// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con contraste y semántica,
// diseño responsive sin cambiar objetivos táctiles, coherencia visual y
// reutilización del proveedor compartido de pictogramas.
import 'package:flutter/material.dart';

import '../../services/pictogram_provider.dart';

/// Icono de un botón resuelto como pictograma de ARASAAC.
///
/// Ocupa exactamente el mismo cuadro que el icono al que sustituye, de modo que
/// ninguna barra ni ninguna ficha cambia de alto al ponerlo. Si el pictograma
/// no llega ---sin red, número retirado--- queda el icono de siempre: el botón
/// nunca se queda vacío ni enseña una imagen rota.
class PictogramIcon extends StatelessWidget {
  const PictogramIcon({
    super.key,
    required this.concept,
    required this.icon,
    required this.size,
  });

  /// Concepto del catálogo de la interfaz (`Pictograms.delInterfaz`).
  final String concept;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final id = Pictograms.delInterfaz(concept);
    final respaldo = Icon(icon, size: size);
    if (id == null) return respaldo;
    return SizedBox.square(
      dimension: size,
      child: Image(
        image: Pictograms.compartido.imagen(id),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => respaldo,
        loadingBuilder: (context, child, progreso) =>
            progreso == null ? child : respaldo,
      ),
    );
  }
}
