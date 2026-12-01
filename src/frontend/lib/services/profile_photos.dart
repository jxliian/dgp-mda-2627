import 'dart:typed_data';
import 'dart:ui' as ui;

/// Comprueba tamaño y firma y, si la plataforma puede, reduce la imagen a PNG.
/// Si el decodificador falla, conserva el original para que pueda subirse.
Future<Uint8List> prepareProfilePhoto(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
    throw const FormatException('Elige una imagen de hasta 5 MB.');
  }
  final png =
      bytes.length >= 8 &&
      const [
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
      ].asMap().entries.every((entry) => bytes[entry.key] == entry.value);
  final jpeg =
      bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;
  final webp =
      bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP';
  if (!png && !jpeg && !webp) {
    throw const FormatException('Elige una imagen PNG, JPEG o WebP.');
  }
  // La reducción mejora el tiempo de carga y el uso de memoria. Si el
  // decodificador disponible en la plataforma no puede convertir un archivo
  // válido, conservamos el original: el backend acepta estos tres formatos.
  try {
    return await _reducirFoto(bytes);
  } on Object {
    return bytes;
  }
}

Future<Uint8List> _reducirFoto(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final mayor = descriptor.width > descriptor.height
          ? descriptor.width
          : descriptor.height;
      final escala = mayor > 512 ? 512 / mayor : 1.0;
      final codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * escala).round().clamp(1, 512).toInt(),
        targetHeight: (descriptor.height * escala)
            .round()
            .clamp(1, 512)
            .toInt(),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null) {
            throw const FormatException('No se puede leer la imagen.');
          }
          return data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

/// Mantiene la extensión coherente con los bytes enviados en multipart.
String profilePhotoFilename(Uint8List bytes) {
  if (bytes.length >= 8 &&
      const [137, 80, 78, 71, 13, 10, 26, 10].asMap().entries.every(
        (entry) => bytes[entry.key] == entry.value,
      )) {
    return 'perfil.png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'perfil.jpg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
    return 'perfil.webp';
  }
  throw const FormatException('Elige una imagen PNG, JPEG o WebP.');
}
