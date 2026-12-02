import 'package:flutter/widgets.dart';

import 'arasaac.dart';

/// Proveedor compartido de pictogramas de ARASAAC.
///
/// Las pantallas no hablan con ARASAAC: piden aquí. Para un mismo número se
/// devuelve **siempre el mismo `ImageProvider`**, de modo que la caché de
/// imágenes de Flutter reconoce la imagen y no vuelve a pedirla, ni cuando la
/// misma tarea aparece en la agenda y en su detalle, ni cuando una lista pinta
/// veinte fichas con el mismo dibujo.
///
/// Aquí viven también los pictogramas de la propia interfaz ---el aula, cada
/// ajuste de accesibilidad---, que no los elige nadie: son fijos y se nombran
/// por concepto, no por número suelto repartido por el código.
class Pictograms {
  Pictograms._();

  /// Instancia única de la aplicación.
  static final Pictograms compartido = Pictograms._();

  final _proveedores = <int, ImageProvider>{};

  /// Pictogramas fijos de la interfaz, por concepto.
  ///
  /// Se eligieron buscándolos en ARASAAC por su palabra; el número es estable
  /// y no cambia, así que no hace falta consultar nada para pintarlos.
  static const _delInterfaz = <String, int>{
    'aula': 9815, // aula
    'personalizacion': 5968, // colores
    'apoyos': 3329, // gafas
    'acciones': 7190, // ordenador
    'fontsize': 39235, // letra
    'ntasks_visible': 7144, // lista
    'ndays_visible': 32488, // calendario
    'colores': 5968, // colores
    'pictograms': 11238, // dibujo
    'contrast': 6564, // ver
    'talkback': 6572, // oír
    'timebar': 2549, // reloj
    'prof_mod': 2348, // pintar
    'profile_mod': 2380, // escribir
    'task_mod': 11228, // deberes
    'img_pwd': 8153, // llave
  };

  /// Número del pictograma de un elemento fijo de la interfaz, si lo tiene.
  static int? delInterfaz(String concepto) => _delInterfaz[concepto];

  /// La imagen de un pictograma. Siempre el mismo objeto para el mismo
  /// número: es lo que evita que cada tarjeta pida lo suyo por su cuenta.
  ImageProvider imagen(int id) =>
      _proveedores.putIfAbsent(id, () => NetworkImage(Pictogram.urlDe(id)));

  /// Pide por adelantado los pictogramas que una pantalla va a necesitar, para
  /// que estén listos antes de pintarse. Si alguno falla no pasa nada: cada
  /// sitio tiene su icono de respaldo.
  Future<void> adelantar(BuildContext context, Iterable<int> ids) async {
    for (final id in ids) {
      try {
        if (!context.mounted) return;
        await precacheImage(imagen(id), context);
      } on Object {
        // Un pictograma que no llega no detiene a los demás.
      }
    }
  }

  /// Olvida lo guardado. Solo lo usan las pruebas.
  @visibleForTesting
  void olvidar() => _proveedores.clear();
}
