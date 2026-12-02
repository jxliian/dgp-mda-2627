import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../services/pictogram_provider.dart';
import '../theme.dart';

/// Apoyo visual de una tarea: su pictograma de ARASAAC, su imagen propia o,
/// si no tiene ninguno, un icono deducido del título.
///
/// Es decorativo: el título de la tarea ya dice lo mismo, así que se oculta a
/// los lectores de pantalla para no repetir información. Si el pictograma no
/// se puede cargar, se muestra el icono de respaldo y la pantalla sigue
/// funcionando; el título conserva la información para el usuario.
/// La imagen la entrega el proveedor compartido (`Pictograms`), que devuelve
/// siempre el mismo objeto para un mismo número: así la caché de Flutter la
/// reconoce y no se pide una vez por tarjeta. `taskIcon()` sigue dando el
/// icono de respaldo a partir de palabras del título, para las tareas a las
/// que nadie ha elegido pictograma.
class ContentPicture extends StatelessWidget {
  const ContentPicture({
    super.key,
    required this.icon,
    this.bytes,
    this.pictogramId,
    this.size = 90,
    this.height,
  });

  final IconData icon;
  final Uint8List? bytes;

  /// Número del pictograma de ARASAAC, si la tarea o el paso tiene uno.
  final int? pictogramId;
  final double size;

  /// Alto de la caja cuando el dibujo no es cuadrado. Por defecto, el mismo
  /// que el ancho.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Medidas.radioControl),
          border: Border.all(
            color: scheme.outlineVariant,
            width: Medidas.trazo,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            Medidas.radioControl - Medidas.trazo,
          ),
          child: SizedBox(
            width: size,
            height: height ?? size,
            child: _contenido(scheme),
          ),
        ),
      ),
    );
  }

  Widget _contenido(ColorScheme scheme) {
    if (pictogramId != null) {
      return Image(
        image: Pictograms.compartido.imagen(pictogramId!),
        fit: BoxFit.contain,
        // El pictograma se dibuja sobre blanco: ARASAAC los sirve con fondo
        // transparente y pensados para verse sobre papel.
        color: null,
        errorBuilder: (context, error, stack) => _respaldo(scheme),
        loadingBuilder: (context, child, progreso) =>
            progreso == null ? child : _respaldo(scheme),
      );
    }
    if (bytes != null) return Image.memory(bytes!, fit: BoxFit.cover);
    return _respaldo(scheme);
  }

  /// Lo que se ve cuando no hay pictograma, todavía no ha llegado o no se ha
  /// podido traer. Nunca una imagen rota.
  Widget _respaldo(ColorScheme scheme) => ColoredBox(
    color: scheme.primaryContainer,
    child: Icon(
      icon,
      size: (height ?? size) * .52,
      color: scheme.onPrimaryContainer,
    ),
  );
}

/// Icono que acompaña a una tarea, deducido de su título.
IconData taskIcon(String title) {
  final texto = title.toLowerCase();
  const porPalabra = {
    'mochila': Icons.backpack_outlined,
    'planta': Icons.local_florist_outlined,
    'regar': Icons.local_florist_outlined,
    'leer': Icons.menu_book_outlined,
    'cuento': Icons.menu_book_outlined,
    'comer': Icons.restaurant_outlined,
    'comedor': Icons.restaurant_outlined,
    'copia': Icons.print_outlined,
  };
  for (final entrada in porPalabra.entries) {
    if (texto.contains(entrada.key)) return entrada.value;
  }
  return Icons.checklist_outlined;
}
