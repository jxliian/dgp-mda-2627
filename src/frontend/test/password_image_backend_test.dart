import 'dart:convert';

import 'package:autovida/models/domain.dart';
import 'package:autovida/models/student_login_settings.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/screens/login_screen.dart';
import 'package:autovida/screens/student_password_change_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'apoyo/servidor_con_dibujos.dart';

/// Contrato HTTP de e09e390. Los datos se comparten entre clientes para
/// comprobar la lectura desde otra sesión sin depender del almacenamiento local.
class _Api {
  final students = <String, Json>{
    'pablo': {
      ...AccessSettings.defaults,
      'username': 'pablo',
      'full_name': 'Pablo',
      'role': 'student',
      'stud_access_profile_mod': true,
      'stud_access_img_pwd': true,
      'stud_access_npwd_imgs_visible': 7,
    },
    'ana': {
      ...AccessSettings.defaults,
      'username': 'ana',
      'full_name': 'Ana',
      'role': 'student',
      'stud_access_npwd_imgs_visible': 2,
    },
  };
  final requests = <http.Request>[];
  int? updateError;
  int? modeError;
  Json? modeOverride;

  LiveRepository client() => LiveRepository(
    ApiClient('https://autovida.example', client: MockClient(_respond)),
  );

  Json _profile(String name) =>
      students[name] ??
      {'username': name, 'full_name': 'Administrador', 'role': 'admin'};

  http.Response _json(Json data, [int status = 200]) => http.Response(
    jsonEncode({'errorCode': 0, ...data}),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> _respond(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (path.endsWith('/avatar-image')) {
      return http.Response.bytes(imagenDePrueba, 200);
    }
    if (path == '/auth/login-mode') {
      if (modeError != null) return _json({'errorCode': 1000}, modeError!);
      final student = students[request.url.queryParameters['username']];
      return _json(
        modeOverride ??
            {
              'stud_access_img_pwd': student?['stud_access_img_pwd'] ?? false,
              'stud_pwd_len': 4,
              'stud_access_npwd_imgs_visible':
                  student?['stud_access_npwd_imgs_visible'] ?? 10,
            },
      );
    }
    if (path == '/auth/password-images') {
      return _json({
        'images': [
          for (var id = 0; id < 10; id++)
            {
              'pwd_id': id,
              'pwd_active': true,
              'pwd_bin': base64Encode(imagenDePrueba),
            },
        ],
      });
    }
    if (path == '/auth/login') {
      final body = jsonDecode(request.body) as Map;
      return _json({
        'access_token': body['username'],
        'user': _profile(body['username'] as String),
      });
    }
    if (path == '/openapi.json') {
      return _json({
        'paths': {
          '/users/me': {'get': {}},
          '/users': {'get': {}, 'post': {}},
          '/users/{role}/{username}': {'put': {}, 'get': {}},
        },
      });
    }
    final name = request.headers['authorization']?.replaceFirst('Bearer ', '');
    if (path == '/users/me') return _json(_profile(name!));
    if (path == '/users' && request.method == 'GET') {
      return _json({'users': students.values.toList()});
    }
    if (path == '/users' && request.method == 'POST') {
      final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
      students[body['username'] as String] = {
        ...AccessSettings.defaults,
        ...body,
      };
      return _json({'username': body['username'], 'role': body['role']});
    }
    if (path.startsWith('/users/student/') && request.method == 'PUT') {
      if (updateError != null) {
        return _json({
          'errorCode': 1000,
          'details': 'No se pudo guardar',
        }, updateError!);
      }
      final target = Uri.decodeComponent(request.url.pathSegments.last);
      if (name != 'admin' &&
          (name != target ||
              students[target]!['stud_access_profile_mod'] != true)) {
        return _json({'errorCode': 1000, 'details': 'Ajustes protegidos'}, 403);
      }
      students[target]!.addAll(
        Map<String, dynamic>.from(jsonDecode(request.body) as Map),
      );
      return _json({'username': target, 'role': 'student'});
    }
    throw StateError('Petición inesperada: ${request.method} $path');
  }
}

Future<void> _open(WidgetTester tester, AppState state, Widget page) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox.shrink());
  state.dispose();
}

