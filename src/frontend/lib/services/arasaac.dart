import 'dart:convert';

import 'package:http/http.dart' as http;

/// Un pictograma de ARASAAC: su número y las palabras con las que se encuentra.
class Pictogram {
  const Pictogram({required this.id, this.keywords = const []});

  final int id;
  final List<String> keywords;

  /// Primera palabra clave, que es la que mejor describe el dibujo.
  String get label => keywords.isEmpty ? 'Pictograma $id' : keywords.first;

  /// Dirección de la imagen. ARASAAC la sirve en varios tamaños; 300 px basta
  /// para una tarjeta de tablet y pesa poco.
  String get imageUrl => urlDe(id);

  static String urlDe(int id, {int tamano = 300}) =>
      'https://static.arasaac.org/pictograms/$id/${id}_$tamano.png';
}

/// Catálogo de pictogramas de ARASAAC.
///
/// El servidor de AUTOVIDA no consulta ARASAAC ni guarda imágenes: solo
/// almacena el número del pictograma elegido. Es el cliente quien busca y
/// quien reconstruye la dirección de la imagen a partir de ese número.
class ArasaacCatalog {
  ArasaacCatalog({http.Client? client, this.language = 'es'})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String language;

  static const _base = 'https://api.arasaac.org/v1/pictograms';
  static const _espera = Duration(seconds: 8);

  /// Busca pictogramas por palabras clave. Una búsqueda sin resultados
  /// devuelve la lista vacía, no un error: ARASAAC contesta 404 cuando no
  /// encuentra nada y para quien busca eso es «no hay», no un fallo.
  Future<List<Pictogram>> search(String text) async {
    final termino = text.trim();
    if (termino.isEmpty) return const [];
    final url = Uri.parse(
      '$_base/$language/search/${Uri.encodeComponent(termino)}',
    );
    final http.Response respuesta;
    try {
      respuesta = await _client.get(url).timeout(_espera);
    } on Object {
      throw const ArasaacUnavailable();
    }
    if (respuesta.statusCode == 404) return const [];
    if (respuesta.statusCode >= 400) throw const ArasaacUnavailable();
    final List<dynamic> filas;
    try {
      filas = jsonDecode(utf8.decode(respuesta.bodyBytes)) as List<dynamic>;
    } on Object {
      throw const ArasaacUnavailable();
    }
    return [
      for (final fila in filas)
        if (fila is Map && fila['_id'] is int)
          Pictogram(
            id: fila['_id'] as int,
            keywords: _palabras(fila['keywords']),
          ),
    ];
  }

  /// Las palabras clave llegan como objetos con el término dentro.
  static List<String> _palabras(Object? valor) => [
    if (valor is List)
      for (final entrada in valor)
        if (entrada is Map && entrada['keyword'] is String)
          (entrada['keyword'] as String).trim(),
  ]..removeWhere((palabra) => palabra.isEmpty);

  void close() => _client.close();
}

/// ARASAAC no contesta. No bloquea nada: quien busca puede guardar la tarea
/// sin pictograma y quien la consulta sigue viendo el texto.
class ArasaacUnavailable implements Exception {
  const ArasaacUnavailable();

  @override
  String toString() =>
      'No se ha podido consultar el catálogo de pictogramas de ARASAAC. '
      'Puedes guardar sin pictograma e intentarlo más tarde.';
}
