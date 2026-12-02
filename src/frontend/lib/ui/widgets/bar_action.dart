import 'package:flutter/material.dart';
import '../theme.dart';
import 'pictogram_icon.dart';

/// Botón de la barra superior.
///
/// Todos los de la barra son este mismo widget ---volver, las acciones de la
/// pantalla, inicio, ajustes y salir---, así que tienen idéntico contorno,
/// altura y tipografía. Mezclar botones de contorno con botones de texto hacía
/// que unos parecieran más importantes que otros sin que lo fueran.
///
/// Es más bajo que un botón de contenido porque una barra con botones de 84 dp
/// se come la pantalla; sigue muy por encima del objetivo táctil mínimo.
class BarAction extends StatelessWidget {
  const BarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.height = Medidas.alturaBotonMenor,
    this.iconSize = 24,
    this.fontSize = 16,
    this.concept,
  });

  final IconData icon;

  /// Concepto del catálogo de pictogramas; sin él se queda el icono.
  final String? concept;
  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double iconSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) => EscalaTextoPerfil.limitarTextoDeControl(
    context,
    OutlinedButton.icon(
      onPressed: onPressed,
      icon: concept == null
          ? Icon(icon, size: iconSize)
          : PictogramIcon(concept: concept!, icon: icon, size: iconSize),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, height),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
      ),
    ),
    maxFactor: 1.3,
  );
}
