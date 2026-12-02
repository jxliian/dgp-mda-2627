import 'package:flutter/material.dart';
import '../theme.dart';

/// Acciones al pie del contenido de una pantalla, siempre en el mismo sitio.
///
/// Esta es la regla de colocación del proyecto, y esta clase es el único sitio
/// donde se escribe:
///
///  1. **La acción principal cierra la pantalla por la derecha.** Es la única
///     rellena y siempre la última que se lee.
///  2. **Las acciones secundarias van a su izquierda**, en el orden en que se
///     pasan, con contorno.
///  3. **La acción destructiva va sola, en una fila aparte y debajo**, separada
///     del resto. Nunca al lado de la principal: son dos decisiones distintas y
///     una de ellas no se puede deshacer.
///  4. Nada va después. Si una pantalla necesita algo más, va antes de aquí.
///  5. **Con [symmetric], dos acciones del mismo peso se reparten el ancho a
///     partes iguales.** Es la pantalla del alumno: si una de las dos salidas
///     ---«he hecho este paso» y «hoy no he podido»--- se ve más pequeña que la
///     otra, deja de ser una elección.
///
/// Las acciones de navegación ---abrir otra pantalla--- no son acciones de
/// cierre: van arriba, junto al contenido con el que tienen que ver, no aquí.
class ScreenActions extends StatelessWidget {
  const ScreenActions({
    super.key,
    this.primary,
    this.secondary = const [],
    this.destructive,
    this.topPadding = 30,
    this.symmetric = false,
  });

  /// Acción principal de la pantalla. Rellena y a la derecha del todo.
  final Widget? primary;

  /// Acciones secundarias, de izquierda a derecha, antes de la principal.
  final List<Widget> secondary;

  /// Acción que destruye algo. Fila propia, debajo y separada.
  final Widget? destructive;

  final double topPadding;

  /// Reparte el ancho entre la acción principal y la secundaria, del mismo
  /// tamaño las dos. Solo se aplica cuando son exactamente esas dos: con más
  /// acciones se vuelve a la colocación de siempre.
  final bool symmetric;

  bool get _enParejaSimetrica =>
      symmetric && primary != null && secondary.length == 1;

  /// Los botones ya son grandes por sí mismos: dejar que su rótulo crezca al
  /// doble los parte en dos líneas y roba alto al contenido, que es lo que de
  /// verdad hay que poder leer.
  static const _maximoDelRotulo = 1.4;

  @override
  Widget build(BuildContext context) => EscalaTextoPerfil.limitarTextoDeControl(
    context,
    Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_enParejaSimetrica)
            Row(
              children: [
                Expanded(child: secondary.single),
                const SizedBox(width: 20),
                Expanded(child: primary!),
              ],
            )
          else if (primary != null || secondary.isNotEmpty)
            Wrap(
              spacing: 20,
              runSpacing: 14,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [...secondary, ?primary],
            ),
          if (destructive != null) ...[
            const SizedBox(height: 26),
            Align(alignment: Alignment.centerLeft, child: destructive),
          ],
        ],
      ),
    ),
    maxFactor: _maximoDelRotulo,
  );
}
