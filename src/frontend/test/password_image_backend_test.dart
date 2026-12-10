import 'dart:convert';

import 'package:autovida/models/domain.dart';
import 'package:autovida/models/student_login_settings.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/screens/access_editor.dart';
import 'package:autovida/screens/login_screen.dart';
import 'package:autovida/screens/user_editor_screen.dart';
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
  final inactiveImages = <int>{};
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
              'stud_pwd_len': student?['stud_pwd_len'] ?? 4,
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
              'pwd_active': !inactiveImages.contains(id),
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
      final changes = Map<String, dynamic>.from(
        jsonDecode(request.body) as Map,
      );
      students[target]!.addAll(changes);
      if (changes['password'] != null) {
        students[target]!['stud_pwd_len'] =
            (changes['password'] as String).length;
      }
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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _configure(
  WidgetTester tester, {
  String password = '021',
  int count = 3,
}) async {
  await _tap(tester, find.text('Actualizar contraseña'));
  await tester.enterText(_countField, '$count');
  await _tap(tester, find.text('Elegir contraseña'));
  for (var repetition = 0; repetition < 2; repetition++) {
    for (final digit in password.split('')) {
      await _tap(tester, find.byKey(ValueKey('password-image-$digit')));
    }
    await _tap(
      tester,
      find.text(repetition == 0 ? 'Continuar' : 'Confirmar contraseña'),
    );
  }
}

