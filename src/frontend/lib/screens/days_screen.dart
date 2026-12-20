// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// objetivos táctiles amplios; diseño responsive para tablets y sin scroll;
// coherencia visual, posiciones estables, reutilización y hardcodeo mínimo.
// Los pictogramas de los días se resuelven desde el catálogo ARASAAC compartido.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/domain.dart';
import '../services/pictogram_provider.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'agenda_screen.dart';

/// Selector semanal de día. Como portada abre la agenda; desde otra pantalla
/// devuelve el día elegido a quien abrió el selector.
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

  Future<void> _irAHoy() {
    final hoy = DateTime.now();
    return elegir(DateTime(hoy.year, hoy.month, hoy.day));
  }

  String get etiquetaSemana {
    final domingo = lunes.add(const Duration(days: 6));
    final formatoFecha = DateFormat('dd/MM', 'es');
    return 'Semana ${formatoFecha.format(lunes)} - '
        '${formatoFecha.format(domingo)}';
  }

  /// El alumno puede tener limitado cuántos días ve de una vez.
  int get diasVisibles {
    final state = AppScope.of(context);
    return state.student ? state.access.number('ndays_visible').clamp(1, 7) : 7;
  }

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
    title: etiquetaSemana,
    subtitle: null,
    fitContentToViewport: true,
    child: Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final spacing =
                  constraints.maxWidth < Pantalla.media ? 10.0 : 18.0;
              final columnas =
                  ((constraints.maxWidth + spacing) / (156 + spacing))
                      .floor()
                      .clamp(1, math.min(5, diasVisibles))
                      .toInt();
              final filas = (diasVisibles / columnas).ceil();
              final anchoFicha =
                  (constraints.maxWidth - spacing * (columnas - 1)) / columnas;
              final altoDisponible = math.max(
                0.0,
                (constraints.maxHeight - spacing * (filas - 1)) / filas,
              );
              final altoFicha = math
                  .min(anchoFicha * 1.08, altoDisponible)
                  .toDouble();
              return Center(
                child: Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  children: [
                    for (var index = 0; index < diasVisibles; index++)
                      _ficha(
                        lunes.add(Duration(days: index)),
                        width: anchoFicha,
                        height: altoFicha,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: NavigationArrowButton(
                previous: true,
                label: 'Semana anterior',
                onPressed: () => cambiarSemana(-7),
                expanded: true,
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Ir al día de hoy',
              onTap: _irAHoy,
              child: ExcludeSemantics(
                child: Tooltip(
                  message: 'Ir al día de hoy',
                  child: FilledButton.tonal(
                    onPressed: _irAHoy,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(88, 88),
                      fixedSize: const Size(88, 88),
                      padding: EdgeInsets.zero,
                    ),
                    child: const PictogramIcon(
                      concept: 'hoy',
                      icon: Icons.today_outlined,
                      size: 80,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: NavigationArrowButton(
                previous: false,
                label: 'Semana siguiente',
                onPressed: () => cambiarSemana(7),
                expanded: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _ficha(DateTime dia, {required double width, required double height}) {
    final hoy = sameDay(dia, DateTime.now());
    final scheme = Theme.of(context).colorScheme;
    final pictograma = Pictograms.delDia(dia.weekday);
    final nombreDia = DateFormat('EEEE', 'es').format(dia);
    final fechaAccesible = DateFormat('EEEE d MMMM', 'es').format(dia);
    final escala = Pantalla.escalaDeTexto(context);
    final espacioTexto = math.min(42 * escala, height * .32).toDouble();
    final tamanoImagen = math
        .max(0.0, math.min(width - 28, height - espacioTexto - 20))
        .toDouble();
    final borde = hoy ? scheme.primary : scheme.outlineVariant;
    final fondo =
        hoy ? scheme.primaryContainer : scheme.surfaceContainerHighest;

    return Semantics(
      container: true,
      button: true,
      label: hoy ? '$fechaAccesible. Hoy.' : fechaAccesible,
      onTap: () => elegir(dia),
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: height,
          child: Material(
            color: fondo,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
              side: BorderSide(color: borde, width: hoy ? 3 : 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => elegir(dia),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ContentPicture(
                          pictogramId: pictograma,
                          icon: Icons.today_outlined,
                          size: tamanoImagen,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: espacioTexto,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            nombreDia,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 22 * escala,
                              fontWeight: FontWeight.w700,
                              color: hoy
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
