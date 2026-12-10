import 'package:flutter/material.dart';
import '../theme.dart';

/// Mensaje de información o de error.
///
/// Es una región activa: cuando aparece, el lector de pantalla lo anuncia sin
/// que el usuario tenga que buscarlo.
class Notice extends StatelessWidget {
  const Notice(
    this.message, {
    super.key,
    this.error = false,
    this.action,
    this.compact = false,
  });

  static const compactVerticalMargin = 4.0;
  static const compactPadding = 10.0;
  static const compactIconSize = 20.0;
  static const compactIconSpacing = 10.0;
  static const compactFontSize = 15.0;
  static const compactLineHeight = 1.4;

  final String message;
  final bool error;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fondo = error ? Paleta.alertaSuave : Paleta.bosqueSuave;
    final tinta = error ? Paleta.alertaTinta : Paleta.bosqueTinta;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(
        vertical: compact ? compactVerticalMargin : 14,
      ),
      padding: EdgeInsets.all(compact ? compactPadding : 18),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(color: tinta, width: Medidas.trazo),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Solo el texto es región activa: la acción sigue siendo un botón
          // normal para el lector de pantalla.
          Semantics(
            liveRegion: true,
            label: error ? 'Error. $message' : message,
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  error ? Icons.error_outline : Icons.info_outline,
                  color: tinta,
                  size: compact ? compactIconSize : null,
                ),
                SizedBox(width: compact ? compactIconSpacing : 14),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: tinta,
                      fontSize: compact ? compactFontSize : 16,
                      height: compact ? compactLineHeight : 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 14), child: action),
        ],
      ),
    );
  }
}
