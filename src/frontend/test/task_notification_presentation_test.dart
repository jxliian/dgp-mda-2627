import 'dart:async';
import 'package:autovida/models/domain.dart';
import 'package:autovida/models/task_reminder.dart';
import 'package:autovida/services/task_notifications.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/widgets/task_reminder_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'student_notices_test.dart' as fixtures;

class FakeNotifications implements TaskNotificationService {
  FakeNotifications({this.permission = TaskNotificationPermission.unsupported});
  @override
  TaskNotificationPermission permission;
  final shown = <TaskReminder>[];
  final cleared = <String>[];
  int requests = 0;
  bool failShow = false;
  bool failPermission = false;
  Completer<bool>? delivery;
  @override
  Future<TaskNotificationPermission> requestPermission() async {
    requests++;
    if (failPermission) throw StateError('Permiso no disponible');
    return permission = TaskNotificationPermission.granted;
  }

  @override
  Future<bool> show(TaskReminder reminder, {required String owner}) async {
    shown.add(reminder);
    if (failShow) throw StateError('Sistema no disponible');
    if (delivery != null) return delivery!.future;
    return permission == TaskNotificationPermission.granted;
  }

  @override
  Future<void> clear(String owner) async => cleared.add(owner);
}

class FixtureState extends AppState {
  FixtureState({required super.repository, required this.clock});
  final DateTime Function() clock;
  @override
  Future<void> checkTaskReminders({DateTime? now}) =>
      super.checkTaskReminders(now: now ?? clock());
}

Future<(fixtures.ReminderRepository, AppState)> session({
  UserRole role = UserRole.student,
  DateTime Function()? clock,
}) async {
  final repo = fixtures.ReminderRepository();
  await repo.login(role == UserRole.student ? 'pablo' : 'admin', '1234', role);
  return (
    repo,
    FixtureState(
      repository: repo,
      clock: clock ?? () => DateTime(2026, 12, 19, 9, 55),
    ),
  );
}

Future<void> open(
  WidgetTester tester,
  AppState state,
  FakeNotifications notifications,
) async {
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: AnimatedBuilder(
        animation: state,
        builder: (_, _) => MaterialApp(
          home: TaskReminderHost(
            state: state,
            notifications: notifications,
            child: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const Scaffold(body: Text('Otra pantalla')),
                        ),
                      ),
                      child: const Text('Abrir pasos'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> close(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  state.dispose();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('popup con tarea, hora y antelación una sola vez', (
    tester,
  ) async {
    final (_, state) = await session();
    final service = FakeNotifications();
    await open(tester, state, service);
    expect(find.byType(AlertDialog), findsOneWidget);
    for (final text in ['Preparar la mochila', 'A las 10:00']) {
      expect(find.text(text), findsOneWidget);
    }
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    await state.checkTaskReminders();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.shown, hasLength(1));
    await close(tester, state);
  });
  testWidgets('permiso concedido: sistema sin duplicar popup', (tester) async {
    final (_, state) = await session();
    final service = FakeNotifications(
      permission: TaskNotificationPermission.granted,
    );
    await open(tester, state, service);
    expect(service.shown, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    await state.checkTaskReminders();
    await tester.pumpAndSettle();
    expect(service.shown, hasLength(1));
    await close(tester, state);
  });
  for (final permission in [
    TaskNotificationPermission.denied,
    TaskNotificationPermission.prompt,
  ]) {
    testWidgets('$permission: popup sin pedir permiso automáticamente', (
      tester,
    ) async {
      final (_, state) = await session();
      final service = FakeNotifications(permission: permission);
      await open(tester, state, service);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(service.requests, 0);
      await close(tester, state);
    });
  }
  testWidgets('fallo del sistema mantiene el aviso en popup', (tester) async {
    final (_, state) = await session();
    final service = FakeNotifications()..failShow = true;
    await open(tester, state, service);
    expect(find.byType(AlertDialog), findsOneWidget);
    await close(tester, state);
  });
  testWidgets('el popup solo ofrece Entendido y no solicita permisos', (
    tester,
  ) async {
    final (_, state) = await session();
    final original = {...state.access.values};
    final service = FakeNotifications(
      permission: TaskNotificationPermission.prompt,
    );
    await open(tester, state, service);
    expect(service.requests, 0);
    expect(find.text('Usar avisos del dispositivo'), findsNothing);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(service.requests, 0);
    expect(state.access.values, original);
    expect(find.byIcon(Icons.notifications_active_outlined), findsNothing);
    await close(tester, state);
  });
  testWidgets('no se ofrece permiso ni avisos a adultos', (tester) async {
    final (_, state) = await session(role: UserRole.admin);
    final service = FakeNotifications(
      permission: TaskNotificationPermission.prompt,
    );
    await open(tester, state, service);
    expect(find.byIcon(Icons.notifications_active_outlined), findsNothing);
    expect(service.shown, isEmpty);
    await close(tester, state);
  });
  testWidgets('popup encima de otra ruta de pasos', (tester) async {
    final (repo, state) = await session();
    final tasks = [...repo.tasks];
    repo.tasks = [];
    await open(tester, state, FakeNotifications());
    await tester.tap(find.text('Abrir pasos'));
    await tester.pumpAndSettle();
    repo.tasks = tasks;
    await state.checkTaskReminders();
    await tester.pumpAndSettle();
    expect(find.text('Otra pantalla'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    await close(tester, state);
  });
  testWidgets('desactivar aviso retira popup y notificaciones del sistema', (
    tester,
  ) async {
    final (repo, state) = await session();
    final service = FakeNotifications();
    await open(tester, state, service);
    repo.currentUser!.access.values['stud_access_notifications'] = false;
    await state.checkTaskReminders();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.cleared, isNotEmpty);
    await close(tester, state);
  });
  testWidgets('varias tareas se presentan de una en una', (tester) async {
    final (repo, state) = await session();
    repo.tasks = [fixtures.task(), fixtures.task(id: 2, hour: '09:59:00')];
    final service = FakeNotifications();
    await open(tester, state, service);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('A las 09:59'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('A las 10:00'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.shown, hasLength(2));
    await close(tester, state);
  });
  testWidgets('salir durante la entrega no expone el aviso anterior', (
    tester,
  ) async {
    final (_, state) = await session();
    final service = FakeNotifications()..delivery = Completer<bool>();
    await open(tester, state, service);
    await state.logout();
    await tester.pumpAndSettle();
    service.delivery!.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.cleared, isNotEmpty);
    await close(tester, state);
  });
  testWidgets('al empezar la tarea se retira el popup', (tester) async {
    var now = DateTime(2026, 12, 19, 9, 55);
    final (_, state) = await session(clock: () => now);
    await open(tester, state, FakeNotifications());
    expect(find.byType(AlertDialog), findsOneWidget);
    now = DateTime(2026, 12, 19, 10);
    await state.checkTaskReminders();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await close(tester, state);
  });
}
