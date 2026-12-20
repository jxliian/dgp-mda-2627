import '../models/task_reminder.dart';
import 'task_notifications_contract.dart';

TaskNotificationService createTaskNotificationService() =>
    _PopupNotifications();

/// En plataformas sin integración de sistema se conserva el aviso en diálogo.
class _PopupNotifications implements TaskNotificationService {
  @override
  TaskNotificationPermission get permission =>
      TaskNotificationPermission.unsupported;

  @override
  Future<TaskNotificationPermission> requestPermission() async => permission;

  @override
  Future<bool> show(TaskReminder reminder, {required String owner}) async =>
      false;

  @override
  Future<void> clear(String owner) async {}
}
