import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../services/arasaac.dart';
import '../theme.dart';

/// Apoyo visual de una tarea: su pictograma de ARASAAC, su imagen propia o,
/// si no tiene ninguno, un icono deducido del título.
///
/// Es decorativo: el título de la tarea ya dice lo mismo, así que se oculta a
/// los lectores de pantalla para no repetir información. Si el pictograma no
/// se puede cargar, se muestra el icono de respaldo y la pantalla sigue
/// funcionando; el título conserva la información para el usuario.
/// ARASAAC (pendiente): este widget es un punto visual de sustitución, pero
/// `taskIcon()` todavía asigna iconos Material mediante palabras del título.
/// Cuando exista contrato de pictogramas, resolverlos con una clave estable de
/// tarea y un proveedor/caché compartido, nunca con peticiones por tarjeta.
/// Mantener el marco y el encaje `contain`; ofrecer semántica si la imagen
/// aporta información que no esté ya expresada por el título.
class ContentPicture extends StatelessWidget {
  const ContentPicture({
    super.key,
    required this.icon,
    this.bytes,
    this.pictogramId,
    this.size = 90,
  });

  final IconData icon;
  final Uint8List? bytes;

  /// Número del pictograma de ARASAAC, si la tarea o el paso tiene uno.
  final int? pictogramId;
  final double size;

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
          child: SizedBox(width: size, height: size, child: _contenido(scheme)),
        ),
      ),
    );
  }

  Widget _contenido(ColorScheme scheme) {
    if (pictogramId != null) {
      return Image.network(
        Pictogram.urlDe(pictogramId!),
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
    child: Icon(icon, size: size * .52, color: scheme.onPrimaryContainer),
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
