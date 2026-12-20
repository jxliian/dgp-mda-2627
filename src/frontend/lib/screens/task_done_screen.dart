// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// controles táctiles amplios, diseño responsive para tablets, evitar scroll
// y desplazamientos innecesarios, mantener coherencia, reutilizar componentes
// y usar pictogramas ARASAAC desde el catálogo compartido.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/theme.dart';
import '../ui/widgets/confetti.dart';
import '../ui/widgets/page_shell.dart';

/// Pantalla de tarea terminada: el refuerzo positivo ocupa la pantalla entera.
///
/// A propósito no es una ventana emergente. Un diálogo pequeño encima de la
/// tarea deja ver lo de antes por detrás y no dice dónde está el alumno; una
/// pantalla con su título, su icono grande y una sola salida sí.
///
/// Se va sola [espera] después, que es el tiempo de leer la frase sin prisa, y
/// mientras tanto una barra enseña cuánto queda. El botón hace lo mismo al
/// momento, para quien no quiera esperar.
class TaskDoneScreen extends StatefulWidget {
  const TaskDoneScreen({
    super.key,
    required this.task,
    this.next,
    this.wait = espera,
  });

  /// Título de la tarea que se acaba de terminar.
  final String task;

  /// Título de la siguiente tarea sin completar del día, si queda alguna.
  final String? next;

  final Duration wait;

  /// Lo que tarda en volver sola a la lista de tareas.
  static const espera = Duration(seconds: 6);

  @override
  State<TaskDoneScreen> createState() => _TaskDoneScreenState();
}

class _TaskDoneScreenState extends State<TaskDoneScreen> {
  Timer? _vuelta;

  @override
  void initState() {
    super.initState();
    _vuelta = Timer(widget.wait, _volver);
  }

  @override
  void dispose() {
    _vuelta?.cancel();
    super.dispose();
  }

  String get _mensaje => widget.next == null
      ? 'Has terminado «${widget.task}». No te queda ninguna tarea para hoy.'
      : 'Has terminado «${widget.task}». La siguiente es «${widget.next}».';

  void _volver() {
    _vuelta?.cancel();
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return PageShell(
      title: '¡Muy bien!',
      centerHeader: true,
      child: Stack(
        children: [
          const Positioned.fill(child: Confetti()),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.emoji_events_outlined,
                    size: bajo ? 96 : 132,
                    color: Paleta.ambar,
                  ),
                  SizedBox(height: bajo ? 12 : 22),
                  Semantics(
                    liveRegion: true,
                    container: true,
                    label: '¡Tarea terminada! $_mensaje',
                    child: ExcludeSemantics(
                      child: Column(
                        children: [
                          Text(
                            '¡Tarea terminada!',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineLarge,
                          ),
                          SizedBox(height: bajo ? 10 : 16),
                          Text(
                            _mensaje,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: bajo ? 20 : 23,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: bajo ? 18 : 30),
                  _cuentaAtras(),
                  SizedBox(height: bajo ? 14 : 22),
                  FilledButton.icon(
                    onPressed: _volver,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Ir a mis tareas'),
                    style: FilledButton.styleFrom(
                      minimumSize: Size(0, bajo ? 72 : 88),
                      textStyle: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Cuánto queda para volver, en una barra que se vacía. No lleva número:
  /// la cuenta en voz alta de cada segundo estorba más que ayuda.
  Widget _cuentaAtras() => Semantics(
    label: 'Vuelves a tus tareas en unos segundos',
    excludeSemantics: true,
    child: Column(
      children: [
        const Text(
          'Vuelves a tus tareas en unos segundos.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, color: Paleta.tintaSuave),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: widget.wait,
            builder: (context, valor, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: valor,
                minHeight: 12,
                backgroundColor: Paleta.papel,
                color: Paleta.bosque,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
