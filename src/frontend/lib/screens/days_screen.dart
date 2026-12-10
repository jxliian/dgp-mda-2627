// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Para pictogramas futuros (ARASAAC), facilitar su integración con recursos compartidos; no llamar la API desde cada pantalla.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/domain.dart';
import '../state/app_state.dart';
import '../services/pictogram_provider.dart';
import '../ui/ui.dart';
import 'agenda_screen.dart';

/// Selector de día de la semana, con fichas grandes y nombres completos.
///
/// Sirve para dos cosas. Abierto desde la agenda es un **selector**: devuelve
/// el día elegido y se cierra. Como **pantalla principal** del alumno ---lo
/// decide su ajuste «pantalla principal: tareas»--- no devuelve nada ni tiene
/// a dónde volver: al elegir un día abre la agenda de ese día.
class DaysScreen extends StatefulWidget {
  const DaysScreen({
    super.key,
    required this.selected,
    this.isHomeScreen = false,
    this.student,
  });

  final DateTime selected;

  /// Es la primera pantalla del alumno: sin botón de volver.
  final bool isHomeScreen;

  /// Alumno cuya agenda se abre al elegir día. Solo hace falta como portada.
  final AppUser? student;

  @override
  State<DaysScreen> createState() => _DaysScreenState();
}

class _DaysScreenState extends State<DaysScreen> {
  late DateTime lunes;

  @override
  void initState() {
    super.initState();
    lunes = widget.selected.subtract(
      Duration(days: widget.selected.weekday - 1),
    );
  }

  void cambiarSemana(int dias) =>
      setState(() => lunes = lunes.add(Duration(days: dias)));

  /// El alumno puede tener limitado cuántos días ve de una vez.
  int get diasVisibles {
    final state = AppScope.of(context);
    return state.student ? state.access.number('ndays_visible').clamp(1, 7) : 7;
  }

  static const _separacion = 14.0;
  static const _anchoMinimoFicha = 140.0;

  /// Al elegir un día: como portada se entra en su agenda; como selector se
  /// devuelve la fecha a quien lo abrió.
  Future<void> elegir(DateTime dia) async {
    final alumno = widget.student;
    if (!widget.isHomeScreen || alumno == null) {
      Navigator.pop(context, dia);
      return;
    }
    await openPage<bool>(
      context,
      AgendaScreen(student: alumno, initialDay: dia),
    );
  }

  @override
  Widget build(BuildContext context) => PageShell(
    showBackButton: !widget.isHomeScreen,
    title: 'Elige un día',
    subtitle: 'Semana del ${DateFormat('d MMMM', 'es').format(lunes)}',
    child: Column(
      children: [
        const SizedBox(height: 16),
        // La semana entera cabe en una fila cuando hay sitio. Con fichas de
        // ancho fijo se partía en dos o tres filas y había que desplazar para
        // ver el viernes.
        LayoutBuilder(
          builder: (context, restricciones) {
            // El mínimo no crece con la letra: siete fichas estrechas con el
            // nombre en dos líneas ocupan menos alto que cuatro anchas en dos
            // filas, que es lo que salía al escalarlo.
            const minimo = _anchoMinimoFicha;
            var columnas = diasVisibles;
            double anchoDe(int n) =>
                (restricciones.maxWidth - _separacion * (n - 1)) / n;
            while (columnas > 1 && anchoDe(columnas) < minimo) {
              columnas = (columnas / 2).ceil();
            }
            final ancho = anchoDe(columnas);
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < diasVisibles; i++)
                  SizedBox(
                    width: ancho,
                    child: _ficha(lunes.add(Duration(days: i))),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        _navegacionDeSemana(),
      ],
    ),
  );

  Widget _ficha(DateTime dia) {
    final esHoy = sameDay(dia, DateTime.now());
    // Todos los días con su tira «L M X J V S D», también el de hoy: hoy ya se
    // distingue por el borde ámbar, y cambiarle el dibujo rompía la serie justo
    // en el día que más se mira.
    final pictograma = Pictograms.delDia(dia.weekday);
    final apretado = Pantalla.letraGrande(context);
    return ActionTile(
      title: DateFormat('EEEE', 'es').format(dia),
      subtitle: DateFormat('d MMM', 'es').format(dia),
      icon: Icons.today_outlined,
      // La tira es tres veces más ancha que alta: en una caja cuadrada se
      // quedaba diminuta y perdida dentro del marco.
      leading: pictograma == null
          ? null
          : ContentPicture(
              pictogramId: pictograma,
              icon: Icons.today_outlined,
              size: apretado ? 96 : 124,
              height: apretado ? 40 : 52,
            ),
      titleOnOneLine: true,
      vertical: true,
      edge: esHoy ? Paleta.ambar : Paleta.bosque,
      onTap: () => elegir(dia),
    );
  }

  Widget _navegacionDeSemana() => Pantalla.letraGrande(context)
      ? Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            NavigationArrowButton(
              previous: true,
              label: 'Semana anterior',
              onPressed: () => cambiarSemana(-7),
              size: 64,
              iconSize: 32,
            ),
            OutlinedButton(
              onPressed: () => elegir(DateTime.now()),
              child: const Text('Hoy'),
            ),
            NavigationArrowButton(
              previous: false,
              label: 'Semana siguiente',
              onPressed: () => cambiarSemana(7),
              size: 64,
              iconSize: 32,
            ),
          ],
        )
      : Wrap(
          spacing: 24,
          runSpacing: 14,
          alignment: WrapAlignment.center,
          children: [
            NavigationArrowButton(
              previous: true,
              label: 'Semana anterior',
              onPressed: () => cambiarSemana(-7),
              size: 64,
              iconSize: 32,
              showLabel: true,
            ),
            OutlinedButton(
              onPressed: () => elegir(DateTime.now()),
              child: const Text('Hoy'),
            ),
            NavigationArrowButton(
              previous: false,
              label: 'Semana siguiente',
              onPressed: () => cambiarSemana(7),
              size: 64,
              iconSize: 32,
              showLabel: true,
            ),
          ],
        );
}
