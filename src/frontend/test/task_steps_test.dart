import 'dart:async';
import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/class_tasks_screen.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/screens/task_steps_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _username(UserRole role) => switch (role) {
  UserRole.student => 'pablo',
  UserRole.parent => 'familia',
  UserRole.staff => 'lucia',
  UserRole.admin => 'admin',
};

/// Contrato de pasos: consulta en agenda/aula y escrituras independientes.
class _StepApi {
  _StepApi(
    this.role, {
    this.className,
    this.creator,
    this.advertised = true,
    this.taskMod = true,
  });
  final UserRole role;
  final String? className;
  final String? creator;
  final bool advertised;
  final bool taskMod;
  int nextId = 7;
  int? readStatus;
  int? mutationStatus;
  bool omitSteps = false;
  final requests = <http.Request>[];
  final saved = <Json>[];
  int? status;
  bool lostResponse = false;
  bool corruptResponse = false;
  Completer<void>? gate;
  Completer<void>? entered;
  late final user = AppUser(
    username: _username(role),
    fullName: 'Persona',
    role: role,
    access: AccessSettings({'stud_access_task_mod': taskMod}),
  );
  late final task = AgendaTask(
    id: 42,
    title: 'Ordenar libros',
    date: DateTime.now(),
    duration: 10,
    startHour: role == UserRole.staff ? '10:00:00' : '17:00:00',
    creator: creator ?? user.username,
    creatorRole: role,
    className: className,
  );
  Iterable<http.Request> get posts => requests.where(
    (r) => r.method == 'POST' && r.url.pathSegments.last == 'steps',
  );

  void reindex() {
    for (var i = 0; i < saved.length; i++) {
      saved[i]['step_index'] = i;
    }
  }

  List<Json> stepRows() => [
    for (final step in saved)
      {
        'step_id': step['step_id'],
        'step_description': step['step_description'],
        'step_finished': step['step_finished'],
        'step_index': step['step_index'],
      },
  ];
  Json taskJson() => {
    ...task.toJson()..remove('steps'),
    if (!omitSteps) 'steps': stepRows(),
  };

