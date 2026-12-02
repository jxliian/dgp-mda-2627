import 'dart:async';
import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/task_editor_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CreationApi {
  _CreationApi(this.role, {this.classroom, this.stepsAvailable = true});
  final UserRole role;
  final String? classroom;
  final bool stepsAvailable;
  int taskPosts = 0;
  int stepPosts = 0;
  int reads = 0;
  int? rejectStep;
  bool loseStepResponse = false;
  bool loseTaskResponse = false;
  bool rejectRead = false;
  Completer<void>? gate;
  Json? metadata;
  final descriptions = <String>[];
  late final user = AppUser(
    username: role.name,
    fullName: 'Persona',
    role: role,
    access: AccessSettings({'stud_access_task_mod': true}),
  );
  String get createPath => classroom != null
      ? '/classes/$classroom/tasks'
      : role == UserRole.student
      ? '/student-tasks/me'
      : '/student-tasks/students/pablo';
  String get stepPath => classroom == null
      ? '/student-tasks/42/steps'
      : '/classes/$classroom/tasks/42/steps';

  Json get task => {
    ...metadata!,
    'task_id': 42,
    'task_creator': user.username,
    'creator_role': role.name,
    if (classroom != null) 'class_name': classroom,
    'steps': [
      for (var i = 0; i < descriptions.length; i++)
        {
          'step_id': i + 1,
          'step_index': i,
          'step_description': descriptions[i],
          'step_finished': false,
        },
    ],
  };

  http.Response reply(Json data, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode({'errorCode': 0, ...data})),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  LiveRepository repository() => LiveRepository(
    ApiClient(
      'https://centro/',
      client: MockClient((request) async {
        final path = request.url.path;
        if (path == '/auth/login') {
          return reply({'access_token': 'token', 'user': user.toJson()});
        }
        if (path == '/users/me') return reply(user.toJson());
        if (path == '/openapi.json') {
          return reply({
            'paths': {
              '/users/me': {'get': {}},
              '/student-tasks/me': {'get': {}, 'post': {}},
              '/student-tasks/students/{student_username}': {
                'get': {},
                'post': {},
              },
              '/classes/{class_name}/tasks': {'get': {}, 'post': {}},
              if (stepsAvailable)
                '/student-tasks/{task_id}/steps': {'post': {}},
              if (stepsAvailable)
                '/classes/{class_name}/tasks/{task_id}/steps': {'post': {}},
            },
          });
        }
        if (request.method == 'GET' &&
            (path.endsWith('/avatar') || path.endsWith('/avatar-image'))) {
          return http.Response('', 404);
        }
        if (request.method == 'POST' && path == createPath) {
          expect(request.headers['authorization'], 'Bearer token');
          taskPosts++;
          metadata = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
          expect(metadata!.keys.toSet(), {
            'task_title',
            'task_date',
            'task_duration',
            'task_start_hour',
            'alt_task_id_fk',
          });
          if (loseTaskResponse) throw http.ClientException('Respuesta perdida');
          if (gate != null) await gate!.future;
          return reply(task, 201);
        }
        if (request.method == 'POST' && path == stepPath) {
          expect(request.headers['authorization'], 'Bearer token');
          expect(request.url.queryParameters, isEmpty);
          stepPosts++;
          final body = jsonDecode(request.body) as Map;
          expect(body.keys.toList(), ['step_description']);
          if (stepPosts == rejectStep) {
            return reply({'errorCode': 1005, 'details': 'Paso rechazado'}, 422);
          }
          descriptions.add(body['step_description'] as String);
          if (loseStepResponse) {
            loseStepResponse = false;
            throw http.ClientException('Respuesta perdida');
          }
          return reply({
            'step_id': descriptions.length,
            'step_index': descriptions.length - 1,
            'step_description': descriptions.last,
            'step_finished': false,
            'generic_task_id_fk': 42,
            if (classroom != null) 'class_name': classroom,
          }, 201);
        }
        if (request.method == 'GET' &&
            (path == createPath || path == '/student-tasks/me')) {
          reads++;
          if (rejectRead) {
            return reply({'errorCode': 1005, 'details': 'Sin conexión'}, 503);
          }
          return reply({
            'tasks': [task],
          });
        }
        fail('Petición inesperada: ${request.method} ${request.url}');
      }),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String text) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<AppState> _open(
  WidgetTester tester,
  _CreationApi server, {
  bool mobile = false,
  Size? size,
  double? textScale,
}) async {
  tester.view.physicalSize =
      size ?? (mobile ? const Size(390, 844) : const Size(1280, 960));
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repo = server.repository();
  await repo.login(server.user.username, '1234', server.role);
  final state = AppState(repository: repo);
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        theme: appTheme(state.display, personalized: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              textScale ??
                  (state.display.number('fontsize') / 16).clamp(1.0, 2.5),
            ),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TaskEditorScreen(
                      student: AppUser(
                        username: 'pablo',
                        fullName: 'Pablo García',
                        role: UserRole.student,
                      ),
                      date: DateTime(2026, 11, 29),
                      classroom: server.classroom,
                    ),
                  ),
                );
                if (context.mounted && result == true) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Agenda actualizada')),
                  );
                }
              },
              child: const Text('Abrir editor'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, 'Abrir editor');
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre de la tarea *'),
    'Leer un cuento',
  );
  if (server.role == UserRole.staff) {
    await _tap(tester, 'Elegir hora de inicio');
    // El selector ya propone las 09:00, dentro del horario escolar.
    await _tap(tester, 'OK');
  }
  return state;
}

