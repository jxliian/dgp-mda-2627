import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/models/task_reminder.dart';
import 'package:autovida/screens/access_editor.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final day = DateTime(2026, 12, 19);
AgendaTask task({
  int id = 1,
  String? hour = '10:00:00',
  DateTime? date,
  bool finished = false,
  TaskStatus status = TaskStatus.pending,
}) => AgendaTask(
  id: id,
  title: 'Preparar la mochila',
  date: date ?? day,
  duration: 10,
  creator: 'lucia',
  startHour: hour,
  finished: finished,
  status: status,
);

class ReminderRepository extends DemoRepository {
  List<AgendaTask> tasks = [task()];
  final requestedDays = <String>[];
  bool persistent = false;
  bool disconnected = false;
  bool failRead = false;
  @override
  bool get isDemo => !persistent;
  @override
  bool get offline => disconnected;
  @override
  Future<List<AgendaTask>> agenda(
    String student,
    DateTime date, {
    AgendaFilters filters = const AgendaFilters(),
  }) async {
    requestedDays.add(isoDate(date));
    if (failRead) throw const ApiException('Sin conexión');
    return List.unmodifiable(tasks.where((t) => sameDay(t.date, date)));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'el alumno nuevo conserva aviso activado y cinco minutos en JSON y copias',
    () {
      final settings = AccessSettings();
      expect(settings.flag('notifications'), true);
      expect(settings.number('notice_minutes'), 5);
      final user = AppUser.fromJson({
        'username': 'pablo',
        'role': 'student',
        'stud_access_notifications': false,
        'stud_access_notice_minutes': 30,
      });
      expect(
        AppUser.fromJson(user.toJson()).access.copy().number('notice_minutes'),
        30,
      );
      expect(user.access.copy().flag('notifications'), false);
      expect(user.access.copy().knownKeys, user.access.knownKeys);
    },
  );

  test(
    'el aviso se activa en el límite y nunca al empezar ni antes de tiempo',
    () {
      expect(
        TaskReminder.due(task(), DateTime(2026, 12, 19, 9, 54, 59), 5),
        isNull,
      );
      final reminder = TaskReminder.due(
        task(),
        DateTime(2026, 12, 19, 9, 55),
        5,
      )!;
      expect(reminder.message, contains('Preparar la mochila'));
      expect(reminder.message, contains('10:00'));
      expect(TaskReminder.due(task(), DateTime(2026, 12, 19, 10), 5), isNull);
      expect(
        TaskReminder.due(task(), DateTime(2026, 12, 20, 9, 55), 5),
        isNull,
      );
    },
  );

  test(
    'no avisa tareas sin hora, con hora inválida, empezadas o terminadas',
    () {
      for (final item in [
        task(hour: null),
        task(hour: '25:01'),
        task(hour: '09:70'),
        task(finished: true),
        for (final status in TaskStatus.values.where(
          (s) => s != TaskStatus.pending,
        ))
          task(status: status),
      ]) {
        expect(
          TaskReminder.due(item, DateTime(2026, 12, 19, 9, 55), 5),
          isNull,
        );
      }
    },
  );

  for (final minutes in [1, 30]) {
    test('respeta $minutes minutos configurados', () {
      final now = DateTime(
        2026,
        12,
        19,
        10,
      ).subtract(Duration(minutes: minutes));
      expect(TaskReminder.due(task(), now, minutes), isNotNull);
      expect(
        TaskReminder.due(
          task(),
          now.subtract(const Duration(seconds: 1)),
          minutes,
        ),
        isNull,
      );
    });
  }

  Future<(ReminderRepository, AppState)> session({
    bool persistent = false,
  }) async {
    final repo = ReminderRepository()..persistent = persistent;
    await repo.login('pablo', '1234', UserRole.student);
    final state = AppState(repository: repo);
    addTearDown(state.dispose);
    return (repo, state);
  }

  test(
    'cada tarea avisa una sola vez, incluso al cerrar el aviso y recargar la app',
    () async {
      final (repo, state) = await session(persistent: true);
      final now = DateTime(2026, 12, 19, 9, 55);
      await state.checkTaskReminders(now: now);
      expect(state.taskReminders, hasLength(1));
      state.dismissTaskReminder(state.taskReminders.single);
      await state.checkTaskReminders(now: now);
      expect(state.taskReminders, isEmpty);
      final again = AppState(repository: repo);
      addTearDown(again.dispose);
      await again.checkTaskReminders(now: now);
      expect(again.taskReminders, isEmpty);
    },
  );