Finder get _countField => find.byKey(const ValueKey('password-image-count'));
List<http.Request> _updates(_Api server) =>
    server.requests.where((r) => r.method == 'PUT').toList();

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'autovida.password_images/["https://autovida.example/","pablo"]': 1,
    }),
  );

  test('el modo público lee la cantidad de cada alumno sin token', () async {
    final server = _Api();
    final repo = server.client();
    repo.api.token = 'no-debe-enviarse';
    final pablo = await repo.studentLoginSettings('pablo');
    final ana = await repo.studentLoginSettings('ana');
    expect(pablo.imagePassword, true);
    expect(pablo.visibleImages, 7);
    expect(ana.visibleImages, 2);
    expect(server.requests, hasLength(2));
    for (final request in server.requests) {
      expect(request.url.path, '/auth/login-mode');
      expect(request.url.queryParameters['role'], 'student');
      expect(request.headers.containsKey('authorization'), false);
    }
    repo.close();
  });

  test(
    'guardar el campo entero se conserva en otro cliente y otro perfil',
    () async {
      final server = _Api();
      final admin = server.client();
      await admin.login('admin', '1234', UserRole.admin);
      final student = (await admin.users()).firstWhere(
        (s) => s.username == 'pablo',
      );
      expect(student.access.number('npwd_imgs_visible'), 7);
      await admin.saveUser({
        'stud_access_npwd_imgs_visible': 3,
      }, previous: student);
      expect(jsonDecode(_updates(server).single.body), {
        'stud_access_npwd_imgs_visible': 3,
      });
      final device = server.client();
      expect((await device.studentLoginSettings('pablo')).visibleImages, 3);
      expect(
        (await device.login(
          'pablo',
          '1234',
          UserRole.student,
        )).access.number('npwd_imgs_visible'),
        3,
      );
      expect((await device.studentLoginSettings('ana')).visibleImages, 2);
      admin.close();
      device.close();
    },
  );

  test('el alta incluye el valor del perfil y diez por defecto', () async {
    final server = _Api();
    final repo = server.client();
    await repo.login('admin', '1234', UserRole.admin);
    for (final count in [10, 5]) {
      final user = AppUser(
        username: 'nuevo$count',
        fullName: 'Alumno Nuevo',
        role: UserRole.student,
        access: count == 10
            ? null
            : AccessSettings({'stud_access_npwd_imgs_visible': count}),
      );
      await repo.saveUser({...user.toJson(), 'password': '1234'});
      final body = jsonDecode(server.requests.last.body) as Map;
      expect(body['stud_access_npwd_imgs_visible'], count);
      expect(body['stud_access_npwd_imgs_visible'], isA<int>());
    }
    repo.close();
  });

  test(
    'un servidor antiguo usa diez; un campo inválido no se acepta',
    () async {
      expect(
        StudentLoginSettings.fromJson({
          'stud_access_img_pwd': true,
        }).visibleImages,
        10,
      );
      final server = _Api();
      final repo = server.client();
      for (final value in [null, 0, 11, '3', 3.5, true]) {
        server.modeOverride = {
          'stud_access_img_pwd': true,
          'stud_access_npwd_imgs_visible': value,
        };
        await expectLater(
          repo.studentLoginSettings('pablo'),
          throwsA(isA<FormatException>()),
        );
      }
      server.modeError = 503;
      await expectLater(
        repo.studentLoginSettings('pablo'),
        throwsA(isA<ApiException>()),
      );
      repo.close();
    },
  );

  testWidgets('el formulario carga el perfil y guarda un PUT parcial', (
    tester,
  ) async {
    final server = _Api();
    final repo = server.client();
    await repo.login('pablo', '1234', UserRole.student);
    final state = AppState(repository: repo);
    await _open(tester, state, AccessSettingsScreen(user: state.user!));
    expect(tester.widget<TextFormField>(_countField).controller!.text, '7');
    await tester.enterText(_countField, '3');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(jsonDecode(_updates(server).single.body), {
      'stud_access_npwd_imgs_visible': 3,
    });
    expect(state.access.number('npwd_imgs_visible'), 3);
    expect((await repo.studentLoginSettings('pablo')).visibleImages, 3);
    expect(state.confirmation, 'Ajustes guardados');
    expect(tester.takeException(), isNull);
    await _close(tester, state);
  });

  for (final status in [403, 422, 500]) {
    testWidgets('un error $status conserva el borrador sin simular guardado', (
      tester,
    ) async {
      final server = _Api()..updateError = status;
      final repo = server.client();
      await repo.login('pablo', '1234', UserRole.student);
      final state = AppState(repository: repo);
      await _open(tester, state, AccessSettingsScreen(user: state.user!));
      await tester.enterText(_countField, '3');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(_countField).controller!.text, '3');
      expect(state.access.number('npwd_imgs_visible'), 7);
      expect(server.students['pablo']!['stud_access_npwd_imgs_visible'], 7);
      expect(state.confirmation, isNull);
      expect(_updates(server), hasLength(1));
      server.updateError = null;
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(state.access.number('npwd_imgs_visible'), 3);
      expect(_updates(server), hasLength(2));
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    });
  }

  testWidgets(
    'el login usa una lectura del servidor e ignora la preferencia local antigua',
    (tester) async {
      final server = _Api();
      final repo = server.client();
      final state = AppState(repository: repo);
      await _open(
        tester,
        state,
        LoginScreen(
          student: AppUser(
            username: 'pablo',
            fullName: 'Pablo',
            role: UserRole.student,
            access: AccessSettings({'stud_access_npwd_imgs_visible': 2}),
          ),
        ),
      );
      for (var id = 0; id < 10; id++) {
        expect(
          find.byKey(ValueKey('password-image-$id')),
          id < 7 ? findsOneWidget : findsNothing,
        );
      }
      expect(
        server.requests.where((r) => r.url.path == '/auth/login-mode'),
        hasLength(1),
      );
      expect(_updates(server), isEmpty);
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  testWidgets(
    'la nueva contraseña usa la cantidad del alumno y el borrador actualizado',
    (tester) async {
      final server = _Api();
      final repo = server.client();
      await repo.login('admin', '1234', UserRole.admin);
      final state = AppState(repository: repo);
      final student = AppUser.fromJson(server.students['pablo']!);
      await _open(
        tester,
        state,
        StudentPasswordChangeScreen(
          student: student,
          imageMode: true,
          imagesPerPage: 3,
        ),
      );
      for (var id = 0; id < 10; id++) {
        expect(
          find.byKey(ValueKey('password-image-$id')),
          id < 3 ? findsOneWidget : findsNothing,
        );
      }
      expect(_updates(server), isEmpty);
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );
}
