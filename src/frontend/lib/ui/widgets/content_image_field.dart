import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../services/profile_photos.dart';
import 'content_picture.dart';
import 'notice.dart';

/// Imagen de apoyo visual de una tarea o de un paso, con su forma de
/// cambiarla: elegir una foto, reemplazarla o quitarla.
///
/// Igual que el pictograma, **el dibujo es el botón**. La diferencia es que
/// esto no se guarda con el formulario: el servidor tiene un endpoint propio
/// para la imagen, así que cada cambio viaja en cuanto se hace. Por eso el
/// control enseña aquí mismo si está subiendo y qué ha fallado, en vez de
/// dejar el aviso para el final.
///
/// El tamaño y el formato se comprueban **antes** de subir ---PNG, JPEG o
/// WebP de hasta 5 MB, lo mismo que acepta el servidor---, para que quien se
/// equivoque de archivo lo sepa al momento y no tras esperar la subida.
class ContentImageField extends StatefulWidget {
  const ContentImageField({
    super.key,
    required this.imageUrl,
    required this.alt,
    required this.icon,
    this.bytes,
    required this.onPick,
    required this.onClear,
    this.pictogramId,
    this.enabled = true,
    this.size = 92,
    this.label = 'foto',
  });

  /// Dirección de la imagen guardada, si ya tiene una.
  final String? imageUrl;

  /// Imagen elegida que todavía no está en el servidor, cuando la guarda
  /// quien usa el control ---una tarea o un paso que aún no existen---.
  final Uint8List? bytes;

  /// Su texto alternativo.
  final String? alt;

  /// Icono de respaldo mientras no hay nada que enseñar.
  final IconData icon;

  /// Pictograma que se ve cuando todavía no hay foto.
  final int? pictogramId;

  /// Sube la imagen elegida. Lo concreta quien use el control.
  final Future<void> Function(Uint8List bytes, String filename) onPick;

  /// Retira la imagen guardada.
  final Future<void> Function() onClear;

  final bool enabled;
  final double size;

  /// Cómo se nombra en los rótulos: «foto» de la tarea o del paso.
  final String label;

  @override
  State<ContentImageField> createState() => _ContentImageFieldState();
}

class _ContentImageFieldState extends State<ContentImageField> {
  bool ocupado = false;
  String? error;

  /// La imagen recién elegida, para verla sin esperar a que el servidor la
  /// devuelva en el siguiente listado.
  Uint8List? reciente;

  /// Lo que se enseña: lo recién elegido aquí, lo que ya traía elegido quien
  /// usa el control, o nada.
  Uint8List? get _bytes => reciente ?? widget.bytes;

  bool get _tiene => _bytes != null || widget.imageUrl != null;

  Future<void> elegir() async {
    try {
      final archivo = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Imágenes PNG, JPEG o WebP',
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
          ),
        ],
      );
      if (archivo == null) return;
      if (!mounted) return;
      setState(() {
        ocupado = true;
        error = null;
      });
      // Comprueba firma y tamaño, y reduce la imagen si la plataforma puede.
      final bytes = await prepareProfilePhoto(await archivo.readAsBytes());
      await widget.onPick(bytes, profilePhotoFilename(bytes));
      if (mounted) setState(() => reciente = bytes);
    } on Object catch (e) {
      if (mounted) setState(() => error = _mensaje(e));
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> quitar() async {
    setState(() {
      ocupado = true;
      error = null;
    });
    try {
      await widget.onClear();
      if (mounted) setState(() => reciente = null);
    } on Object catch (e) {
      if (mounted) setState(() => error = _mensaje(e));
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  /// `FormatException` antepone «FormatException:» al texto; lo que hay que
  /// leer es el consejo, no el nombre del error.
  String _mensaje(Object e) => e is FormatException ? e.message : e.toString();

  @override
  Widget build(BuildContext context) {
    final activo = widget.enabled && !ocupado;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: _tiene
              ? 'Cambiar la ${widget.label}'
              : 'Elegir una ${widget.label}',
          excludeSemantics: true,
          // El ancho lo manda el dibujo, no el rótulo: si mandara el rótulo,
          // el botón crecería y estrujaría al campo que tiene al lado.
          child: SizedBox(
            width: widget.size + 20,
            child: OutlinedButton(
              onPressed: activo ? elegir : null,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(8),
                minimumSize: Size.zero,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ContentPicture(
                    bytes: _bytes,
                    imageUrl: _bytes == null ? widget.imageUrl : null,
                    alt: widget.alt,
                    pictogramId: widget.pictogramId,
                    icon: widget.icon,
                    size: widget.size - 4,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ocupado
                        ? 'Subiendo…'
                        : _tiene
                        ? 'Cambiar'
                        : 'Elegir ${widget.label}',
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
            onPressed: activo ? quitar : null,
            icon: const Icon(Icons.hide_image_outlined, size: 20),
            label: const Text('Quitar', style: TextStyle(fontSize: 14)),
          ),
        if (error != null) Notice(error!, error: true),
      ],
    );
  }
}