  LiveRepository repository() => LiveRepository(
    ApiClient(
      'https://centro/',
      client: MockClient((request) async {
        requests.add(request);
        final parts = request.url.pathSegments;
        if (request.method == 'GET' &&
            (parts.first == 'student-tasks' || parts.first == 'classes') &&
            readStatus != null) {
          return http.Response(
            jsonEncode({'errorCode': 1005, 'details': 'Lectura rechazada'}),
            readStatus!,
          );
        }
        if ((request.method == 'DELETE' || request.method == 'PUT') &&
            parts.contains('steps')) {
          expectSync(request.headers['authorization'], 'Bearer token');
          expectSync(request.url.queryParameters, isEmpty);
          expectSync(
            parts.take(parts.length - 1).toList(),
            className == null
                ? ['student-tasks', '42', 'steps']
                : ['classes', className, 'tasks', '42', 'steps'],
          );
          if (mutationStatus != null) {
            return http.Response(
              jsonEncode({'errorCode': 1005, 'details': 'Cambio rechazado'}),
              mutationStatus!,
            );
          }
          if (request.method == 'DELETE') {
            expectSync(request.body, isEmpty);
            final id = int.parse(parts.last);
            final index = saved.indexWhere((s) => s['step_id'] == id);
            expectSync(index, greaterThanOrEqualTo(0));
            saved.removeAt(index);
            reindex();
            return http.Response(
              jsonEncode({
                'errorCode': 0,
                'task_id': 42,
                'deleted_step_id': id,
                'deleted_step_index': index,
                'remaining_steps': saved.length,
                if (className != null) 'class_name': className,
              }),
              200,
            );
          }
          if (parts.last != 'order') {
            final id = int.parse(parts.last);
            final body = jsonDecode(request.body) as Map;
            expectSync(
              body.keys,
              everyElement(isIn(['step_description', 'step_index'])),
            );
            expectSync(body, isNotEmpty);
            final old = saved.indexWhere((step) => step['step_id'] == id);
            if (old < 0) {
              return http.Response(
                jsonEncode({
                  'errorCode': 1005,
                  'details': 'Paso no encontrado',
                }),
                404,
              );
            }
            final step = saved.removeAt(old);
            if (body.containsKey('step_description')) {
              step['step_description'] = body['step_description'];
            }
            saved.insert(
              body.containsKey('step_index')
                  ? (body['step_index'] as int).clamp(0, saved.length)
                  : old,
              step,
            );
            reindex();
            if (lostResponse) throw http.ClientException('Respuesta perdida');
            return http.Response(
              jsonEncode({
                'errorCode': 0,
                ...step,
                if (corruptResponse) 'generic_task_id_fk': 999,
              }),
              200,
            );
          }
          expectSync(parts.last, 'order');
          final payload = jsonDecode(request.body) as Map;
          expectSync(payload.keys, ['step_ids']);
          final ids = (payload['step_ids'] as List).cast<int>();
          expectSync(ids.toSet(), saved.map((s) => s['step_id']).toSet());
          final sorted = [
            for (final id in ids) saved.firstWhere((s) => s['step_id'] == id),
          ];
          saved
            ..clear()
            ..addAll(sorted);
          reindex();
          return http.Response(
            jsonEncode({
              'errorCode': 0,
              'task_id': 42,
              'steps': stepRows(),
              if (className != null) 'class_name': className,
            }),
            200,
          );
        }
        Json data;
        switch (request.url.path) {
          case '/auth/login':
            data = {'access_token': 'token', 'user': user.toJson()};
          case '/auth/logout':
            data = {};
          case '/users/me':
            data = user.toJson();
          case '/users/me/avatar':
          case '/users/student/pablo/avatar-image':
            return http.Response(
              '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"></svg>',
              200,
            );
          case '/openapi.json':
            return http.Response(
              jsonEncode({
                'paths': {
                  '/users/me': {'get': {}},
                  '/student-tasks/me': {'get': {}},
                  '/student-tasks/students/{student_username}': {'get': {}},
                  if (advertised) ...{
                    '/student-tasks/{task_id}/steps': {'post': {}},
                    '/student-tasks/{task_id}/steps/{step_id}': {
                      'delete': {},
                      'put': {},
                    },
                    '/student-tasks/{task_id}/steps/order': {'put': {}},
                    '/classes/{class_name}/tasks/{task_id}/steps/{step_id}': {
                      'delete': {},
                      'put': {},
                    },
                    '/classes/{class_name}/tasks/{task_id}/steps/order': {
                      'put': {},
                    },
                    '/classes/{class_name}/tasks/{task_id}/steps': {'post': {}},
                  },
                },
              }),
              200,
            );
          default:
            if (request.method == 'GET' && parts.first == 'student-tasks') {
              expectSync(request.url.queryParameters, {
                'task_date': task.dateKey,
              });
              data = {
                'tasks': [taskJson()],
              };
            } else if (request.method == 'GET' &&
                parts.first == 'classes' &&
                parts.last == 'tasks') {
              data = {
                'class_name': className,
                'tasks': [taskJson()..remove('class_name_fk')],
              };
            } else if (request.method == 'POST' && parts.last == 'steps') {
              expectSync(request.headers['authorization'], 'Bearer token');
              expectSync(request.url.queryParameters, isEmpty);
              expectSync(
                parts,
                className == null
                    ? ['student-tasks', '42', 'steps']
                    : ['classes', className, 'tasks', '42', 'steps'],
              );
              final payload = jsonDecode(request.body) as Map;
              expectSync(payload.keys, ['step_description']);
              expectSync(
                payload['step_description'],
                (payload['step_description'] as String).trim(),
              );
              entered?.complete();
              if (gate != null) await gate!.future;
              if (status != null) {
                return http.Response(
                  jsonEncode({
                    'errorCode': 1005,
                    'details': 'Alta rechazada ($status)',
                  }),
                  status!,
                );
              }
              final step = <String, dynamic>{
                'step_id': nextId++,
                'step_description': payload['step_description'],
                'step_finished': false,
                'step_index': saved.length,
                'generic_task_id_fk': 42,
                if (className != null) 'class_name': className,
              };
              saved.add(step);
              if (lostResponse) throw http.ClientException('Respuesta perdida');
              return http.Response(
                jsonEncode({
                  'errorCode': 0,
                  ...step,
                  if (corruptResponse) 'generic_task_id_fk': 999,
                }),
                201,
              );
            } else {
              fail('Petición no documentada: ${request.method} ${request.url}');
            }
        }
        return http.Response(jsonEncode({'errorCode': 0, ...data}), 200);
      }),
    ),
  );
}

Future<void> _login(LiveRepository repo, _StepApi api) =>
    repo.login(api.user.username, '1234', api.role);

