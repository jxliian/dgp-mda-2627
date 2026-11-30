import 'dart:math';
import 'package:flutter/material.dart';
import '../theme.dart';

/// Confeti de refuerzo: cae una vez, de arriba abajo, y se queda quieto.
///
/// Ocupa todo el espacio que le den y no atiende a pulsaciones, así que se pone
/// detrás del contenido. Si el sistema tiene las animaciones reducidas, se
/// dibuja parado a media caída en lugar de moverse.
class Confetti extends StatefulWidget {
  const Confetti({super.key, this.papeles = 44});

  final int papeles;

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController control = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late final List<_Papelito> papelitos = _Papelito.generar(widget.papeles);

  @override
  void initState() {
    super.initState();
    control.forward();
  }

  @override
  void dispose() {
    control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sinMovimiento = MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: control,
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _ConfetiPainter(
              papelitos,
              avance: sinMovimiento ? .35 : control.value,
            ),
          ),
        ),
      ),
    );
  }
}

/// Un papelito de confeti con su trayectoria ya sorteada.
class _Papelito {
  const _Papelito({
    required this.x,
    required this.retraso,
    required this.giro,
    required this.ancho,
    required this.color,
    required this.deriva,
  });

  final double x;
  final double retraso;
  final double giro;
  final double ancho;
  final Color color;
  final double deriva;

  static const _colores = [
    Paleta.bosque,
    Paleta.terracota,
    Paleta.ambar,
    Paleta.bosqueTinta,
  ];

  static List<_Papelito> generar(int cuantos) {
    // Semilla fija: la celebración se ve igual en cada tarea terminada, que
    // es lo que la vuelve reconocible.
    final azar = Random(7);
    return [
      for (var i = 0; i < cuantos; i++)
        _Papelito(
          x: azar.nextDouble(),
          retraso: azar.nextDouble() * .45,
          giro: azar.nextDouble() * pi,
          ancho: 10 + azar.nextDouble() * 12,
          color: _colores[i % _colores.length],
          deriva: (azar.nextDouble() - .5) * .22,
        ),
    ];
  }
}

class _ConfetiPainter extends CustomPainter {
  const _ConfetiPainter(this.papelitos, {required this.avance});

  final List<_Papelito> papelitos;
  final double avance;

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()..style = PaintingStyle.fill;
    for (final papelito in papelitos) {
      final recorrido = ((avance - papelito.retraso) / (1 - papelito.retraso))
          .clamp(0.0, 1.0);
      if (recorrido <= 0) continue;
      final y = recorrido * (size.height + 60) - 30;
      final x = (papelito.x + papelito.deriva * recorrido) * size.width;
      pincel.color = papelito.color.withValues(alpha: 1 - recorrido * .35);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(papelito.giro + recorrido * 5)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: papelito.ancho,
              height: papelito.ancho * .55,
            ),
            const Radius.circular(2),
          ),
          pincel,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfetiPainter oldDelegate) =>
      oldDelegate.avance != avance;
}