  test(
    'sin avisos no consulta la agenda y aplica la desactivación remota',
    () async {
      final (repo, state) = await session();
      final now = DateTime(2026, 12, 19, 9, 55);
      await state.checkTaskReminders(now: now);
      repo.currentUser!.access.values['stud_access_notifications'] = false;
      repo.requestedDays.clear();
      await state.checkTaskReminders(now: now);
      expect(state.taskReminders, isEmpty);
      expect(repo.requestedDays, isEmpty);
    },
  );

  test(
    'consulta mañana al cruzar medianoche y no depende del día abierto',
    () async {
      final (repo, state) = await session();
      repo.tasks = [task(hour: '00:02', date: DateTime(2026, 12, 20))];
      await state.checkTaskReminders(now: DateTime(2026, 12, 19, 23, 58));
      expect(repo.requestedDays, ['2026-12-19', '2026-12-20']);
      expect(state.taskReminders, hasLength(1));
    },
  );

  test('sin conexión no inventa avisos y puede recuperarse', () async {
    final (repo, state) = await session();
    final now = DateTime(2026, 12, 19, 9, 55);
    repo.failRead = true;
    await state.checkTaskReminders(now: now);
    expect(state.taskReminders, isEmpty);
    repo.failRead = false;
    repo.disconnected = true;
    await state.checkTaskReminders(now: now);
    expect(state.taskReminders, isEmpty);
    repo.disconnected = false;
    await state.checkTaskReminders(now: now);
    expect(state.taskReminders, hasLength(1));
    await state.checkTaskReminders(now: DateTime(2026, 12, 19, 10));
    expect(state.taskReminders, isEmpty);
  });

  test('el aviso de un alumno no aparece al cambiar de cuenta', () async {
    final (_, state) = await session();
    await state.checkTaskReminders(now: DateTime(2026, 12, 19, 9, 55));
    await state.logout();
    expect(state.taskReminders, isEmpty);
    await state.login('ana', '1234', UserRole.student);
    expect(state.taskReminders, isEmpty);
  });

