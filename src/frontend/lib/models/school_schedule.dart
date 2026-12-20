// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive para
// tablets, evitar scroll y desplazamientos innecesarios, reutilizar recursos
// compartidos y centralizar las reglas para reducir hardcodeo.

/// Horario escolar general aplicado actualmente por el backend.
///
/// No es un horario configurable por aula; si el backend lo hace configurable,
/// estas constantes deben sustituirse por los datos recibidos del servidor.
/// La hora de dormir (23:00) es provisional y solo se valida en el frontend.
abstract final class SchoolSchedule {
  static const startHour = 9;
  static const endHour = 15;
  static const bedtimeHour = 23;
  static const startMinute = startHour * 60;
  static const endMinute = endHour * 60;
  static const bedtimeMinute = bedtimeHour * 60;
}
