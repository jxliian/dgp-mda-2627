import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TaskServer {
  _TaskServer(this.role, {this.permitted = true, this.editAvailable = true});
  final UserRole role;
  final bool permitted;
  final bool editAvailable;
  final writes = <http.Request>[];
  late final user = AppUser(
    username: role.name,
    fullName: 'Persona',
    role: role,
    access: AccessSettings({
      'stud_access_task_mod': permitted,
      'stud_access_profile_mod': true,
    }),
  );
  late final task = AgendaTask(
    id: 42,
    title: 'Original',
    date: DateTime(2026, 11, 28),
    duration: 10,
    creator: user.username,
    creatorRole: role,
    startHour: role == UserRole.staff ? '10:00:00' : '17:00:00',
  );

  LiveRepository repository() => LiveRepository(
    ApiClient(
      'https://centro/',
      client: MockClient((request) async {
        Json data;
        final path = request.url.path;
        if (path == '/auth/login') {
          data = {'access_token': 'token', 'user': user.toJson()};
        } else if (path == '/users/me') {
          data = user.toJson();
        } else if (path == '/openapi.json') {
          return http.Response(
            jsonEncode({
              'paths': {
                '/users/me': {'get': {}},
                '/users/me/avatar': {'get': {}, 'put': {}},
                '/users/{role}/{username}/avatar': {'put': {}},
                // Los esquemas nuevos prohíben steps en la edición de tareas.
                '/student-tasks/me': {'post': {}},
                if (editAvailable) '/student-tasks/me/{task_id}': {'put': {}},
                if (editAvailable)
                  '/student-tasks/students/{student_username}/{task_id}': {
                    'put': {},
                  },
              },
            }),
            200,
          );
        } else if (request.method == 'PUT' &&
            path.contains('/student-tasks/')) {
          writes.add(request);
          expect(request.headers['authorization'], 'Bearer token');
          expect(request.url.queryParameters, {'task_date': '2026-11-28'});
          expect(
            path,
            role == UserRole.student
                ? '/student-tasks/me/42'
                : '/student-tasks/students/pablo/42',
          );
          final body = Map<String, dynamic>.from(
            jsonDecode(request.body) as Map,
          );
          expect(body.keys.toSet(), {
            'task_title',
            'task_date',
            'task_duration',
            'task_start_hour',
            'alt_task_id_fk',
          });
          data = {...task.toJson()..remove('steps'), ...body};
        } else if (request.method == 'PUT' && path.endsWith('/avatar')) {
          writes.add(request);
          expect(request.headers['authorization'], 'Bearer token');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data'),
          );
          expect(latin1.decode(request.bodyBytes), contains('name="file"'));
          data = {};
        } else if (request.method == 'GET' &&
            (path.endsWith('/avatar') || path.endsWith('/avatar-image'))) {
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
            200,
          );
        } else {
          fail('Petición inesperada: ${request.method} ${request.url}');
        }
        return http.Response(jsonEncode({'errorCode': 0, ...data}), 200);
      }),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    test(
      '${role.name}: task update uses the new route and the original query date',
      () async {
        final server = _TaskServer(role);
        final repo = server.repository();
        addTearDown(repo.close);
        await repo.login(role.name, '1234', role);
        expect(repo.canModifyTask(server.task), true);
        final updated = await repo.saveTask(
          'pablo',
          TaskDraft(
            title: 'Actualizada',
            date: DateTime(2026, 11, 29),
            duration: 20,
            startHour: server.task.startHour,
          ),
          previous: server.task,
        );
        expect(server.writes, hasLength(1));
        expect(updated.title, 'Actualizada');
        expect(updated.dateKey, '2026-11-29');
        expect(updated.stepsLoaded, false);
      },
    );
  }
  for (final role in [UserRole.student, UserRole.staff]) {
    test(
      '${role.name}: another author is rejected without sending PUT',
      () async {
        final server = _TaskServer(role);
        final repo = server.repository();
        addTearDown(repo.close);
        await repo.login(role.name, '1234', role);
        final other = AgendaTask.fromJson({
          ...server.task.toJson(),
          'task_creator': 'otra_persona',
        });
        expect(repo.canModifyTask(other), false);
        await expectLater(
          repo.saveTask(
            'pablo',
            TaskDraft(
              title: 'Ajena',
              date: other.date,
              duration: 10,
              startHour: other.startHour,
            ),
            previous: other,
          ),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
        );
        expect(server.writes, isEmpty);
      },
    );
  }
  test(
    'an older server hides task editing and receives no unsupported PUT',
    () async {
      final server = _TaskServer(UserRole.student, editAvailable: false);
      final repo = server.repository();
      addTearDown(repo.close);
      await repo.login('student', '1234', UserRole.student);
      expect(repo.canModifyTask(server.task), false);
      await expectLater(
        repo.saveTask(
          'pablo',
          TaskDraft(title: 'Editar', date: server.task.date, duration: 10),
          previous: server.task,
        ),
        throwsA(isA<FeatureUnavailable>()),
      );
      expect(server.writes, isEmpty);
    },
  );
  test('student without task permission cannot edit or send a PUT', () async {
    final server = _TaskServer(UserRole.student, permitted: false);
    final repo = server.repository();
    addTearDown(repo.close);
    await repo.login('student', '1234', UserRole.student);
    expect(repo.canModifyTask(server.task), false);
    await expectLater(
      repo.saveTask(
        'pablo',
        TaskDraft(title: 'Editar', date: server.task.date, duration: 10),
        previous: server.task,
      ),
      throwsA(isA<ApiException>()),
    );
    expect(server.writes, isEmpty);
  });
  test(
    'demo metadata updates preserve completion on the same day and reset it on a new day',
    () async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('pablo', '1234', UserRole.student);
      repo.currentUser!.access.values['stud_access_task_mod'] = true;
      final day = DateTime(2026, 11, 28);
      final task = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Leer',
          date: day,
          duration: 10,
          startHour: '17:00:00',
          description: 'Abrir el libro',
        ),
      );
      // Completar exige cumplir antes el paso: la descripción de la tarea se
      // guarda como un paso único y el servidor no acepta terminarla sin él.
      var hecha = task;
      for (final paso in task.steps) {
        hecha = await repo.markStep('pablo', hecha, paso.id);
      }
      final done = await repo.completeTask('pablo', hecha);
      final same = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Leer y revisar',
          date: day,
          duration: 10,
          startHour: '17:00:00',
        ),
        previous: done,
      );
      expect(same.finished, true);
      expect(same.description, 'Abrir el libro');
      final next = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Leer mañana',
          date: day.add(const Duration(days: 1)),
          duration: 10,
          startHour: '17:00:00',
        ),
        previous: same,
      );
      expect(next.finished, false);
      expect(next.description, 'Abrir el libro');
    },
  );
  for (final role in UserRole.values) {
    test(
      '${role.name}: own photo uses the common multipart upload and read endpoints',
      () async {
        final server = _TaskServer(role);
        final repo = server.repository();
        addTearDown(repo.close);
        await repo.login(role.name, '1234', role);
        await repo.uploadAvatar(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
          'perfil.png',
        );
        expect(server.writes.single.url.path, '/users/me/avatar');
        expect(await repo.avatar(repo.currentUser!), isNotEmpty);
      },
    );
    test(
      'admin sets a ${role.name} photo through the generic role route',
      () async {
        final server = _TaskServer(UserRole.admin);
        final repo = server.repository();
        addTearDown(repo.close);
        await repo.login('admin', '1234', UserRole.admin);
        final account = AppUser(username: 'ana#1', fullName: 'Ana', role: role);
        await repo.uploadAvatarOf(
          account,
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
          'perfil.png',
        );
        expect(server.writes.single.url.pathSegments, [
          'users',
          role.name,
          'ana#1',
          'avatar',
        ]);
        expect(await repo.avatar(account), isNotEmpty);
      },
    );
  }
}