  for (final invalid in [0, 31, -1, 2.5, '5', true, null]) {
    test('rechaza $invalid sin guardar ningún otro campo', () async {
      final repo = DemoRepository();
      await repo.login('admin', '1234', UserRole.admin);
      final pupil = (await repo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      await expectLater(
        repo.saveUser({
          'stud_access_notifications': false,
          'stud_access_notice_minutes': invalid,
          'full_name': 'Nombre cambiado',
        }, previous: pupil),
        throwsA(isA<ApiException>()),
      );
      final actual = (await repo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      expect(actual.fullName, pupil.fullName);
      expect(actual.access.flag('notifications'), true);
      expect(actual.access.number('notice_minutes'), 5);
    });
  }

  for (final role in [UserRole.parent, UserRole.staff, UserRole.student]) {
    test('${role.name} no puede cambiar avisos ni minutos', () async {
      final repo = DemoRepository();
      await repo.login('admin', '1234', UserRole.admin);
      final pupil = (await repo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      await repo.login(
        switch (role) {
          UserRole.parent => 'familia',
          UserRole.staff => 'lucia',
          _ => 'pablo',
        },
        '1234',
        role,
      );
      for (final payload in [
        {'stud_access_notifications': false},
        {'stud_access_notice_minutes': 10},
      ]) {
        await expectLater(
          repo.saveUser(payload, previous: pupil),
          throwsA(isA<ApiException>()),
        );
      }
    });
  }

  test(
    'cambiar otros datos y accesibilidad conserva el aviso guardado',
    () async {
      final repo = DemoRepository();
      await repo.login('admin', '1234', UserRole.admin);
      final old = (await repo.users()).firstWhere((u) => u.username == 'pablo');
      await repo.saveUser({
        'stud_access_notifications': false,
        'stud_access_notice_minutes': 17,
      }, previous: old);
      await repo.saveUser({'full_name': 'Pablo Actualizado'}, previous: old);
      await repo.saveUser({'stud_access_contrast': true}, previous: old);
      final current = (await repo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      expect(current.access.flag('notifications'), false);
      expect(current.access.number('notice_minutes'), 17);
      expect(current.fullName, 'Pablo Actualizado');
    },
  );

  for (final role in [UserRole.staff, UserRole.parent]) {
    for (final linked in [true, false]) {
      test(
        'HTTP ${role.name}: ${linked ? 'guarda solo el ajuste elegido' : 'rechaza alumno no asociado sin PUT'}',
        () async {
          final writes = <Json>[];
          final username = role == UserRole.staff ? 'lucia' : 'familia';
          final repo = LiveRepository(
            ApiClient(
              'http://test.local',
              client: MockClient((request) async {
                Json data = {};
                if (request.url.path == '/auth/login') {
                  data = {
                    'access_token': 'test',
                    'user': {'username': username, 'role': role.name},
                  };
                } else if (request.url.path == '/openapi.json') {
                  data = {'paths': {}};
                } else if (request.method == 'GET' &&
                    request.url.path.endsWith('/students')) {
                  data = {
                    'students': [
                      if (linked) {'username': 'pablo', 'full_name': 'Pablo'},
                    ],
                  };
                } else if (request.method == 'PUT') {
                  expect(request.url.path, '/users/student/pablo');
                  writes.add(
                    Map<String, dynamic>.from(jsonDecode(request.body) as Map),
                  );
                } else {
                  fail('Petición inesperada: ${request.method} ${request.url}');
                }
                return http.Response(
                  jsonEncode({'errorCode': 0, ...data}),
                  200,
                );
              }),
            ),
          );
          addTearDown(repo.close);
          await repo.login(username, '1234', role);
          final pupil = AppUser(
            username: 'pablo',
            fullName: 'Pablo',
            role: UserRole.student,
          );
          final request = repo.saveUser({
            'stud_access_contrast': true,
          }, previous: pupil);
          if (linked) {
            await request;
            expect(writes, [
              {'stud_access_contrast': true},
            ]);
          } else {
            await expectLater(request, throwsA(isA<ApiException>()));
            expect(writes, isEmpty);
          }
          for (final payload in [
            {'stud_access_notifications': false},
            {'stud_access_notice_minutes': 10},
            {'full_name': 'Otro'},
          ]) {
            await expectLater(
              repo.saveUser(payload, previous: pupil),
              throwsA(isA<ApiException>()),
            );
          }
          expect(writes.length, linked ? 1 : 0);
        },
      );
    }
  }

  test(
    'HTTP: una asociación revocada en el servidor muestra el rechazo y no reintenta',
    () async {
      var writes = 0;
      final repo = LiveRepository(
        ApiClient(
          'http://test.local',
          client: MockClient((request) async {
            Json data = {};
            if (request.url.path == '/auth/login') {
              data = {
                'access_token': 'test',
                'user': {'username': 'lucia', 'role': 'staff'},
              };
            } else if (request.url.path == '/openapi.json') {
              data = {'paths': {}};
            } else if (request.method == 'GET') {
              data = {
                'students': [
                  {'username': 'pablo'},
                ],
              };
            } else {
              writes++;
              return http.Response(
                '{"errorCode":1012,"details":"No autorizado"}',
                403,
              );
            }
            return http.Response(jsonEncode({'errorCode': 0, ...data}), 200);
          }),
        ),
      );
      addTearDown(repo.close);
      await repo.login('lucia', '1234', UserRole.staff);
      await expectLater(
        repo.saveUser(
          {'stud_access_fontsize': 26},
          previous: AppUser(
            username: 'pablo',
            fullName: 'Pablo',
            role: UserRole.student,
          ),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(writes, 1);
    },
  );

  Future<AppState> mount(
    WidgetTester tester,
    UserRole role, {
    bool unknown = false,
    double scale = 1,
    AccessSettingsSection section = AccessSettingsSection.supports,
    Json initialValues = const {},
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    await repo.login('admin', '1234', UserRole.admin);
    var pupil = (await repo.users()).firstWhere((u) => u.username == 'pablo');
    if (initialValues.isNotEmpty) {
      await repo.saveUser(initialValues, previous: pupil);
      pupil = (await repo.users()).firstWhere((u) => u.username == 'pablo');
    }
    if (unknown) {
      pupil = AppUser.fromJson({
        'username': pupil.username,
        'full_name': pupil.fullName,
        'role': 'student',
      });
    }
    final actor = switch (role) {
      UserRole.admin => 'admin',
      UserRole.staff => 'lucia',
      UserRole.parent => 'familia',
      _ => 'pablo',
    };
    await repo.login(actor, '1234', role);
    repo.currentUser!.access.values['stud_access_profile_mod'] = true;
    final state = AppState(repository: repo);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AccessSettingsScreen(user: pupil, section: section),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets(
    'administración ve ambos controles en móvil y rechaza el rango sin escribir',
    (tester) async {
      final state = await mount(tester, UserRole.admin);
      expect(find.text('Avisar antes de empezar una tarea'), findsOneWidget);
      final field = find.widgetWithText(TextFormField, 'Minutos de antelación');
      expect(tester.widget<TextFormField>(field).controller!.text, '5');
      for (final value in ['0', '31', '-2', '2.5', '']) {
        await tester.enterText(field, value);
        await tester.ensureVisible(find.text('Guardar'));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(
          find.text('Escribe un número entero entre 1 y 30 minutos.'),
          findsOneWidget,
        );
        final actual = (await state.repository.users()).firstWhere(
          (u) => u.username == 'pablo',
        );
        expect(actual.access.number('notice_minutes'), 5);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  for (final minutes in [1, 30]) {
    testWidgets('administración guarda aviso y $minutes minutos juntos', (
      tester,
    ) async {
      final state = await mount(tester, UserRole.admin);
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Avisar antes de empezar una tarea',
      );
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      final field = find.widgetWithText(TextFormField, 'Minutos de antelación');
      await tester.enterText(field, '$minutes');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final pupil = (await state.repository.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      expect(pupil.access.flag('notifications'), false);
      expect(pupil.access.number('notice_minutes'), minutes);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }

  for (final role in [UserRole.parent, UserRole.staff, UserRole.student]) {
    testWidgets('${role.name} no ve controles del aviso con texto ampliado', (
      tester,
    ) async {
      final state = await mount(tester, role, scale: 2);
      expect(find.text('Minutos de antelación'), findsNothing);
      expect(find.text('Avisar antes de empezar una tarea'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }

  testWidgets(
    'personal reutiliza los interruptores existentes y solo aplica lo elegido',
    (tester) async {
      final state = await mount(tester, UserRole.staff, unknown: true);
      expect(find.textContaining('Configuración propuesta:'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<bool>), findsNothing);
      expect(find.byType(SwitchListTile), findsNWidgets(4));
      final field = find.widgetWithText(SwitchListTile, 'Alto contraste');
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await state.repository.login('pablo', '1234', UserRole.student);
      expect(state.repository.currentUser!.access.flag('contrast'), true);
      expect(state.repository.currentUser!.access.flag('notifications'), true);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets(
    'el personal puede elegir una propuesta igual al valor inicial sin cambiar otros ajustes',
    (tester) async {
      final state = await mount(
        tester,
        UserRole.staff,
        unknown: true,
        initialValues: {
          'stud_access_contrast': true,
          'stud_access_timebar': false,
        },
      );
      final toggle = find.widgetWithText(SwitchListTile, 'Alto contraste');
      await tester.ensureVisible(toggle);
      // La propuesta empieza apagada. Elegirla apagada también debe enviarse.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await state.repository.login('pablo', '1234', UserRole.student);
      expect(state.repository.currentUser!.access.flag('contrast'), false);
      expect(state.repository.currentUser!.access.flag('timebar'), false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets('revisar las propuestas sin elegir no modifica al alumno', (
    tester,
  ) async {
    final state = await mount(
      tester,
      UserRole.parent,
      unknown: true,
      initialValues: {
        'stud_access_contrast': true,
        'stud_access_timebar': false,
      },
    );
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await state.repository.login('pablo', '1234', UserRole.student);
    expect(state.repository.currentUser!.access.flag('contrast'), true);
    expect(state.repository.currentUser!.access.flag('timebar'), false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets(
    'personal usa el selector de colores compartido y conserva el color no elegido',
    (tester) async {
      final state = await mount(
        tester,
        UserRole.staff,
        unknown: true,
        section: AccessSettingsSection.personalization,
        initialValues: {'stud_access_main_col': '#ffffff'},
      );
      await tester.ensureVisible(find.text('Colores'));
      await tester.tap(find.text('Colores'));
      await tester.pumpAndSettle();
      expect(find.text('Colores de la agenda'), findsOneWidget);
      expect(find.textContaining('Vista previa propuesta.'), findsOneWidget);
      await tester.ensureVisible(find.text('Azul'));
      await tester.tap(find.text('Azul'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Usar estos colores'));
      await tester.tap(find.text('Usar estos colores'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await state.repository.login('pablo', '1234', UserRole.student);
      expect(state.repository.currentUser!.access.color('main_col'), '#ffffff');
      expect(state.repository.currentUser!.access.color('sec_col'), '#1d3557');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );
}
