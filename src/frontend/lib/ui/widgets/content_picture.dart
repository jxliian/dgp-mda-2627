import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../services/content_images.dart';
import '../../services/pictogram_provider.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// Apoyo visual de una tarea o de un paso: su imagen propia, su pictograma de
/// ARASAAC o, si no tiene ninguno, un icono deducido del título.
///
/// **Manda la imagen propia.** Una foto de la mochila de ese alumno, en su
/// percha, guía mejor que un dibujo genérico de una mochila; el pictograma
/// queda de respaldo para las tareas y los pasos a los que nadie ha puesto
/// foto. Los bytes no vienen en el listado: viene una dirección (`imageUrl`),
/// y de traerla se encarga el proveedor compartido.
///
/// El pictograma es decorativo ---el título de la tarea ya dice lo mismo, así
/// que se oculta a los lectores de pantalla para no repetir información---,
/// pero **la imagen propia no**: lleva su texto alternativo, que el servidor
/// obliga a que exista, y que cuenta algo que el título no dice. Por eso,
/// cuando hay foto con texto, se anuncia como imagen en lugar de ocultarse.
///
/// Si un dibujo no se puede cargar se enseña el icono de respaldo y la
/// pantalla sigue funcionando: nunca una imagen rota, y el título conserva la
/// información. `taskIcon()` deduce ese icono de las palabras del título.
class ContentPicture extends StatefulWidget {
  const ContentPicture({
    super.key,
    required this.icon,
    this.bytes,
    this.imageUrl,
    this.alt,
    this.pictogramId,
    this.size = 90,
    this.height,
  });

  final IconData icon;

  /// Bytes que ya se tienen: una imagen recién elegida, antes de subirla, o
  /// la de una tarea que estaba en memoria.
  final Uint8List? bytes;

  /// Dirección de la imagen propia en el servidor, si la tiene.
  final String? imageUrl;

  /// Texto alternativo de la imagen propia.
  final String? alt;

  /// Número del pictograma de ARASAAC, si la tarea o el paso tiene uno.
  final int? pictogramId;
  final double size;

  /// Alto de la caja cuando el dibujo no es cuadrado. Por defecto, el mismo
  /// que el ancho.
  final double? height;

  @override
  State<ContentPicture> createState() => _ContentPictureState();
}

class _ContentPictureState extends State<ContentPicture> {
  /// Imagen propia ya traída. Mientras no llegue se enseña el respaldo, así
  /// que la caja nunca aparece vacía ni da un salto de tamaño.
  MemoryImage? propia;

  /// Dirección que ya se ha pedido, para no repetir la petición en cada
  /// cambio de dependencias.
  String? pedida;

  /// La petición va aquí y no en `initState` porque necesita el repositorio
  /// de la sesión, y un `InheritedWidget` no puede consultarse antes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _traer();
  }

  @override
  void didUpdateWidget(ContentPicture viejo) {
    super.didUpdateWidget(viejo);
    if (viejo.imageUrl != widget.imageUrl) {
      propia = _deLaCache();
      _traer();
    }
  }

  MemoryImage? _deLaCache() {
    final url = widget.imageUrl;
    return url == null ? null : ContentImages.compartido.enCache(url);
  }

  Future<void> _traer() async {
    final url = widget.imageUrl;
    if (url == null || url == pedida) return;
    pedida = url;
    propia ??= _deLaCache();
    if (propia != null) return;
    final imagen = await ContentImages.compartido.imagen(
      AppScope.of(context).repository,
      url,
    );
    if (mounted && imagen != null && widget.imageUrl == url) {
      setState(() => propia = imagen);
    }
  }

  /// La imagen propia: la recién elegida, o la que se ha traído.
  ImageProvider? get _imagenPropia =>
      widget.bytes != null ? MemoryImage(widget.bytes!) : propia;

  /// El texto alternativo solo acompaña a una imagen propia que se esté
  /// viendo; un pictograma no lo lleva.
  String? get _texto {
    final alt = widget.alt?.trim();
    if (_imagenPropia == null || alt == null || alt.isEmpty) return null;
    return alt;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final texto = _texto;
    final caja = _caja(scheme);
    return texto == null
        ? ExcludeSemantics(child: caja)
        : Semantics(image: true, label: texto, child: caja);
  }

  Widget _caja(ColorScheme scheme) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(Medidas.radioControl),
      border: Border.all(color: scheme.outlineVariant, width: Medidas.trazo),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Medidas.radioControl - Medidas.trazo),
      child: SizedBox(
        width: widget.size,
        height: widget.height ?? widget.size,
        child: _contenido(scheme),
      ),
    ),
  );

  Widget _contenido(ColorScheme scheme) {
    // La foto propia va primero: guía mejor que un dibujo genérico.
    final propia = _imagenPropia;
    if (propia != null) {
      return Image(
        image: propia,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => _conPictograma(scheme),
      );
    }
    return _conPictograma(scheme);
  }

  Widget _conPictograma(ColorScheme scheme) {
    final pictograma = widget.pictogramId;
    if (pictograma != null) {
      return Image(
        image: Pictograms.compartido.imagen(pictograma),
        fit: BoxFit.contain,
        // El pictograma se dibuja sobre blanco: ARASAAC los sirve con fondo
        // transparente y pensados para verse sobre papel.
        color: null,
        errorBuilder: (context, error, stack) => _respaldo(scheme),
        loadingBuilder: (context, child, progreso) =>
            progreso == null ? child : _respaldo(scheme),
      );
    }
    return _respaldo(scheme);
  }

  /// Lo que se ve cuando no hay dibujo, todavía no ha llegado o no se ha
  /// podido traer. Nunca una imagen rota.
  Widget _respaldo(ColorScheme scheme) => ColoredBox(
    color: scheme.primaryContainer,
    child: Icon(
      widget.icon,
      size: (widget.height ?? widget.size) * .52,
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
