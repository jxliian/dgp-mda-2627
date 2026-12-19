import 'domain.dart';

/// Una tarea con hora fija, pendiente y dentro del intervalo de aviso.
class TaskReminder {
  const TaskReminder({required this.task, required this.startsAt});
  final AgendaTask task;
  final DateTime startsAt;
  String get key => '${task.dateKey}/${task.id}';
  String get message =>
      'Pronto empieza: ${task.title}. '
      'Hora: ${task.startHour!.substring(0, 5)}.';

  static TaskReminder? due(AgendaTask task, DateTime now, int minutes) {
    if (minutes < 1 ||
        minutes > 30 ||
        task.finished ||
        task.status != TaskStatus.pending ||
        task.movedToDate != null) {
      return null;
    }
    final match = RegExp(
      r'^(\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?$',
    ).firstMatch(task.startHour ?? '');
    if (match == null) return null;
    final h = int.parse(match[1]!);
    final m = int.parse(match[2]!);
    final s = int.parse(match[3] ?? '0');
    if (h > 23 || m > 59 || s > 59) return null;
    final start = DateTime(
      task.date.year,
      task.date.month,
      task.date.day,
      h,
      m,
      s,
    );
    if (!now.isBefore(start) ||
        now.isBefore(start.subtract(Duration(minutes: minutes)))) {
      return null;
    }
    return TaskReminder(task: task, startsAt: start);
  }
}