Future<(AppState, AppUser)> _admin(_Api server) async {
  final repo = server.client();
  await repo.login('admin', '1234', UserRole.admin);
  return (
    AppState(repository: repo),
    (await repo.users()).firstWhere((s) => s.username == 'pablo'),
  );
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'autovida.password_images/["https://autovida.example/","pablo"]': 1,
    }),
  );

  test('modo público: cantidad y longitud antes de entrar sin token', () async {
    final server = _Api();
    final repo = server.client();
    repo.api.token = 'no-debe-enviarse';
    final mode = await repo.studentLoginSettings('pablo');
    expect(mode.visibleImages, 7);
    expect(mode.passwordLength, 4);
    expect(server.requests, hasLength(1));
    expect(server.requests.single.headers.containsKey('authorization'), false);
    repo.close();
  });

  test(
    'guarda cantidad y contraseña juntas y otro dispositivo lee ambas',
    () async {
      final server = _Api();
      final (state, student) = await _admin(server);
      await state.repository.saveUser({
        'stud_access_npwd_imgs_visible': 3,
        'password': '021',
      }, previous: student);
      expect(jsonDecode(_updates(server).single.body), {
        'stud_access_npwd_imgs_visible': 3,
        'password': '021',
      });
      final other = server.client();
      final mode = await other.studentLoginSettings('pablo');
      expect(mode.visibleImages, 3);
      expect(mode.passwordLength, 3);
      expect((await other.studentLoginSettings('ana')).visibleImages, 2);
      other.close();
      state.dispose();
    },
  );

  test('no envía una reducción que pueda dejar fuera la contraseña', () async {
    final server = _Api();
    final (state, student) = await _admin(server);
    for (final body in [
      {'stud_access_npwd_imgs_visible': 3},
      {'stud_access_npwd_imgs_visible': 3, 'password': '1234'},
    ]) {
      await expectLater(
        state.repository.saveUser(body, previous: student),
        throwsA(isA<ApiException>()),
      );
    }
    expect(_updates(server), isEmpty);
    state.dispose();
  });

  test('cantidad y longitud inválidas del servidor se rechazan', () async {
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
    for (final value in [null, 0, 5, '2', 2.5, true]) {
      server.modeOverride = {
        'stud_access_img_pwd': true,
        'stud_pwd_len': value,
      };
      await expectLater(
        repo.studentLoginSettings('pablo'),
        throwsA(isA<FormatException>()),
      );
    }
    expect(
      StudentLoginSettings.fromJson({
        'stud_access_img_pwd': true,
      }).visibleImages,
      10,
    );
    repo.close();
  });

  testWidgets(
    'primero pide cantidad y confirma usando solo esos tres animales',
    (tester) async {
      final server = _Api();
      final (state, student) = await _admin(server);
      await _open(tester, state, AccessSettingsScreen(user: student));
      await _tap(tester, find.text('Actualizar contraseña'));
      expect(_countField, findsOneWidget);
      expect(find.byKey(const ValueKey('password-image-0')), findsNothing);
      await tester.enterText(_countField, '3');
      await _tap(tester, find.text('Elegir contraseña'));
      for (var id = 0; id < 10; id++) {
        expect(
          find.byKey(ValueKey('password-image-$id')),
          id < 3 ? findsOneWidget : findsNothing,
        );
      }
      expect(find.byTooltip('Más pictogramas'), findsNothing);
      expect(_updates(server), isEmpty);
      for (var repetition = 0; repetition < 2; repetition++) {
        for (final digit in ['0', '2', '1']) {
          await _tap(tester, find.byKey(ValueKey('password-image-$digit')));
        }
        await _tap(
          tester,
          find.text(repetition == 0 ? 'Continuar' : 'Confirmar contraseña'),
        );
      }
      expect(find.text('Símbolos disponibles: 3'), findsOneWidget);
      expect(_updates(server), isEmpty);
      await _tap(tester, find.text('Guardar'));
      expect(jsonDecode(_updates(server).single.body), {
        'stud_access_npwd_imgs_visible': 3,
        'password': '021',
      });
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  for (final status in [403, 422, 500]) {
    testWidgets(
      'error $status conserva cantidad y contraseña para reintentar',
      (tester) async {
        final server = _Api()..updateError = status;
        final (state, student) = await _admin(server);
        await _open(tester, state, AccessSettingsScreen(user: student));
        await _configure(tester);
        await _tap(tester, find.text('Guardar'));
        expect(find.text('Símbolos disponibles: 3'), findsOneWidget);
        expect(server.students['pablo']!['stud_access_npwd_imgs_visible'], 7);
        expect(state.confirmation, isNull);
        server.updateError = null;
        await _tap(tester, find.text('Guardar'));
        expect(server.students['pablo']!['stud_access_npwd_imgs_visible'], 3);
        expect(_updates(server), hasLength(2));
        expect(tester.takeException(), isNull);
        await _close(tester, state);
      },
    );
  }

  testWidgets('cancelar la configuración no cambia el conjunto ni escribe', (
    tester,
  ) async {
    final server = _Api();
    final (state, student) = await _admin(server);
    await _open(tester, state, AccessSettingsScreen(user: student));
    await _tap(tester, find.text('Actualizar contraseña'));
    await tester.enterText(_countField, '3');
    await _tap(tester, find.text('Elegir contraseña'));
    await _tap(tester, find.byKey(const ValueKey('password-image-0')));
    await _tap(tester, find.byTooltip('Volver'));
    expect(find.text('Símbolos disponibles: 7'), findsOneWidget);
    expect(_updates(server), isEmpty);
    await _close(tester, state);
  });

  testWidgets(
    'activar imágenes exige crear la contraseña con cantidad y la guarda junta',
    (tester) async {
      final server = _Api();
      server.students['pablo']!['stud_access_img_pwd'] = false;
      final (state, student) = await _admin(server);
      await _open(
        tester,
        state,
        AccessSettingsScreen(
          user: student,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      await _tap(tester, find.text('Acceso con contraseña de imágenes'));
      await _tap(tester, find.text('Guardar'));
      expect(find.text('Actualiza la contraseña'), findsOneWidget);
      expect(_updates(server), isEmpty);
      await _tap(tester, find.text('Volver a ajustes'));
      await _configure(tester, password: '02');
      await _tap(tester, find.text('Guardar'));
      expect(jsonDecode(_updates(server).single.body), {
        'stud_access_img_pwd': true,
        'stud_access_npwd_imgs_visible': 3,
        'password': '02',
      });
      await _close(tester, state);
    },
  );

  for (final imageMode in [true, false]) {
    testWidgets('login de tres símbolos fijos; imágenes: $imageMode', (
      tester,
    ) async {
      final server = _Api();
      server.students['pablo']!.addAll({
        'stud_access_npwd_imgs_visible': 3,
        'stud_pwd_len': 2,
        'stud_access_img_pwd': imageMode,
      });
      final state = AppState(repository: server.client());
      await _open(
        tester,
        state,
        LoginScreen(
          student: AppUser(
            username: 'pablo',
            fullName: 'Pablo',
            role: UserRole.student,
          ),
        ),
      );
      for (var id = 0; id < 10; id++) {
        expect(
          imageMode
              ? find.byKey(ValueKey('password-image-$id'))
              : find.bySemanticsLabel('Dígito $id'),
          id < 3 ? findsOneWidget : findsNothing,
        );
      }
      expect(find.byTooltip('Más pictogramas'), findsNothing);
      for (final digit in [0, 2]) {
        await _tap(
          tester,
          imageMode
              ? find.byKey(ValueKey('password-image-$digit'))
              : find.bySemanticsLabel('Dígito $digit'),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsNothing);
      final login = server.requests.singleWhere(
        (r) => r.url.path == '/auth/login',
      );
      expect((jsonDecode(login.body) as Map)['password'], '02');
      expect(state.user?.username, 'pablo');
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    });
  }
  testWidgets(
    'cantidades inválidas, confirmación distinta y cambio de cantidad no escriben',
    (tester) async {
      final server = _Api();
      final (state, student) = await _admin(server);
      await _open(tester, state, AccessSettingsScreen(user: student));
      await _tap(tester, find.text('Actualizar contraseña'));
      for (final value in ['', '0', '-1', '11', '3.5']) {
        await tester.enterText(_countField, value);
        await _tap(tester, find.text('Elegir contraseña'));
        expect(_countField, findsOneWidget);
        expect(find.byKey(const ValueKey('password-image-0')), findsNothing);
        expect(_updates(server), isEmpty);
      }
      await tester.enterText(_countField, '3');
      await _tap(tester, find.text('Elegir contraseña'));
      await _tap(tester, find.byKey(const ValueKey('password-image-0')));
      await _tap(tester, find.text('Continuar'));
      await _tap(tester, find.byKey(const ValueKey('password-image-2')));
      await _tap(tester, find.text('Confirmar contraseña'));
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      await _tap(tester, find.text('Volver'));
      await _tap(tester, find.text('Cambiar cantidad'));
      await tester.enterText(_countField, '1');
      await _tap(tester, find.text('Elegir contraseña'));
      expect(find.byKey(const ValueKey('password-image-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('password-image-1')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Continuar'),
            )
            .onPressed,
        isNull,
      );
      expect(_updates(server), isEmpty);
      await _close(tester, state);
    },
  );

  testWidgets(
    'el alta pide cantidad y rechaza una contraseña numérica fuera del conjunto',
    (tester) async {
      final server = _Api();
      final (state, _) = await _admin(server);
      await _open(tester, state, const UserEditorScreen());
      Future<void> enter(String label, String value) async {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await enter('Nombre de usuario *', 'nuevo');
      await enter('Nombre *', 'Alumno Nuevo');
      await tester.enterText(_countField, '3');
      await enter('Contraseña *', '1234');
      await enter('Confirmar contraseña', '1234');
      await _tap(tester, find.text('Guardar usuario'));
      expect(
        server.requests.where(
          (r) => r.method == 'POST' && r.url.path == '/users',
        ),
        isEmpty,
      );
      expect(
        find.textContaining('Usa solo los símbolos disponibles'),
        findsOneWidget,
      );
      await enter('Contraseña *', '020');
      await enter('Confirmar contraseña', '020');
      await _tap(tester, find.text('Guardar usuario'));
      final request = server.requests.singleWhere(
        (r) => r.method == 'POST' && r.url.path == '/users',
      );
      final body = jsonDecode(request.body) as Map;
      expect(body['stud_access_npwd_imgs_visible'], 3);
      expect(body['password'], '020');
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );

  testWidgets(
    'editar una cuenta no permite reducir la cantidad sin cambiar su contraseña',
    (tester) async {
      final server = _Api();
      server.students['pablo']!['stud_access_img_pwd'] = false;
      final (state, student) = await _admin(server);
      await _open(tester, state, UserEditorScreen(user: student));
      await tester.enterText(_countField, '3');
      await _tap(tester, find.text('Guardar usuario'));
      expect(_updates(server), isEmpty);
      expect(
        find.textContaining('crea y confirma una contraseña nueva'),
        findsOneWidget,
      );
      await _close(tester, state);
    },
  );
  testWidgets('no sustituye un animal inactivo por otro fuera del conjunto', (
    tester,
  ) async {
    final server = _Api()..inactiveImages.add(1);
    server.students['pablo']!['stud_access_npwd_imgs_visible'] = 3;
    final state = AppState(repository: server.client());
    await _open(
      tester,
      state,
      LoginScreen(
        student: AppUser(
          username: 'pablo',
          fullName: 'Pablo',
          role: UserRole.student,
        ),
      ),
    );
    expect(
      find.textContaining('Faltan pictogramas del conjunto de acceso'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('password-image-3')), findsNothing);
    expect(find.byKey(const ValueKey('password-image-0')), findsNothing);
    expect(_updates(server), isEmpty);
    await _close(tester, state);
  });
  testWidgets(
    'el acceso escrito consulta la longitud y acepta una contraseña de un símbolo',
    (tester) async {
      final server = _Api();
      server.students['pablo']!.addAll({
        'stud_access_npwd_imgs_visible': 3,
        'stud_pwd_len': 1,
        'stud_access_img_pwd': false,
      });
      final state = AppState(repository: server.client());
      await _open(tester, state, const LoginScreen(roles: [UserRole.student]));
      final username = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Usuario',
      );
      await tester.enterText(username, 'pablo');
      await _tap(tester, find.bySemanticsLabel('Dígito 0'));
      await _tap(tester, find.text('Iniciar sesión'));
      final login = server.requests.singleWhere(
        (r) => r.url.path == '/auth/login',
      );
      expect((jsonDecode(login.body) as Map)['password'], '0');
      expect(state.user?.username, 'pablo');
      expect(tester.takeException(), isNull);
      await _close(tester, state);
    },
  );
}
