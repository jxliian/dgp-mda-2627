import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/task_timer.dart';

/// Aro que se vacía con el tiempo que queda de la tarea.
///
/// El aro es solo borde, sin relleno por dentro: así el tiempo en números cabe
/// en el centro sin que el sector que avanza se le eche encima. El número no
/// siempre está ---lo enciende el ajuste «Temporizador» de cada alumno---,
/// pero el aro sí, porque todas las tareas tienen duración.
class TaskCountdown extends StatelessWidget {
  const TaskCountdown({
    super.key,
    required this.timer,
    required this.paused,
    this.showTime = false,
    this.diameter = 112,
  });

  final TaskTimer timer;
  final bool paused;

  /// Escribe el tiempo que queda dentro del aro, en minutos y segundos.
  final bool showTime;
  final double diameter;

  /// Grosor del aro: proporcional, para que se lea igual de lejos en una
  /// tablet que en un móvil.
  double get _grosor => (diameter * .12).clamp(8.0, 14.0);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: timer,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      return Semantics(
        label: paused ? 'Temporizador en pausa' : 'Tiempo restante',
        value: timer.label,
        child: ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: SizedBox(
              width: diameter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: diameter,
                    child: CustomPaint(
                      painter: _CountdownPainter(
                        fraction: timer.fraction,
                        fill: scheme.primary,
                        track: scheme.primary.withValues(alpha: .18),
                        grosor: _grosor,
                      ),
                      child: showTime
                          ? Center(
                              child: Padding(
                                padding: EdgeInsets.all(_grosor + 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    timer.label,
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  // Parado, un aro quieto no se distingue de uno que avanza
                  // muy despacio: eso sí hay que decirlo.
                  if (paused) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'En pausa',
                      style: TextStyle(fontSize: 14),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _CountdownPainter extends CustomPainter {
  const _CountdownPainter({
    required this.fraction,
    required this.fill,
    required this.track,
    required this.grosor,
  });
  final double fraction;
  final Color fill;
  final Color track;
  final double grosor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(grosor / 2 + 1);
    final aro = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round;
    // El surco entero por debajo, para que se vea cuánto se ha ido.
    canvas.drawOval(rect, aro..color = track);
    if (fraction <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * fraction,
      false,
      aro..color = fill,
    );
  }

  @override
  bool shouldRepaint(_CountdownPainter oldDelegate) =>
      fraction != oldDelegate.fraction ||
      fill != oldDelegate.fill ||
      track != oldDelegate.track ||
      grosor != oldDelegate.grosor;
}