Future<void> _step(WidgetTester tester, int number, String text) async {
  if (find.text('Siguiente: pasos').evaluate().isNotEmpty) {
    await _tap(tester, 'Siguiente: pasos');
  }
  final field = find.widgetWithText(
    TextFormField,
    'Descripción del paso $number',
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
}

Future<void> _save(WidgetTester tester) => _tap(
  tester,
  find.text('Crear sin pasos').evaluate().isNotEmpty
      ? 'Crear sin pasos'
      : 'Guardar tarea',
);

Future<void> _close(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox.shrink());
  state.dispose();
}

void _expectNoScroll(WidgetTester tester) {
  for (final scroll in tester.stateList<ScrollableState>(
    find.byType(Scrollable),
  )) {
    expect(
      scroll.position.maxScrollExtent,
      0,
      reason: 'La creación no debe necesitar scroll.',
    );
  }
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
  });

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    for (final withSteps in [false, true]) {
      testWidgets(
        '${role.name}: one save creates a task ${withSteps ? 'with ordered steps' : 'without steps'}',
        (tester) async {
          final server = _CreationApi(role);
          final state = await _open(tester, server);
          if (withSteps) {
            await _step(tester, 1, '  Abrir el libro  ');
            await _tap(tester, 'Añadir paso');
            await _step(tester, 2, 'Leer la primera página');
          }
          await _save(tester);
          expect(server.taskPosts, 1);
          expect(
            server.descriptions,
            withSteps ? ['Abrir el libro', 'Leer la primera página'] : isEmpty,
          );
          expect(find.text('Agenda actualizada'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _close(tester, state);
        },
      );
    }
  }

  testWidgets('class task and its steps use the class endpoints', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.staff, classroom: '1A');
    final state = await _open(tester, server);
    await _step(tester, 1, 'Preparar el material');
    await _save(tester);
    expect(server.taskPosts, 1);
    expect(server.descriptions, ['Preparar el material']);
    expect(find.text('Agenda actualizada'), findsOneWidget);
    await _close(tester, state);
  });

  testWidgets(
    'a rejected step resumes without recreating the task or confirmed steps',
    (tester) async {
      final server = _CreationApi(UserRole.parent)..rejectStep = 2;
      final state = await _open(tester, server);
      await _step(tester, 1, 'Abrir el libro');
      await _tap(tester, 'Añadir paso');
      await _step(tester, 2, 'Leer');
      await _save(tester);
      expect(find.textContaining('La tarea ya está creada.'), findsOneWidget);
      expect(server.descriptions, ['Abrir el libro']);
      await _tap(tester, 'Continuar guardando pasos');
      expect(server.reads, 1);
      expect(server.taskPosts, 1);
      expect(server.stepPosts, 3);
      expect(server.descriptions, ['Abrir el libro', 'Leer']);
      expect(find.text('Agenda actualizada'), findsOneWidget);
      await _close(tester, state);
    },
  );

  testWidgets('a lost step response is reconciled before continuing', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.parent)..loseStepResponse = true;
    final state = await _open(tester, server);
    await _step(tester, 1, 'Abrir el libro');
    await _tap(tester, 'Añadir paso');
    await _step(tester, 2, 'Leer');
    await _save(tester);
    server.rejectRead = true;
    await _tap(tester, 'Continuar guardando pasos');
    expect(server.stepPosts, 1);
    server.rejectRead = false;
    await _tap(tester, 'Continuar guardando pasos');
    expect(server.taskPosts, 1);
    expect(server.stepPosts, 2);
    expect(server.descriptions, ['Abrir el libro', 'Leer']);
    await _close(tester, state);
  });

  testWidgets('an uncertain task creation cannot be submitted twice', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.parent)..loseTaskResponse = true;
    final state = await _open(tester, server);
    await _save(tester);
    expect(
      find.textContaining('No se ha podido confirmar si la tarea'),
      findsOneWidget,
    );
    expect(find.text('Guardar tarea'), findsNothing);
    await _tap(tester, 'Volver a la agenda');
    expect(server.taskPosts, 1);
    expect(find.text('Agenda actualizada'), findsOneWidget);
    await _close(tester, state);
  });

  testWidgets(
    'steps can be removed and empty added steps are validated on mobile',
    (tester) async {
      final server = _CreationApi(UserRole.parent);
      final state = await _open(tester, server, mobile: true);
      await _step(tester, 1, 'Abrir el libro');
      await _tap(tester, 'Añadir paso');
      await _save(tester);
      expect(server.taskPosts, 0);
      await _tap(tester, 'Quitar este paso');
      await _save(tester);
      expect(server.descriptions, ['Abrir el libro']);
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  testWidgets('without step endpoints a basic task can still be created', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.parent, stepsAvailable: false);
    final state = await _open(tester, server);
    expect(find.text('Pasos de la tarea'), findsNothing);
    await _save(tester);
    expect(server.taskPosts, 1);
    expect(server.stepPosts, 0);
    await _close(tester, state);
  });

  testWidgets('save stays disabled while task creation is pending', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.parent)..gate = Completer<void>();
    final state = await _open(tester, server);
    await _tap(tester, 'Siguiente: pasos');
    await tester.ensureVisible(find.text('Guardar tarea'));
    await tester.tap(find.text('Guardar tarea'));
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Guardando…'),
    );
    expect(button.onPressed, isNull);
    expect(server.taskPosts, 1);
    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(server.taskPosts, 1);
    await _close(tester, state);
  });

  for (final size in [const Size(1280, 800), const Size(800, 1280)]) {
    for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
      testWidgets(
        '${role.name}: both stages and eight steps fit without scrolling at $size',
        (tester) async {
          final server = _CreationApi(role);
          final state = await _open(tester, server, size: size);
          _expectNoScroll(tester);
          expect(find.text('Descripción del paso 1'), findsNothing);
          await _tap(tester, 'Siguiente: pasos');
          expect(server.taskPosts, 0);
          for (var i = 1; i <= 8; i++) {
            if (i > 1) await _tap(tester, 'Añadir paso');
            await _step(tester, i, 'Acción $i');
            expect(find.byType(TextFormField), findsOneWidget);
            expect(find.text('Paso $i de $i'), findsOneWidget);
            _expectNoScroll(tester);
          }
          await _save(tester);
          expect(server.taskPosts, 1);
          expect(
            server.descriptions,
            List.generate(8, (i) => 'Acción ${i + 1}'),
          );
          await _close(tester, state);
        },
      );
    }
  }

  testWidgets('step stage fits landscape tablet with enlarged text', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.student);
    final state = await _open(
      tester,
      server,
      size: const Size(1280, 800),
      textScale: 2,
    );
    await _tap(tester, 'Siguiente: pasos');
    await _step(tester, 1, 'Preparar');
    _expectNoScroll(tester);
    await _close(tester, state);
  });

  testWidgets(
    'returning to the data and between steps keeps the entire draft',
    (tester) async {
      final server = _CreationApi(UserRole.parent);
      final state = await _open(tester, server);
      await _step(tester, 1, 'Abrir el libro');
      await _tap(tester, 'Añadir paso');
      await _step(tester, 2, 'Leer');
      await tester.tap(find.byTooltip('Paso anterior'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir el libro'), findsOneWidget);
      await _tap(tester, 'Volver a los datos');
      expect(find.text('Leer un cuento'), findsOneWidget);
      expect(find.text('Crear sin pasos'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre de la tarea *'),
        'Mi cuento',
      );
      await _tap(tester, 'Siguiente: pasos');
      expect(find.text('Abrir el libro'), findsOneWidget);
      await tester.tap(find.byTooltip('Siguiente paso'));
      await tester.pumpAndSettle();
      expect(find.text('Leer'), findsOneWidget);
      expect(server.taskPosts, 0);
      await _save(tester);
      expect(server.metadata!['task_title'], 'Mi cuento');
      expect(server.descriptions, ['Abrir el libro', 'Leer']);
      await _close(tester, state);
    },
  );

  testWidgets(
    'header back returns to task data and cancellation writes nothing',
    (tester) async {
      final server = _CreationApi(UserRole.parent);
      final state = await _open(tester, server);
      await _step(tester, 1, 'Preparar');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('Siguiente: pasos'), findsOneWidget);
      expect(find.text('Leer un cuento'), findsOneWidget);
      await _tap(tester, 'Cancelar');
      expect(find.text('Abrir editor'), findsOneWidget);
      expect(server.taskPosts, 0);
      expect(server.stepPosts, 0);
      await _close(tester, state);
    },
  );

  testWidgets('task data is validated before opening the optional steps', (
    tester,
  ) async {
    final server = _CreationApi(UserRole.parent);
    final state = await _open(tester, server);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre de la tarea *'),
      '',
    );
    await _tap(tester, 'Siguiente: pasos');
    expect(find.text('Completa este campo.'), findsOneWidget);
    expect(find.text('Descripción del paso 1'), findsNothing);
    expect(server.taskPosts, 0);
    await _close(tester, state);
  });
}
