// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive,
// coherencia, reutilización y validación del funcionamiento tras los cambios.

import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/models/task_timer.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/screens/access_editor.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/widgets/task_countdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Server {
  bool timerEnabled = true;
  final requests = <http.Request>[];
  late final repo = LiveRepository(
    ApiClient(
      'http://school.test',
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'PUT' &&
            request.url.path == '/users/student/pablo') {
          final changes = jsonDecode(request.body) as Map<String, dynamic>;
          expect(changes.keys, ['stud_access_timebar']);
          timerEnabled = changes['stud_access_timebar'] as bool;
          return http.Response(jsonEncode({'errorCode': 0}), 200);
        }
        final data = switch (request.url.path) {
          '/auth/login' => {
            'access_token': 'token',
            'user': {'username': 'pablo', 'role': 'student'},
          },
          '/openapi.json' => {
            'paths': {
              '/users/me': {'get': {}},
            },
          },
          '/users/me' => {
            'username': 'pablo',
            'role': 'student',
            'full_name': 'Pablo',
            'stud_access_talkback': false,
            'stud_access_timebar': timerEnabled,
            'stud_access_profile_mod': true,
          },
          _ => throw StateError(
            'El temporizador no debe llamar a la API: ${request.url}',
          ),
        };
        return http.Response(
          jsonEncode({'errorCode': 0, ...data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  );
  Future<AppState> login() async {
    await repo.login('pablo', '1234', UserRole.student);
    return AppState(repository: repo);
  }
}

AgendaTask _task({int id = 1, DateTime? date}) => AgendaTask(
  id: id,
  title: 'Preparar mochila',
  date: date ?? DateTime(2026, 11, 30),
  duration: 1,
  creator: 'lucia',
  startHour: '17:00:00',
  stepsLoaded: true,
  steps: [
    TaskStep(
      id: 10,
      title: 'Saca la mochila',
      description: 'Ponla en la mesa.',
      index: 0,
    ),
    TaskStep(
      id: 11,
      title: 'Guarda el cuaderno',
      description: 'Coloca el cuaderno dentro.',
      index: 1,
    ),
  ],
);

Future<void> _show(WidgetTester tester, AppState state, AgendaTask task) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        locale: const Locale('es', 'ES'),
        supportedLocales: const [Locale('es', 'ES')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: TaskDetailScreen(
          key: UniqueKey(),
          student: state.user!,
          task: task,
          dayTasks: [
            task,
            AgendaTask(
              id: 2,
              title: 'Otra actividad',
              date: task.date,
              duration: 60,
              creator: 'lucia',
              startHour: '17:00:10',
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final enabled in [false, true]) {
    testWidgets(
      'accessibility saves timer=$enabled and task respects the setting',
      (tester) async {
        final server = _Server()..timerEnabled = !enabled;
        final state = await server.login();
        // Los apoyos tienen pantalla propia dentro de accesibilidad, y al
        // guardar vuelve sola: se abre empujada, como en la aplicación.
        await tester.pumpWidget(
          AppScope(
            state: state,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AccessSettingsScreen(
                            user: state.user!,
                            section: AccessSettingsSection.supports,
                          ),
                        ),
                      ),
                      child: const Text('abrir apoyos'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('abrir apoyos'));
        await tester.pumpAndSettle();
        final toggle = find.widgetWithText(SwitchListTile, 'Tiempo en números');
        await tester.ensureVisible(toggle);
        expect(tester.widget<SwitchListTile>(toggle).value, !enabled);
        await tester.tap(find.text('Tiempo en números'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Guardar'));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(server.timerEnabled, enabled);
        expect(state.access.flag('timebar'), enabled);
        expect(server.requests.where((r) => r.method == 'PUT'), hasLength(1));
        await _show(tester, state, _task());
        // El aro está siempre, porque toda tarea tiene duración; lo que
        // enciende el ajuste es el tiempo escrito dentro de él.
        expect(find.byType(TaskCountdown), findsOneWidget);
        expect(
          tester.widget<TaskCountdown>(find.byType(TaskCountdown)).showTime,
          enabled,
        );
        expect(find.text('01:00'), enabled ? findsOneWidget : findsNothing);
        expect(find.byTooltip('Empezar tarea'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      },
    );
  }

  testWidgets('a task with a saved pause works without the written time', (
    tester,
  ) async {
    final server = _Server()..timerEnabled = false;
    final state = await server.login();
    final task = _task();
    await state.saveTaskTimer(task, running: false, remainingSeconds: 43);
    await _show(tester, state, task);
    // El aro y los mandos siguen; lo único que falta es la cifra.
    expect(find.byType(TaskCountdown), findsOneWidget);
    expect(find.text('00:43'), findsNothing);
    expect(find.text('En pausa'), findsOneWidget);
    expect(find.byTooltip('Reanudar tarea'), findsOneWidget);
    expect(find.text('Pausar tarea'), findsNothing);
    await tester.tap(find.byTooltip('Reanudar tarea'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente paso'));
    await tester.pumpAndSettle();
    expect(find.text('Guarda el cuaderno'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets(
    'circle empties with remaining time, freezes in pause and reaches zero',
    (tester) async {
      var now = DateTime.utc(2026, 11, 30, 17);
      final timer = TaskTimer(120, now: () => now);
      timer.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskCountdown(timer: timer, paused: false, showTime: true),
          ),
        ),
      );
      expect(find.text('02:00'), findsOneWidget);
      expect(timer.fraction, 1);
      final firstPainter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(TaskCountdown),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
      now = now.add(const Duration(seconds: 30));
      timer.pause();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskCountdown(timer: timer, paused: true, showTime: true),
          ),
        ),
      );
      expect(find.text('01:30'), findsOneWidget);
      expect(find.text('En pausa'), findsOneWidget);
      expect(timer.fraction, .75);
      final pausedPainter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(TaskCountdown),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
      expect(pausedPainter.shouldRepaint(firstPainter), true);
      now = now.add(const Duration(hours: 2));
      expect(timer.label, '01:30');
      expect(timer.fraction, .75);
      timer.start();
      now = now.add(const Duration(seconds: 90));
      timer.pause();
      await tester.pump();
      expect(find.text('00:00'), findsOneWidget);
      expect(timer.fraction, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      timer.dispose();
    },
  );

  testWidgets(
    'start, pause and resume only the clock without API writes or conflict navigation',
    (tester) async {
      final server = _Server();
      final state = await server.login();
      final task = _task();
      await _show(tester, state, task);
      final initialRequests = server.requests.length;
      expect(find.byType(TaskCountdown), findsOneWidget);
      await tester.tap(find.byTooltip('Empezar tarea'));
      await tester.pumpAndSettle();
      expect(find.text('En curso'), findsOneWidget);
      await tester.tap(find.text('Pausar tarea'));
      await tester.pumpAndSettle();
      expect(find.text('En pausa'), findsOneWidget);
      final pausedTime = tester
          .widget<TaskCountdown>(find.byType(TaskCountdown))
          .timer
          .label;
      await tester.pump(const Duration(minutes: 10));
      expect(
        tester.widget<TaskCountdown>(find.byType(TaskCountdown)).timer.label,
        pausedTime,
      );
      await tester.tap(find.byTooltip('Reanudar tarea'));
      await tester.pumpAndSettle();
      expect(find.text('En curso'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Tarea no completada'), findsNothing);
      expect(find.text('Otra actividad'), findsNothing);
      expect(find.text('Saca la mochila'), findsOneWidget);
      expect(server.requests.length, initialRequests);
      final saved = await state.savedTaskTimer(task);
      expect(saved.startHour, task.startHour);
      expect(saved.finished, false);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets(
    'restores the paused time and step after reopening on the same device',
    (tester) async {
      final server = _Server();
      final state = await server.login();
      final task = _task();
      await state.saveTaskStep(task, 11);
      await state.saveTaskTimer(task, running: false, remainingSeconds: 43);
      state.dispose();
      final reopened = _Server();
      final freshState = await reopened.login();
      await _show(tester, freshState, task);
      expect(find.text('Guarda el cuaderno'), findsOneWidget);
      expect(find.text('En pausa'), findsOneWidget);
      expect(find.text('00:43'), findsOneWidget);
      final requests = reopened.requests.length;
      await tester.tap(find.byTooltip('Reanudar tarea'));
      await tester.pumpAndSettle();
      expect(find.text('Guarda el cuaderno'), findsOneWidget);
      expect(find.text('00:43'), findsOneWidget);
      expect(find.text('En curso'), findsOneWidget);
      expect(reopened.requests.length, requests);
      await tester.pumpWidget(const SizedBox.shrink());
      freshState.dispose();
    },
  );

  test('timer persistence is separated by task and date', () async {
    final server = _Server();
    final state = await server.login();
    final task = _task();
    await state.saveTaskTimer(task, running: false, remainingSeconds: 23);
    expect((await state.savedTaskTimer(task)).remainingSeconds, 23);
    expect((await state.savedTaskTimer(_task(id: 8))).remainingSeconds, isNull);
    expect(
      (await state.savedTaskTimer(
        _task(date: DateTime(2026, 12, 1)),
      )).remainingSeconds,
      isNull,
    );
    state.dispose();
  });
}
