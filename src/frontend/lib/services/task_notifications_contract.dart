import '../models/task_reminder.dart';

/// El permiso pertenece a este dispositivo, no a la ficha del alumno.
enum TaskNotificationPermission { unsupported, prompt, granted, denied }

abstract interface class TaskNotificationService {
  TaskNotificationPermission get permission;
  Future<TaskNotificationPermission> requestPermission();
  Future<bool> show(TaskReminder reminder, {required String owner});
  Future<void> clear(String owner);
}
