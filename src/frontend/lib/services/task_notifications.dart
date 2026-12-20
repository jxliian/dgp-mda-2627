import 'task_notifications_contract.dart';
import 'task_notifications_stub.dart'
    if (dart.library.js_interop) 'task_notifications_web.dart'
    as platform;

export 'task_notifications_contract.dart';

TaskNotificationService createTaskNotificationService() =>
    platform.createTaskNotificationService();
