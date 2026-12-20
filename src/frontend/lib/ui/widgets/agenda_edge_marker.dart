// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas para
// lectores de pantalla, diseño responsive para tablets, evitar scroll y
// desplazamientos innecesarios, reutilizar ARASAAC desde el catálogo compartido.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'pictogram_icon.dart';

enum AgendaBoundary { schoolStart, recess, schoolEnd, bedtime }

/// Pictograma temporal anclado al borde de la agenda del alumno.
class AgendaEdgeMarker extends StatelessWidget {
  const AgendaEdgeMarker({
    super.key,
    required this.boundary,
    required this.time,
    required this.leading,
    required this.height,
    required this.onTap,
    this.isNow = false,
  });

  final AgendaBoundary boundary;
  final String time;
  final bool leading;
  final double height;
  final VoidCallback onTap;
  final bool isNow;

  static double responsiveWidth(double screenWidth) =>
      (screenWidth * .07).clamp(96.0, 132.0).toDouble();

  String get _concept => switch (boundary) {
    AgendaBoundary.schoolStart => 'inicio_clases',
    AgendaBoundary.recess => 'recreo',
    AgendaBoundary.schoolEnd => leading ? 'colegio' : 'fin_clases',
    AgendaBoundary.bedtime => 'dormir',
  };

  IconData get _fallback => switch (boundary) {
    AgendaBoundary.schoolStart => Icons.school_outlined,
    AgendaBoundary.recess => Icons.sports_soccer,
    AgendaBoundary.schoolEnd =>
      leading ? Icons.school_outlined : Icons.exit_to_app,
    AgendaBoundary.bedtime => Icons.bedtime_outlined,
  };

  String _description(String hour) => switch (boundary) {
    AgendaBoundary.schoolStart => 'Inicio de clases a las $hour.',
    AgendaBoundary.recess => leading
        ? 'Hora del recreo: $hour. Está antes de las actividades de esta página.'
        : 'Hora del recreo: $hour. Está después de las actividades de esta página.',
    AgendaBoundary.schoolEnd => leading
        ? 'Fin de clases a las $hour. Está antes de las actividades de esta página.'
        : 'Fin de clases a las $hour. Está después de las actividades de esta página.',
    AgendaBoundary.bedtime => leading
        ? 'Hora de dormir: $hour. Está antes de las actividades de esta página.'
        : 'Hora de dormir: $hour. Está después de las actividades de esta página.',
  };

  String get _interactionHint => switch (boundary) {
    AgendaBoundary.schoolStart => leading
        ? 'Ir al tramo anterior al inicio de clases.'
        : 'Ir al tramo de inicio de clases.',
    AgendaBoundary.recess => leading
        ? 'Ir al tramo anterior al recreo.'
        : 'Ir al tramo posterior al recreo.',
    AgendaBoundary.schoolEnd => leading
        ? 'Ir al tramo anterior al fin de clases.'
        : 'Ir al tramo posterior al fin de clases.',
    AgendaBoundary.bedtime => leading
        ? 'Ir al tramo anterior a la hora de dormir.'
        : 'Ir al tramo de dormir o a la última página.',
  };

  String get _shortLabel => switch (boundary) {
    AgendaBoundary.schoolStart => 'Inicio',
    AgendaBoundary.recess => 'Recreo',
    AgendaBoundary.schoolEnd => leading ? 'Colegio' : 'Salida',
    AgendaBoundary.bedtime => 'Dormir',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hora = time.length >= 5 ? time.substring(0, 5) : time;
    final ancho = responsiveWidth(MediaQuery.sizeOf(context).width);
    final tamanoPictograma = math
        .max(0.0, math.min(ancho * .92, height - (isNow ? 68 : 48)))
        .toDouble();
    final colorBorde = isNow
        ? theme.colorScheme.primary
        : theme.colorScheme.outline;

    final borderRadius = BorderRadius.horizontal(
      left: Radius.circular(leading ? 0 : 20),
      right: Radius.circular(leading ? 20 : 0),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      label: '${_description(hora)}${isNow ? ' Ahora.' : ''}',
      hint: _interactionHint,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Ink(
              width: ancho,
              height: height,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isNow
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.secondaryContainer,
                border: Border.all(
                  color: colorBorde,
                  width: isNow ? 4 : 2,
                ),
                borderRadius: borderRadius,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isNow) ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        child: Text(
                          'Ahora',
                          style: TextStyle(
                            color: theme.colorScheme.onPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  PictogramIcon(
                    // Inicio, fin y dormir usan pictogramas del catálogo
                    // compartido; esta vista solo solicita el concepto.
                    concept: _concept,
                    icon: _fallback,
                    size: tamanoPictograma,
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _shortLabel,
                      maxLines: 1,
                      style: TextStyle(
                        color: isNow
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
