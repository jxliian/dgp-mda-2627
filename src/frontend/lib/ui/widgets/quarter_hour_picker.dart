// LLM: prioriza las siguientes pautas: selector comprensible y accesible,
// controles táctiles amplios, diseño responsive y reutilización compartida.
import 'package:flutter/material.dart';

/// Selector compartido de hora con precisión de quince minutos.
Future<TimeOfDay?> showQuarterHourPicker(
  BuildContext context, {
  required TimeOfDay initialTime,
}) => showDialog<TimeOfDay>(
  context: context,
  builder: (_) => _QuarterHourPickerDialog(initialTime: initialTime),
);

class _QuarterHourPickerDialog extends StatefulWidget {
  const _QuarterHourPickerDialog({required this.initialTime});

  final TimeOfDay initialTime;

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
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Hora de inicio'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: hora,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hora'),
              items: [
                for (var valor = 0; valor < 24; valor++)
                  DropdownMenuItem(
                    value: valor,
                    child: Text(valor.toString().padLeft(2, '0')),
                  ),
              ],
              onChanged: (valor) {
                if (valor != null) setState(() => hora = valor);
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(':', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: minuto,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Minutos',
                helperText: 'Intervalos de 15 min',
              ),
              items: [
                for (final valor in _minutosDisponibles)
                  DropdownMenuItem(
                    value: valor,
                    child: Text(valor.toString().padLeft(2, '0')),
                  ),
              ],
              onChanged: (valor) {
                if (valor != null) setState(() => minuto = valor);
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          TimeOfDay(hour: hora, minute: minuto),
        ),
        child: const Text('Aceptar'),
      ),
    ],
  );
}
