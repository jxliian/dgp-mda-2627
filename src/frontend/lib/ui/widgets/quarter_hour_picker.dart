// Pautas de calidad: prioriza las siguientes pautas: selector comprensible y accesible,
// controles táctiles amplios, diseño responsive, evitar textos secundarios no
// esenciales y reutilizar el selector compartido.
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Selector compartido de hora con precisión de quince minutos.
Future<TimeOfDay?> showQuarterHourPicker(
  BuildContext context, {
  required TimeOfDay initialTime,
  List<TimeOfDay>? allowedTimes,
}) async {
  if (allowedTimes?.isEmpty == true) return null;
  return showDialog<TimeOfDay>(
    context: context,
    useRootNavigator: false,
    builder: (_) => _QuarterHourPickerDialog(
      initialTime: initialTime,
      allowedTimes: allowedTimes,
    ),
  );
}

class _QuarterHourPickerDialog extends StatefulWidget {
  const _QuarterHourPickerDialog({required this.initialTime, this.allowedTimes});

  final TimeOfDay initialTime;
  final List<TimeOfDay>? allowedTimes;

  @override
  State<_QuarterHourPickerDialog> createState() =>
      _QuarterHourPickerDialogState();
}

class _QuarterHourPickerDialogState extends State<_QuarterHourPickerDialog> {
  late int hora;
  late int minuto;

  static const _minutosDisponibles = [0, 15, 30, 45];

  @override
  void initState() {
    super.initState();
    // Si se edita una hora antigua que no encaja en el intervalo, el selector
    // abre en el cuarto de hora más cercano; no modifica nada hasta confirmar.
    final cuartoRedondeado = (widget.initialTime.minute / 15).round();
    hora = (widget.initialTime.hour + cuartoRedondeado ~/ 4) % 24;
    minuto = (cuartoRedondeado % 4) * 15;
    final allowed = widget.allowedTimes;
    if (allowed != null && allowed.isNotEmpty) {
      final current = hora * 60 + minuto;
      final nearest = allowed.reduce((a, b) {
        final aDistance = (a.hour * 60 + a.minute - current).abs();
        final bDistance = (b.hour * 60 + b.minute - current).abs();
        return aDistance <= bDistance ? a : b;
      });
      hora = nearest.hour;
      minuto = nearest.minute;
    }
  }

  List<int> get _horasPermitidas {
    final allowed = widget.allowedTimes;
    if (allowed == null) return List.generate(24, (index) => index);
    final hours = allowed.map((time) => time.hour).toSet().toList()..sort();
    return hours;
  }

  bool _minutoPermitido(int hour, int minute) =>
      widget.allowedTimes == null ||
      widget.allowedTimes!.any(
        (time) => time.hour == hour && time.minute == minute,
      );

  List<int> get _minutosPermitidosDeHora => _minutosDisponibles
      .where((valor) => _minutoPermitido(hora, valor))
      .toList();

  void _cambiarHora(int incremento) {
    final horas = _horasPermitidas;
    final indice = horas.indexOf(hora);
    final destino = indice + incremento;
    if (indice < 0 || destino < 0 || destino >= horas.length) return;
    setState(() {
      hora = horas[destino];
      final minutos = _minutosPermitidosDeHora;
      if (!minutos.contains(minuto) && minutos.isNotEmpty) {
        minuto = minutos.reduce((a, b) {
          return (a - minuto).abs() <= (b - minuto).abs() ? a : b;
        });
      }
    });
  }

  void _cambiarMinuto(int incremento) {
    final minutos = _minutosPermitidosDeHora;
    if (minutos.length < 2) return;
    final indice = minutos.indexOf(minuto);
    if (indice < 0) return;
    setState(() {
      minuto = minutos[(indice + incremento + minutos.length) % minutos.length];
    });
  }

  Widget _controlDigital({
    required String nombre,
    required String valor,
    required VoidCallback? subir,
    required VoidCallback? bajar,
    required bool compacto,
  }) => Semantics(
    container: true,
    label: '$nombre: $valor',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: 'Sumar $nombre',
          onPressed: subir,
          icon: const Icon(Icons.add),
          style: IconButton.styleFrom(
            minimumSize: Size(compacto ? 56 : 68, compacto ? 54 : 62),
            fixedSize: Size(compacto ? 56 : 68, compacto ? 54 : 62),
          ),
        ),
        SizedBox(height: compacto ? 8 : 14),
        SizedBox(
          width: compacto ? 68 : 104,
          height: compacto ? 72 : 88,
          child: Center(
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                  width: 1.5,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  valor,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    fontFamily: 'monospace',
                    fontSize: compacto ? 32 : 48,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: compacto ? 8 : 14),
        IconButton.filledTonal(
          tooltip: 'Restar $nombre',
          onPressed: bajar,
          icon: const Icon(Icons.remove),
          style: IconButton.styleFrom(
            minimumSize: Size(compacto ? 56 : 68, compacto ? 54 : 62),
            fixedSize: Size(compacto ? 56 : 68, compacto ? 54 : 62),
          ),
        ),
      ],
    ),
  );

  Widget _selectorDigital(BuildContext context) {
    final horas = _horasPermitidas;
    final indiceHora = horas.indexOf(hora);
    final subidaDisponible = indiceHora >= 0 && indiceHora < horas.length - 1;
    final bajadaDisponible = indiceHora > 0;
    final minutosDisponibles = _minutosPermitidosDeHora.length > 1;
    final scheme = Theme.of(context).colorScheme;
    final compacto = MediaQuery.sizeOf(context).width < 380;
    return Container(
      width: (MediaQuery.sizeOf(context).width - 96)
          .clamp(180.0, 380.0)
          .toDouble(),
      padding: EdgeInsets.symmetric(horizontal: compacto ? 4 : 18, vertical: 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outline, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _controlDigital(
            nombre: 'hora',
            valor: hora.toString().padLeft(2, '0'),
            subir: subidaDisponible ? () => _cambiarHora(1) : null,
            bajar: bajadaDisponible ? () => _cambiarHora(-1) : null,
            compacto: compacto,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              ':',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          _controlDigital(
            nombre: 'minutos',
            valor: minuto.toString().padLeft(2, '0'),
            subir: minutosDisponibles ? () => _cambiarMinuto(1) : null,
            bajar: minutosDisponibles ? () => _cambiarMinuto(-1) : null,
            compacto: compacto,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final anchoDialogo = (screen.width - 96).clamp(180.0, 572.0).toDouble();
    return AlertDialog(
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 620),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      scrollable: screen.height < 420,
      title: const Text('Hora de inicio'),
      content: SizedBox(
        width: anchoDialogo,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _selectorDigital(context),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: anchoDialogo,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, Medidas.alturaBotonMenor),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, Medidas.alturaBoton),
                ),
                onPressed: () => Navigator.pop(
                  context,
                  TimeOfDay(hour: hora, minute: minuto),
                ),
                child: const Text('Aceptar'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
