// Pautas de calidad: prioriza las siguientes pautas: centralizar las reglas compartidas,
// mantener consistencia entre agenda y formularios, reducir hardcodeo y no
// duplicar cálculos de horario.
/// Reglas compartidas para interpretar el recreo en la agenda y en el editor.
abstract final class ClassRecess {
  static const durationMinutes = 30;

  static int? minuteOfDay(String? value) {
    if (value == null) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour < 0 || hour > 23) return null;
    if (minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  static bool overlapsTask({
    required String? taskStart,
    required int taskDuration,
    required String? recessStart,
  }) {
    final taskMinute = minuteOfDay(taskStart);
    final recessMinute = minuteOfDay(recessStart);
    if (taskMinute == null || recessMinute == null || taskDuration <= 0) {
      return false;
    }
    return taskMinute < recessMinute + durationMinutes &&
        recessMinute < taskMinute + taskDuration;
  }
}
