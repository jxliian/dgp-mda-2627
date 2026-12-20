import 'dart:js_interop';
import '../models/task_reminder.dart';
import 'task_notifications_contract.dart';

@JS('autovidaTaskNotifications.permission')
external JSString _permission();
@JS('autovidaTaskNotifications.requestPermission')
external JSPromise<JSString> _requestPermission();
@JS('autovidaTaskNotifications.show')
external JSPromise<JSBoolean> _show(
  JSString owner,
  JSString key,
  JSString title,
  JSString body,
);
@JS('autovidaTaskNotifications.clear')
external JSPromise<JSAny?> _clear(JSString owner);

TaskNotificationService createTaskNotificationService() => _WebNotifications();

class _WebNotifications implements TaskNotificationService {
  TaskNotificationPermission _decode(String value) => switch (value) {
    'granted' => TaskNotificationPermission.granted,
    'denied' => TaskNotificationPermission.denied,
    'default' => TaskNotificationPermission.prompt,
    _ => TaskNotificationPermission.unsupported,
  };

  @override
  TaskNotificationPermission get permission {
    try {
      return _decode(_permission().toDart);
    } on Object {
      return TaskNotificationPermission.unsupported;
    }
  }

  @override
  Future<TaskNotificationPermission> requestPermission() async {
    try {
      // Se invoca antes del primer await para conservar el gesto del usuario.
      return _decode((await _requestPermission().toDart).toDart);
    } on Object {
      return TaskNotificationPermission.unsupported;
    }
  }

  @override
  Future<bool> show(TaskReminder reminder, {required String owner}) async {
    try {
      return (await _show(
        owner.toJS,
        reminder.key.toJS,
        'AUTOVIDA · Tu tarea empieza pronto'.toJS,
        reminder.message.toJS,
      ).toDart).toDart;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> clear(String owner) async {
    try {
      await _clear(owner.toJS).toDart;
    } on Object {
      // Un fallo del navegador no debe bloquear el cierre de sesión.
    }
  }
}