Future<void> _mount(
  WidgetTester tester,
  AppState state,
  AgendaTask task,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (size.width < 600) {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final alumno = AppUser(
    username: 'pablo',
    fullName: 'Pablo',
    role: UserRole.student,
  );
  // La pantalla de la tarea del alumno se ha quedado con dos botones y ya no
  // lleva el de gestionar pasos: con sesión de alumno, la gestión se abre
  // directamente, que es lo que esta prueba mide.
  final esAlumno = state.repository.currentUser?.role == UserRole.student;
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => esAlumno
                      ? TaskStepsScreen(task: task, student: alumno)
                      : TaskDetailScreen(student: alumno, task: task),
                ),
              ),
              child: const Text('Abrir tarea'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, 'Abrir tarea');
  if (!esAlumno) await _tap(tester, 'Pasos de la tarea');
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _describe(WidgetTester tester, String text) async {
  final field = find.byWidgetPredicate(
    (widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Descripción del paso *',
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
}

Future<void> _close(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox.shrink());
  state.dispose();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
  });

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    test(
      '${role.name}: creates a description-only step and uses server id, index and state',
      () async {
        final api = _StepApi(role);
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        // El alumno necesita permiso vigente para gestionar sus pasos.
        if (role == UserRole.student) {
          expect(repo.currentUser!.access.flag('task_mod'), true);
        }
        expect(repo.canCreateTaskSteps(api.task), true);
        expect(repo.hasCompleteTaskSteps, true);
        final created = await repo.createTaskStep(
          api.task,
          '  Leer el enunciado  ',
        );
        expect(created.id, 7);
        expect(created.index, 0);
        expect(created.finished, false);
        expect(created.genericTaskId, 42);
        expect(
          created.complete(true).atIndex(0).toJson()['generic_task_id_fk'],
          42,
        );
        expect(created.required, false);
        final refreshed = (await repo.agenda('pablo', api.task.date)).single;
        expect(refreshed.steps.single.id, 7);
        expect(
          (await repo.taskSteps(refreshed, student: 'pablo')).single.id,
          7,
        );
        expect(api.posts, hasLength(1));
        await repo.logout();
        await _login(repo, api);
        expect((await repo.taskSteps(api.task, student: 'pablo')).single.id, 7);
        expect(
          api.saved,
          hasLength(1),
        ); // Una sesión nueva consulta el registro persistido.
      },
    );

    test(
      '${role.name}: cannot add steps to another creator’s individual task',
      () async {
        final api = _StepApi(role, creator: 'otra_persona');
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        expect(repo.canCreateTaskSteps(api.task), false);
        await expectLater(
          repo.createTaskStep(api.task, 'No autorizado'),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
        );
        expect(api.posts, isEmpty);
      },
    );
  }

  test(
    'a later session reads the server instead of a session-only list',
    () async {
      final api = _StepApi(UserRole.parent)
        ..gate = Completer<void>()
        ..entered = Completer<void>();
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      final pending = repo.createTaskStep(api.task, 'Leer');
      await api.entered!.future;
      await repo.logout();
      await _login(repo, api);
      api.gate!.complete();
      await pending;
      expect(await repo.taskSteps(api.task, student: 'pablo'), hasLength(1));
      expect(api.saved, hasLength(1));
    },
  );

  test(
    'assigned staff uses the encoded class route without owning the task',
    () async {
      final api = _StepApi(
        UserRole.staff,
        className: 'Primero A/#?',
        creator: 'otro_docente',
      );
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      final task = (await repo.classTasks(api.className!)).single;
      expect(task.className, api.className);
      final created = await repo.createTaskStep(task, 'Repartir hojas');
      expect(created.index, 0);
      expect(api.posts.single.url.pathSegments[1], api.className);
    },
  );

  test('admin and non-staff class viewers cannot add steps', () async {
    for (final role in [UserRole.student, UserRole.parent, UserRole.admin]) {
      final api = _StepApi(
        role,
        className: role == UserRole.admin ? null : '1A',
      );
      final repo = api.repository();
      await _login(repo, api);
      expect(repo.canCreateTaskSteps(api.task), false);
      await expectLater(
        repo.createTaskStep(api.task, 'Uno'),
        throwsA(isA<ApiException>()),
      );
      expect(api.posts, isEmpty);
      repo.close();
    }
  });

  test(
    'older servers and blank descriptions do not send unsupported requests',
    () async {
      final api = _StepApi(UserRole.parent, advertised: false);
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      expect(repo.canCreateTaskSteps(api.task), false);
      await expectLater(
        repo.createTaskStep(api.task, 'Uno'),
        throwsA(isA<FeatureUnavailable>()),
      );
      await expectLater(
        repo.createTaskStep(api.task, '  '),
        throwsA(isA<ApiException>()),
      );
      expect(api.posts, isEmpty);
    },
  );

  for (final status in [403, 404, 422, 500]) {
    test(
      'HTTP $status never becomes a confirmed step or an automatic retry',
      () async {
        final api = _StepApi(UserRole.staff)..status = status;
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        await expectLater(
          repo.createTaskStep(api.task, 'Leer'),
          throwsA(
            isA<ApiException>().having((e) => e.status, 'status', status),
          ),
        );
        expect(await repo.taskSteps(api.task, student: 'pablo'), isEmpty);
        await repo.synchronize();
        expect(repo.pendingChanges, 0);
        expect(api.posts, hasLength(1));
      },
    );
  }

  test('a malformed success is not cached under another task', () async {
    final api = _StepApi(UserRole.parent)..corruptResponse = true;
    final repo = api.repository();
    addTearDown(repo.close);
    await _login(repo, api);
    await expectLater(
      repo.createTaskStep(api.task, 'Leer'),
      throwsA(isA<ApiException>()),
    );
    expect(await repo.taskSteps(api.task, student: 'pablo'), hasLength(1));
    expect(api.posts, hasLength(1));
  });

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    for (final size in [const Size(1280, 1000), const Size(390, 844)]) {
      testWidgets('${role.name} saves a step at $size with the new form', (
        tester,
      ) async {
        final api = _StepApi(role);
        final repo = api.repository();
        await _login(repo, api);
        final state = AppState(repository: repo);
        await _mount(tester, state, api.task, size);
        expect(find.text('Esta tarea todavía no tiene pasos.'), findsOneWidget);
        await _tap(tester, 'Añadir paso');
        expect(find.text('Nombre del paso *'), findsNothing);
        expect(find.text('Duración del paso (minutos) *'), findsNothing);
        await _tap(tester, 'Guardar paso');
        expect(find.text('Completa este campo.'), findsOneWidget);
        expect(api.posts, isEmpty);
        await _describe(tester, 'Leer el enunciado');
        await _tap(tester, 'Guardar paso');
        expect(find.text('Paso guardado.'), findsOneWidget);
        expect(find.text('Paso 1'), findsOneWidget);
        expect(find.text('Leer el enunciado'), findsOneWidget);
        expect(find.text('Editar paso'), findsOneWidget);
        expect(find.text('Eliminar paso'), findsOneWidget);
        expect(find.byTooltip('Subir paso 1'), findsOneWidget);
        expect(api.posts, hasLength(1));
        if (role != UserRole.student) {
          await _tap(tester, 'Cerrar pasos');
          expect(find.text('Leer el enunciado'), findsOneWidget);
          await _tap(tester, 'Pasos de la tarea');
          expect(find.text('Leer el enunciado'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await _close(tester, state);
      });
    }
  }

  testWidgets(
    'class steps are created from the class list without a reference pupil',
    (tester) async {
      final api = _StepApi(
        UserRole.staff,
        className: '1A',
        creator: 'otro_docente',
      );
      final repo = api.repository();
      await _login(repo, api);
      final state = AppState(repository: repo);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            home: ClassTasksScreen(classroom: Classroom(name: '1A')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pasos de la tarea Ordenar libros'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Añadir paso');
      await _describe(tester, 'Repartir material');
      await _tap(tester, 'Guardar paso');
      expect(api.posts.single.url.path, '/classes/1A/tasks/42/steps');
      await _tap(tester, 'Cerrar pasos');
      expect(
        find.text('Pasos del aula actualizados en el servidor.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  testWidgets(
    'description is retained after rejection and cancellation sends no step',
    (tester) async {
      final api = _StepApi(UserRole.parent)..status = 422;
      final repo = api.repository();
      await _login(repo, api);
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(1280, 1000));
      await _tap(tester, 'Añadir paso');
      await _describe(tester, 'Leer');
      await _tap(tester, 'Guardar paso');
      expect(find.text('Alta rechazada (422)'), findsOneWidget);
      expect(find.text('Leer'), findsOneWidget);
      expect(await repo.taskSteps(api.task, student: 'pablo'), isEmpty);
      await _tap(tester, 'Cancelar');
      expect(api.posts, hasLength(1));
      expect(find.text('Paso guardado.'), findsNothing);
      await _close(tester, state);
    },
  );

  testWidgets(
    'an uncertain response is not resent or added to offline synchronization',
    (tester) async {
      final api = _StepApi(UserRole.parent)..lostResponse = true;
      final repo = api.repository();
      await _login(repo, api);
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(1280, 1000));
      await _tap(tester, 'Añadir paso');
      await _describe(tester, 'Leer');
      await _tap(tester, 'Guardar paso');
      expect(find.textContaining('podría haberse guardado'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(api.posts, hasLength(1));
      expect(api.saved, hasLength(1));
      expect(await repo.taskSteps(api.task, student: 'pablo'), hasLength(1));
      expect(repo.pendingChanges, 0);
      await _close(tester, state);
    },
  );

  testWidgets('a pending submission blocks double clicks and back navigation', (
    tester,
  ) async {
    final api = _StepApi(UserRole.student)..gate = Completer<void>();
    final repo = api.repository();
    await _login(repo, api);
    final state = AppState(repository: repo);
    await _mount(tester, state, api.task, const Size(1280, 1000));
    await _tap(tester, 'Añadir paso');
    await _describe(tester, 'Leer');
    final button = find.widgetWithText(FilledButton, 'Guardar paso');
    final submit = tester.widget<FilledButton>(button).onPressed!;
    submit();
    submit();
    await tester.pump();
    expect(api.posts, hasLength(1));
    expect(find.text('Guardando…'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pump();
    expect(find.text('Guardando…'), findsOneWidget);
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Paso guardado.'), findsOneWidget);
    expect(api.posts, hasLength(1));
    await _close(tester, state);
  });

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    for (final classroom in [null, if (role == UserRole.staff) 'Aula /#?']) {
      test(
        '${role.name}: edits description and index in $classroom while preserving id and state',
        () async {
          final api = _StepApi(role, className: classroom);
          final repo = api.repository();
          addTearDown(repo.close);
          await _login(repo, api);
          await repo.createTaskStep(api.task, 'Uno');
          await repo.createTaskStep(api.task, 'Dos');
          api.saved.first['step_finished'] = true;
          final updated = await repo.updateTaskStep(
            api.task,
            7,
            description: '  Revisar  ',
            index: 99,
          );
          expect(updated.id, 7);
          expect(updated.finished, true);
          expect(updated.index, 1);
          expect(updated.genericTaskId, 42);
          expect(updated.description, 'Revisar');
          final request = api.requests.lastWhere((r) => r.method == 'PUT');
          expect(jsonDecode(request.body), {
            'step_description': 'Revisar',
            'step_index': 99,
          });
          final fresh = await repo.taskWithSteps(
            api.task,
            student: classroom == null ? 'pablo' : null,
          );
          expect(fresh.steps.map((s) => s.id), [8, 7]);
          await repo.updateTaskStep(fresh, 7, description: 'Comprobar');
          expect(
            jsonDecode(api.requests.lastWhere((r) => r.method == 'PUT').body),
            {'step_description': 'Comprobar'},
          );
          expect(api.saved.last['step_finished'], true);
          await repo.updateTaskStep(fresh, 7, index: 0);
          expect(
            jsonDecode(api.requests.lastWhere((r) => r.method == 'PUT').body),
            {'step_index': 0},
          );
          expect(api.saved.map((s) => s['step_id']), [7, 8]);
        },
      );
    }
  }

  testWidgets(
    'a rejected edit retains text and cancel reloads the unchanged step',
    (tester) async {
      final api = _StepApi(UserRole.parent)..mutationStatus = 422;
      final repo = api.repository();
      await _login(repo, api);
      await repo.createTaskStep(api.task, 'Original');
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(390, 844));
      await _tap(tester, 'Editar paso');
      await _describe(tester, 'Revisar');
      await _tap(tester, 'Guardar cambios');
      expect(find.text('Cambio rechazado'), findsOneWidget);
      expect(find.text('Revisar'), findsOneWidget);
      expect(api.saved.single['step_description'], 'Original');
      await _tap(tester, 'Cancelar');
      expect(find.text('Original'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'PUT'), hasLength(1));
      await _close(tester, state);
    },
  );

  test(
    'invalid edits and a non-author class teacher never send an unsupported PUT',
    () async {
      final api = _StepApi(UserRole.student);
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      await expectLater(
        repo.updateTaskStep(api.task, 7),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.updateTaskStep(api.task, 7, description: '  '),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.updateTaskStep(api.task, 7, index: -1),
        throwsA(isA<ApiException>()),
      );
      expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
      final otherApi = _StepApi(
        UserRole.staff,
        className: '1A',
        creator: 'otro_docente',
      );
      final other = otherApi.repository();
      addTearDown(other.close);
      await _login(other, otherApi);
      expect(other.canCreateTaskSteps(otherApi.task), true);
      expect(other.canDeleteTaskSteps(otherApi.task), true);
      expect(other.canEditTaskSteps(otherApi.task), false);
      await expectLater(
        other.updateTaskStep(otherApi.task, 7, description: 'No autorizado'),
        throwsA(isA<ApiException>()),
      );
      expect(otherApi.requests.where((r) => r.method == 'PUT'), isEmpty);
    },
  );

  for (final status in [403, 404, 422, 500]) {
    test(
      'HTTP $status editing does not replace a step or queue a retry',
      () async {
        final api = _StepApi(UserRole.parent)..mutationStatus = status;
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        await repo.createTaskStep(api.task, 'Conservar');
        await expectLater(
          repo.updateTaskStep(api.task, 7, description: 'Cambiar'),
          throwsA(
            isA<ApiException>().having((e) => e.status, 'status', status),
          ),
        );
        expect(api.saved.single['step_description'], 'Conservar');
        expect(api.requests.where((r) => r.method == 'PUT'), hasLength(1));
        expect(repo.pendingChanges, 0);
      },
    );
  }

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    testWidgets('${role.name}: edits a step and reloads its saved content', (
      tester,
    ) async {
      final api = _StepApi(role);
      final repo = api.repository();
      await _login(repo, api);
      await repo.createTaskStep(api.task, 'Leer');
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(390, 844));
      await _tap(tester, 'Editar paso');
      await _describe(tester, 'Leer y revisar');
      await _tap(tester, 'Guardar cambios');
      expect(find.text('Paso actualizado.'), findsOneWidget);
      expect(find.text('Leer y revisar'), findsOneWidget);
      expect(api.saved.single['step_id'], 7);
      expect(api.posts, hasLength(1));
      expect(api.requests.where((r) => r.method == 'PUT'), hasLength(1));
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    });
  }

  for (final role in [UserRole.student, UserRole.parent]) {
    testWidgets('${role.name}: moves a step using its index update endpoint', (
      tester,
    ) async {
      final api = _StepApi(role);
      final repo = api.repository();
      await _login(repo, api);
      await repo.createTaskStep(api.task, 'Uno');
      await repo.createTaskStep(api.task, 'Dos');
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(1280, 1000));
      final down = find.byTooltip('Bajar paso 1');
      await tester.ensureVisible(down);
      await tester.tap(down);
      await tester.pumpAndSettle();
      final request = api.requests.singleWhere((r) => r.method == 'PUT');
      expect(request.url.path, '/student-tasks/42/steps/7');
      expect(jsonDecode(request.body), {'step_index': 1});
      expect(api.saved.map((s) => s['step_id']), [8, 7]);
      await _close(tester, state);
    });
  }

  test(
    'student without task permission cannot create or delete; schedules apply to adults',
    () async {
      final api = _StepApi(UserRole.student, taskMod: false);
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      expect(repo.canCreateTaskSteps(api.task), false);
      expect(repo.canDeleteTaskSteps(api.task), false);
      await expectLater(
        repo.deleteTaskStep(api.task, 7),
        throwsA(isA<ApiException>()),
      );
      expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);
      for (final role in [UserRole.parent, UserRole.staff]) {
        final adultApi = _StepApi(role);
        final adult = adultApi.repository();
        addTearDown(adult.close);
        await _login(adult, adultApi);
        final invalid = AgendaTask.fromJson({
          ...adultApi.task.toJson(),
          'task_start_hour': role == UserRole.parent ? '10:00:00' : '17:00:00',
        });
        expect(adult.canCreateTaskSteps(invalid), false);
        expect(adult.canDeleteTaskSteps(invalid), false);
        expect(adult.canReorderTaskSteps(invalid), false);
      }
    },
  );

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    test(
      '${role.name}: deletes one step without a body and reads reindexed survivors',
      () async {
        final api = _StepApi(role);
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        final one = await repo.createTaskStep(api.task, 'Primero');
        final two = await repo.createTaskStep(api.task, 'Segundo');
        await repo.deleteTaskStep(api.task, one.id);
        final steps = await repo.taskSteps(api.task, student: 'pablo');
        expect(steps.single.id, two.id);
        expect(steps.single.index, 0);
        expect(steps.single.description, 'Segundo');
        expect(api.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      },
    );
  }

  for (final classroom in [null, 'Primero A/#?']) {
    test(
      'staff reorders every id in $classroom and reloads server state',
      () async {
        final api = _StepApi(UserRole.staff, className: classroom);
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        await repo.createTaskStep(api.task, 'Uno');
        await repo.createTaskStep(api.task, 'Dos');
        final task = await repo.taskWithSteps(
          api.task,
          student: classroom == null ? 'pablo' : null,
        );
        final ids = task.steps.map((s) => s.id).toList().reversed.toList();
        final ordered = await repo.reorderTaskSteps(task, ids);
        expect(ordered.map((s) => s.id), ids);
        expect(ordered.map((s) => s.index), [0, 1]);
        final fresh = await repo.taskWithSteps(
          api.task,
          student: classroom == null ? 'pablo' : null,
        );
        expect(fresh.steps.map((s) => s.id), ids);
        await repo.deleteTaskStep(fresh, ids.first);
        expect(
          (await repo.taskWithSteps(
            api.task,
            student: classroom == null ? 'pablo' : null,
          )).steps.single.index,
          0,
        );
      },
    );
  }

  test(
    'reordering rejects incomplete, duplicated and foreign ids before sending',
    () async {
      final api = _StepApi(UserRole.staff);
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      await repo.createTaskStep(api.task, 'Uno');
      await repo.createTaskStep(api.task, 'Dos');
      final task = await repo.taskWithSteps(api.task, student: 'pablo');
      for (final ids in [
        <int>[],
        [7],
        [7, 7],
        [7, 99],
      ]) {
        await expectLater(
          repo.reorderTaskSteps(task, ids),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
        );
      }
      expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
    },
  );

  test(
    'parent, student and staff viewing another author cannot reorder',
    () async {
      for (final role in [UserRole.parent, UserRole.student, UserRole.staff]) {
        final api = _StepApi(
          role,
          className: role == UserRole.staff ? '1A' : null,
          creator: role == UserRole.staff ? 'otro_docente' : null,
        );
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        expect(repo.canCreateTaskSteps(api.task), true);
        expect(repo.canDeleteTaskSteps(api.task), true);
        expect(repo.canReorderTaskSteps(api.task), false);
        await expectLater(
          repo.reorderTaskSteps(api.task, []),
          throwsA(isA<ApiException>()),
        );
        expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
      }
    },
  );

  test(
    'class steps in a pupil agenda use the agenda GET for both pupil and parent',
    () async {
      for (final role in [UserRole.student, UserRole.parent]) {
        final api = _StepApi(role, className: '1A', creator: 'lucia');
        api.saved.add({
          'step_id': 7,
          'step_description': 'Leer',
          'step_finished': true,
          'step_index': 0,
        });
        final repo = api.repository();
        addTearDown(repo.close);
        await _login(repo, api);
        final task = await repo.taskWithSteps(api.task, student: 'pablo');
        expect(task.steps.single.finished, true);
        expect(task.className, '1A');
        expect(
          api.requests.where((r) => r.url.path.startsWith('/classes')),
          isEmpty,
        );
        expect(repo.canDeleteTaskSteps(task), false);
      }
    },
  );

  test(
    'missing steps is unavailable; an explicit empty array means no steps',
    () async {
      final api = _StepApi(UserRole.parent)..omitSteps = true;
      final repo = api.repository();
      addTearDown(repo.close);
      await _login(repo, api);
      await expectLater(
        repo.taskWithSteps(api.task, student: 'pablo'),
        throwsA(isA<FeatureUnavailable>()),
      );
      api.omitSteps = false;
      expect(
        (await repo.taskWithSteps(api.task, student: 'pablo')).steps,
        isEmpty,
      );
    },
  );

  testWidgets(
    'delete asks for confirmation and cancelling does not send DELETE',
    (tester) async {
      final api = _StepApi(UserRole.parent);
      final repo = api.repository();
      await _login(repo, api);
      await repo.createTaskStep(api.task, 'Primero');
      await repo.createTaskStep(api.task, 'Segundo');
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(390, 844));
      final first = find.widgetWithText(TextButton, 'Eliminar paso').first;
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await _tap(tester, 'Cancelar');
      expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await _tap(tester, 'Eliminar');
      expect(api.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(find.text('Primero'), findsNothing);
      expect(find.text('Segundo'), findsOneWidget);
      expect(find.text('Paso 1'), findsOneWidget);
      expect(find.text('Paso 2'), findsNothing);
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  testWidgets('failed deletion keeps the server list and shows the error', (
    tester,
  ) async {
    final api = _StepApi(UserRole.parent)..mutationStatus = 403;
    final repo = api.repository();
    await _login(repo, api);
    await repo.createTaskStep(api.task, 'Conservar');
    final state = AppState(repository: repo);
    await _mount(tester, state, api.task, const Size(1280, 1000));
    await _tap(tester, 'Eliminar paso');
    await _tap(tester, 'Eliminar');
    expect(find.text('Cambio rechazado'), findsOneWidget);
    expect(find.text('Conservar'), findsOneWidget);
    expect(api.saved, hasLength(1));
    await _close(tester, state);
  });

  for (final status in [null, 422]) {
    testWidgets(
      'staff move sends the complete order; conflict $status refreshes safely',
      (tester) async {
        final api = _StepApi(UserRole.staff)..mutationStatus = status;
        final repo = api.repository();
        await _login(repo, api);
        await repo.createTaskStep(api.task, 'Uno');
        await repo.createTaskStep(api.task, 'Dos');
        final state = AppState(repository: repo);
        await _mount(tester, state, api.task, const Size(390, 844));
        final down = find.byTooltip('Bajar paso 1');
        await tester.ensureVisible(down);
        await tester.tap(down);
        await tester.pumpAndSettle();
        final request = api.requests.singleWhere((r) => r.method == 'PUT');
        expect(jsonDecode(request.body), {
          'step_ids': [8, 7],
        });
        expect(
          api.saved.map((s) => s['step_id']),
          status == null ? [8, 7] : [7, 8],
        );
        if (status != null) {
          expect(find.text('Cambio rechazado'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await _close(tester, state);
      },
    );
  }

  testWidgets(
    'retry after successful create but failed GET never repeats the POST',
    (tester) async {
      final api = _StepApi(UserRole.parent);
      final repo = api.repository();
      await _login(repo, api);
      final state = AppState(repository: repo);
      await _mount(tester, state, api.task, const Size(1280, 1000));
      await _tap(tester, 'Añadir paso');
      await _describe(tester, 'Leer');
      api.readStatus = 500;
      await _tap(tester, 'Guardar paso');
      expect(
        find.text(
          'No se ha podido completar la operación. Inténtalo de nuevo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Añadir paso'), findsNothing);
      api.readStatus = null;
      await _tap(tester, 'Volver a intentar');
      expect(find.text('Leer'), findsOneWidget);
      expect(api.posts, hasLength(1));
      await _close(tester, state);
    },
  );

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    test(
      '${role.name}: demo follows description-only ownership and server order rules',
      () async {
        final repo = DemoRepository();
        await repo.login(_username(role), '1234', role);
        if (role == UserRole.student) {
          repo.currentUser!.access.values['stud_access_task_mod'] = true;
        }
        final task = await repo.saveTask(
          'pablo',
          TaskDraft(
            title: 'Leer',
            date: DateTime.now(),
            duration: 10,
            startHour: role == UserRole.staff ? '10:00:00' : '17:00:00',
          ),
        );
        final one = await repo.createTaskStep(task, '  Abrir libro  ');
        final two = await repo.createTaskStep(task, 'Leer');
        expect(one.description, 'Abrir libro');
        expect(one.index, 0);
        expect(two.index, 1);
        expect(one.finished, false);
        expect(
          (await repo.taskSteps(task, student: 'pablo')).map((s) => s.id),
          [one.id, two.id],
        );
        final edited = await repo.updateTaskStep(
          task,
          one.id,
          description: 'Abrir y revisar',
          index: 99,
        );
        expect(edited.id, one.id);
        expect(edited.finished, false);
        expect(edited.index, 1);
        final fresh = await repo.taskWithSteps(task, student: 'pablo');
        if (role == UserRole.staff) {
          await repo.reorderTaskSteps(fresh, [two.id, one.id]);
          expect(
            (await repo.taskSteps(task, student: 'pablo')).map((s) => s.id),
            [two.id, one.id],
          );
        } else {
          await expectLater(
            repo.reorderTaskSteps(fresh, [two.id, one.id]),
            throwsA(isA<ApiException>()),
          );
        }
        await repo.deleteTaskStep(task, one.id);
        final remaining = await repo.taskSteps(task, student: 'pablo');
        expect(remaining.single.id, two.id);
        expect(remaining.single.index, 0);
        expect(
          (await repo.agenda(
            'pablo',
            task.date,
          )).firstWhere((t) => t.id == task.id).steps.single.id,
          two.id,
        );
        await repo.logout();
        await repo.login(
          role == UserRole.staff ? 'familia' : 'lucia',
          '1234',
          role == UserRole.staff ? UserRole.parent : UserRole.staff,
        );
        expect(repo.canCreateTaskSteps(task), false);
        await expectLater(
          repo.createTaskStep(task, 'Ajeno'),
          throwsA(isA<ApiException>()),
        );
        repo.close();
      },
    );
  }

  test(
    'demo staff needs a current relationship; class staff need not be the creator',
    () async {
      const name = 'Aula de la autonomía';
      final repo = DemoRepository();
      await repo.login('lucia', '1234', UserRole.staff);
      final own = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Leer',
          date: DateTime.now(),
          duration: 10,
          startHour: '10:00:00',
        ),
      );
      final group = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Repartir',
          date: DateTime.now(),
          duration: 10,
          startHour: '10:00:00',
        ),
        classroom: name,
      );
      await repo.logout();
      await repo.login('admin', '1234', UserRole.admin);
      await repo.saveUser({
        'username': 'marta',
        'full_name': 'Marta',
        'role': 'staff',
        'password': '1234',
      });
      await repo.addStaff(name, 'marta');
      await repo.removeStaff(name, 'lucia');
      await repo.logout();
      await repo.login('lucia', '1234', UserRole.staff);
      await expectLater(
        repo.createTaskStep(own, 'Sin relación'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.createTaskStep(group, 'Sin clase'),
        throwsA(isA<ApiException>()),
      );
      await repo.logout();
      await repo.login('marta', '1234', UserRole.staff);
      await repo.createTaskStep(group, 'Repartir hojas');
      expect(
        (await repo.taskSteps(group)).single.description,
        'Repartir hojas',
      );
      repo.close();
    },
  );
}
