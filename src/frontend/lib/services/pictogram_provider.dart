// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive para
// tablets, evitar scroll y desplazamientos innecesarios, reutilizar recursos
// compartidos y hardcodear lo mínimo posible.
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
    'ndays_visible': 3071, // calendario
    'colores': 5968, // colores
    'pictograms': 11238, // dibujo
    'contrast': 6564, // ver
    'talkback': 6572, // oír
    'timebar': 2549, // reloj
    'prof_mod': 2348, // pintar
    'profile_mod': 2380, // escribir
    'task_mod': 11228, // deberes
    'crear_tarea': 2380, // escribir/crear
    'crear_paso': 2380, // crear un paso
    'banco_tareas': 7054, // banco de tareas
    'banco_pasos': 30207, // banco de pasos
    'predefined_tasks': 7054, // acceso al banco de tareas y pasos
    'img_pwd': 8153, // llave
    'mainpage_tasks': 5898, // agenda
    // Portada: por dónde entra cada cual.
    'alumno': 5900, // alumno
    'personal_familia': 6556, // maestro
    'hoy': 7131, // hoy
    // Botones de la barra.
    'volver': 6630, // volver
    'inicio': 9861, // casa
    'colegio': 3082, // colegio, hito al terminar las clases
    'salir': 2806, // salir
    'elegir_dia': 3071, // calendario de pared, a color
    'recreo': 33065, // patio de recreo escolar
    'inicio_clases': 26063, // aula, inicio de la jornada escolar
    'fin_clases': 26411, // hito de fin de clases antes del cambio de tramo
    'dormir': 2369, // persona durmiendo
    // Días de la semana, por el número que usa `DateTime.weekday`. Son la
    // tira «L M X J V S D» con el día resaltado: a diferencia del calendario
    // de cuadrícula, se distinguen entre sí de un vistazo, porque cambia la
    // letra y cambia el recuadro de color.
    'dia_1': 6554, // lunes
    'dia_2': 6557, // martes
    'dia_3': 6563, // miércoles
    'dia_4': 6536, // jueves
    'dia_5': 6629, // viernes
    'dia_6': 6605, // sábado
    'dia_7': 6478, // domingo
  };

  /// Pictograma del día de la semana que indica `DateTime.weekday`.
  static int? delDia(int weekday) => _delInterfaz['dia_$weekday'];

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
