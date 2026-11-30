import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/task_timer.dart';

/// El sector coloreado representa el tiempo que todavía queda.
class TaskCountdown extends StatelessWidget {
  const TaskCountdown({
    super.key,
    required this.timer,
    required this.paused,
    this.diameter = 112,
  });

  final TaskTimer timer;
  final bool paused;
  final double diameter;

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
                        background: scheme.surface,
                        outline: scheme.primary,
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.surface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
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
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    paused ? 'En pausa' : 'Queda',
                    style: const TextStyle(fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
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
    required this.background,
    required this.outline,
  });
  final double fraction;
  final Color fill;
  final Color background;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(2);
    canvas.drawOval(rect, Paint()..color = background);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * fraction,
      true,
      Paint()..color = fill,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CountdownPainter oldDelegate) =>
      fraction != oldDelegate.fraction ||
      fill != oldDelegate.fill ||
      background != oldDelegate.background ||
      outline != oldDelegate.outline;
}
