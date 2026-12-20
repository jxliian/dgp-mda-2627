// Pautas de calidad: prioriza las siguientes pautas: mostrar horas comprensibles y accesibles,
// adaptar el tamaño al espacio y reutilizar la representación en toda la agenda.
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Representación digital de la hora inicial de una tarea.
///
/// Nota de Pablo Hernández para futuros programadores:
/// No buscar pictogramas de hora por frases: ARASAAC puede devolver relojes
/// analógicos y el pictograma digital genérico puede mostrar una hora fija
/// distinta. Las variantes pictográficas digitales por hora quedan pendientes
/// de incorporar como colección identificada por hora. No dibujar ni inventar
/// pictogramas desde la interfaz.
class DigitalTaskTime extends StatelessWidget {
  const DigitalTaskTime({super.key, required this.time, required this.label});

  final TimeOfDay? time;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final display = time == null
        ? '—'
        : '${time!.hour.toString().padLeft(2, '0')}:'
              '${time!.minute.toString().padLeft(2, '0')}';
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: _horaDigital(context, display),
        ),
      ),
    );
  }

  Widget _horaDigital(BuildContext context, String display) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          display,
          maxLines: 1,
          style: TextStyle(
            color: scheme.onSurface,
            fontFamily: 'monospace',
            fontFeatures: const [FontFeature.tabularFigures()],
            fontWeight: FontWeight.w700,
            fontSize: 24,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

/// Casilla de hora de la agenda. Comparte borde, fondo y representación
/// digital para que la hora conserve el mismo aspecto en agenda y detalle.
class DigitalTaskTimeCard extends StatelessWidget {
  const DigitalTaskTimeCard({
    super.key,
    required this.time,
    required this.label,
    required this.size,
    this.highlighted = false,
  });

  final TimeOfDay? time;
  final String label;
  final double size;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: highlighted
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        border: Border.all(
          color: highlighted ? scheme.primary : scheme.outline,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(Medidas.radioControl),
      ),
      child: Padding(
        padding: EdgeInsets.all(size * .11),
        child: DigitalTaskTime(time: time, label: label),
      ),
    );
  }
}
