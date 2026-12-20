// Pautas de calidad: prioriza accesibilidad, diseño responsive, coherencia, reutilización,
// mínimo hardcodeo y el proveedor compartido de imágenes ARASAAC/contenido.
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'repository.dart';

/// Proveedor compartido de las imágenes de apoyo visual de tareas y pasos.
///
/// El servidor no manda los bytes en el listado de la agenda: manda una
/// dirección por imagen y las sirve en un endpoint aparte, que además pide la
/// sesión. Las pantallas no las piden por su cuenta: piden aquí, y para una
/// misma dirección se devuelve **siempre el mismo `ImageProvider`**, de modo
/// que la caché de Flutter la reconoce y no se baja una vez por ficha cuando
/// la misma tarea sale en la agenda y en su detalle.
///
/// Una imagen que no llega no rompe nada: quien la pinta enseña su respaldo
/// ---el pictograma o el icono del título--- y el texto sigue estando.
class ContentImages {
  ContentImages._();

  /// Instancia única de la aplicación.
  static final ContentImages compartido = ContentImages._();

  final _imagenes = <String, MemoryImage>{};
  final _enCamino = <String, Future<MemoryImage?>>{};

  /// Detecta el formato servido para que al copiar una imagen a otra tarea se
  /// conserve el tipo aceptado por el endpoint de subida.
  static String nombreDeArchivo(Uint8List bytes, {String base = 'imagen'}) {
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return '$base.webp';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return '$base.jpg';
    }
    return '$base.png';
  }

  /// La imagen de esa dirección, si ya se ha traído. Sirve para pintarla sin
  /// esperar cuando otra pantalla la pidió antes.
  MemoryImage? enCache(String url) => _imagenes[url];

  /// Trae la imagen, o la devuelve de la caché. Dos peticiones a la vez de la
  /// misma dirección comparten la misma bajada.
  Future<MemoryImage?> imagen(AutovidaRepository repository, String url) {
    final guardada = _imagenes[url];
    if (guardada != null) return Future.value(guardada);
    return _enCamino.putIfAbsent(url, () async {
      try {
        final bytes = await repository.contentImage(url);
        if (bytes == null || bytes.isEmpty) return null;
        final imagen = MemoryImage(Uint8List.fromList(bytes));
        _imagenes[url] = imagen;
        return imagen;
      } on Object {
        // Ni se guarda ni se propaga: quien la pinta tiene su respaldo, y el
        // siguiente intento volverá a pedirla.
        return null;
      } finally {
        _enCamino.remove(url);
      }
    });
  }

  /// Olvida una dirección concreta, para que la próxima vez se vuelva a
  /// pedir. Se usa al reemplazar o retirar una imagen: la dirección no
  /// cambia, pero su contenido sí.
  void olvidarUna(String url) {
    final imagen = _imagenes.remove(url);
    if (imagen != null) imagen.evict().ignore();
  }

  /// Vacía la caché entera. Al cerrar sesión, para no enseñarle a la
  /// siguiente persona las imágenes de la anterior.
  void olvidar() {
    for (final imagen in _imagenes.values) {
      imagen.evict().ignore();
    }
    _imagenes.clear();
  }
}
