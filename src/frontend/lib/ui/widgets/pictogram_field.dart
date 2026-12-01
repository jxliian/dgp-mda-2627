import 'package:flutter/material.dart';

import 'content_picture.dart';

/// Pictograma de una tarea o de un paso, con su forma de cambiarlo.
///
/// El dibujo **es** el botón. Tenerlo separado del rótulo que lo abría
/// confundía: lo que se ve pulsable ---la imagen--- no hacía nada, y lo que
/// hacía algo ---un texto suelto--- no parecía un botón.
class PictogramField extends StatelessWidget {
  const PictogramField({
    super.key,
    required this.pictogramId,
    required this.icon,
    required this.onPick,
    required this.onClear,
    this.enabled = true,
    this.size = 92,
  });

  /// Pictograma elegido, o `null` si todavía no hay ninguno.
  final int? pictogramId;

  /// Icono de respaldo mientras no hay dibujo o no se puede traer.
  final IconData icon;
  final VoidCallback onPick;
  final VoidCallback onClear;
  final bool enabled;
  final double size;

  bool get _tiene => pictogramId != null;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        button: true,
        label: _tiene
            ? 'Cambiar el pictograma de ARASAAC'
            : 'Elegir un pictograma de ARASAAC',
        excludeSemantics: true,
        // El ancho lo manda el dibujo, no el rótulo: si mandara el rótulo, el
        // botón crecería y estrujaría al campo que tiene al lado.
        child: SizedBox(
          width: size + 20,
          child: OutlinedButton(
            onPressed: enabled ? onPick : null,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.all(8),
              minimumSize: Size.zero,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ContentPicture(
                  pictogramId: pictogramId,
                  icon: icon,
                  size: size - 4,
                ),
                const SizedBox(height: 6),
                Text(
                  _tiene ? 'Cambiar' : 'Elegir dibujo',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
      if (_tiene)
        TextButton.icon(
          onPressed: enabled ? onClear : null,
          icon: const Icon(Icons.hide_image_outlined, size: 20),
          label: const Text('Quitar', style: TextStyle(fontSize: 14)),
        ),
    ],
  );
}
