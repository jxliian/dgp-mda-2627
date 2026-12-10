import 'dart:convert';

import 'package:autovida/models/domain.dart';
import 'package:autovida/models/student_login_settings.dart';
import 'package:autovida/models/validation.dart';
import 'package:autovida/screens/access_editor.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/screens/login_screen.dart';
import 'package:autovida/screens/student_password_change_screen.dart';
import 'package:autovida/screens/user_editor_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/widgets/student_password_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'apoyo/servidor_con_dibujos.dart';

/// Servidor HTTP simulado con estado real de contraseñas y `stud_pwd_len`
/// para comprobar de extremo a extremo SCRUM-736.
class _PasswordApi {
  final Map<String, Json> users = {
    'admin': {
      'username': 'admin',
      'full_name': 'Administración',
      'role': 'admin',
    },
    'lucia': {
      'username': 'lucia',
      'full_name': 'Lucía Martín',
      'role': 'staff',
    },
    'familia': {
      'username': 'familia',
      'full_name': 'Elena García',
      'role': 'parent',
    },
    'pablo': {
      ...AccessSettings.defaults,
      'username': 'pablo',
      'full_name': 'Pablo García',
      'role': 'student',
    },
    'ana': {
      ...AccessSettings.defaults,
      'username': 'ana',
      'full_name': 'Ana López',
      'role': 'student',
      'stud_access_img_pwd': true,
    },
  };

  final Map<String, String> passwords = {
    'admin': '1234',
    'lucia': '1234',
    'familia': '1234',
    'pablo': '1234',
    'ana': '1234',
  };

  final Map<String, int> passwordLengths = {'pablo': 4, 'ana': 4};

  final List<http.Request> requests = [];

  LiveRepository client() => LiveRepository(
    ApiClient('https://autovida.example', client: MockClient(_respond)),
  );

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
    if (path == '/openapi.json') {
      return _json({
        'paths': {
          '/users/me': {'get': {}},
          '/users': {'get': {}, 'post': {}},
          '/users/{role}/{username}': {'put': {}, 'get': {}},
        },
      });
    }
    if (path == '/auth/login-mode') {
      final username = request.url.queryParameters['username'];
      final student = users[username];
      return _json({
        'stud_access_img_pwd': student?['stud_access_img_pwd'] ?? false,
        'stud_pwd_len': passwordLengths[username] ?? 4,
        'stud_access_npwd_imgs_visible':
            student?['stud_access_npwd_imgs_visible'] ?? 10,
      });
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
      final username = body['username'] as String;
      final password = body['password'] as String;
      final role = body['role'] as String;
      final user = users[username];
      if (user == null ||
          user['role'] != role ||
          passwords[username] != password) {
        return _json({
          'errorCode': 1001,
          'details': 'Credenciales incorrectas',
        }, 401);
      }
      return _json({'access_token': username, 'user': user});
    }
    final actor = request.headers['authorization']?.replaceFirst('Bearer ', '');
    if (path == '/users/me') {
      return _json(users[actor]!);
    }
    if (path == '/users' && request.method == 'GET') {
      return _json({'users': users.values.toList()});
    }
    if (path == '/users' && request.method == 'POST') {
      if (actor != 'admin') return _json({'errorCode': 1003}, 403);
      final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
      final username = body['username'] as String;
      final password = body.remove('password') as String;
      if (body['role'] == 'student') {
        if (password.isEmpty ||
            password.length > 4 ||
            !RegExp(r'^[0-9]+$').hasMatch(password)) {
          return _json({'errorCode': 1000}, 422);
        }
        passwordLengths[username] = password.length;
      }
      passwords[username] = password;
      users[username] = {
        if (body['role'] == 'student') ...AccessSettings.defaults,
        ...body,
      };
      return _json({'username': username, 'role': body['role']});
    }
    if (path.startsWith('/users/student/') && request.method == 'PUT') {
      final target = Uri.decodeComponent(request.url.pathSegments.last);
      final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
      if (body.containsKey('password')) {
        if (actor != 'admin') {
          return _json({'errorCode': 1003, 'details': 'Solo admin'}, 403);
        }
        final password = body.remove('password') as String;
        if (password.isEmpty ||
            password.length > 4 ||
            !RegExp(r'^[0-9]+$').hasMatch(password)) {
          return _json({'errorCode': 1000}, 422);
        }
        passwords[target] = password;
        passwordLengths[target] = password.length;
      }
      users[target]!.addAll(body);
      return _json({'username': target, 'role': 'student'});
    }
    if (path.startsWith('/classes')) {
      return _json({'classes': const []});
    }
    throw StateError('Petición inesperada: ${request.method} $path');
  }
}

Future<void> _open(WidgetTester tester, AppState state, Widget page) async {
  tester.view.physicalSize = const Size(1280, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => page),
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
}

Future<void> _close(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox.shrink());
  state.dispose();
}

Future<void> _enterField(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

Future<void> _tapNumericDigits(WidgetTester tester, String digits) async {
  for (final digit in digits.split('')) {
    final button = find.widgetWithText(OutlinedButton, digit);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }
}

Future<void> _tapImages(WidgetTester tester, List<int> ids) async {
  for (final id in ids) {
    final button = find.byKey(ValueKey('password-image-$id'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('validación y StudentLoginSettings aceptan longitudes de 1 a 4', () {
    for (final valid in ['0', '12', '707', '1234']) {
      expect(studentNumericPasswordError(valid), isNull);
      expect(studentPasswordError(valid), isNull);
    }
    expect(studentNumericPasswordError(''), isNotNull);
    expect(studentNumericPasswordError(null), isNotNull);
    expect(studentNumericPasswordError('12345'), isNotNull);
    expect(studentPasswordError('12345'), isNotNull);
    expect(studentNumericPasswordError('12a'), isNotNull);

    expect(
      StudentLoginSettings.fromJson({
        'stud_access_img_pwd': false,
      }).passwordLength,
      4,
    );
    for (final len in [1, 2, 3, 4]) {
      final parsed = StudentLoginSettings.fromJson({
        'stud_access_img_pwd': true,
        'stud_pwd_len': len,
      });
      expect(parsed.passwordLength, len);
    }
    for (final bad in [null, 0, 5, '2', 2.5, true]) {
      expect(
        () => StudentLoginSettings.fromJson({
          'stud_access_img_pwd': false,
          'stud_pwd_len': bad,
        }),
        throwsFormatException,
      );
    }
  });

  for (final pwd in ['7', '42', '109', '9876']) {
    testWidgets(
      'el administrador puede crear un alumno con contraseña de ${pwd.length} símbolo(s)',
      (tester) async {
        final server = _PasswordApi();
        final repo = server.client();
        await repo.login('admin', '1234', UserRole.admin);
        final state = AppState(repository: repo);

        await _open(tester, state, const UserEditorScreen());
        await _enterField(tester, 'Nombre de usuario *', 'alumno${pwd.length}');
        await _enterField(tester, 'Nombre *', 'Alumno');
        await _enterField(tester, 'Contraseña *', pwd);
        await _enterField(tester, 'Confirmar contraseña', pwd);
        await tester.ensureVisible(find.text('Guardar usuario'));
        await tester.tap(find.text('Guardar usuario'));
        await tester.pumpAndSettle();

        final post = server.requests.singleWhere(
          (r) => r.method == 'POST' && r.url.path == '/users',
        );
        expect((jsonDecode(post.body) as Map)['password'], pwd);
        expect(server.passwordLengths['alumno${pwd.length}'], pwd.length);
        final settings = await repo.studentLoginSettings('alumno${pwd.length}');
        expect(settings.passwordLength, pwd.length);
        await _close(tester, state);
      },
    );
  }

  testWidgets(
    'no se puede guardar contraseña vacía al crear ni mayor de 4 símbolos, y conserva la actual',
    (tester) async {
      final server = _PasswordApi();
      final repo = server.client();
      await repo.login('admin', '1234', UserRole.admin);
      final state = AppState(repository: repo);

      // Vacía al crear un alumno.
      await _open(tester, state, const UserEditorScreen());
      await _enterField(tester, 'Nombre de usuario *', 'vacio');
      await _enterField(tester, 'Nombre *', 'Alumno');
      await tester.ensureVisible(find.text('Guardar usuario'));
      await tester.tap(find.text('Guardar usuario'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe la contraseña.'), findsOneWidget);
      expect(
        server.requests.where(
          (r) => r.method == 'POST' && r.url.path == '/users',
        ),
        isEmpty,
      );

      // Más de 4 dígitos al editar a pablo.
      final pablo = AppUser.fromJson(server.users['pablo']!);
      await _open(tester, state, UserEditorScreen(user: pablo));
      await _enterField(tester, 'Nueva contraseña (opcional)', '12345');
      await _enterField(tester, 'Confirmar contraseña', '12345');
      await tester.ensureVisible(find.text('Guardar usuario'));
      await tester.tap(find.text('Guardar usuario'));
      await tester.pumpAndSettle();
      expect(
        find.text('La contraseña debe tener entre 1 y 4 dígitos.'),
        findsOneWidget,
      );
      expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);
      expect(server.passwords['pablo'], '1234');
      expect(server.passwordLengths['pablo'], 4);
      await _close(tester, state);
    },
  );

  testWidgets(
    'cambiar otros ajustes del alumno no modifica ni su contraseña ni su longitud',
    (tester) async {
      final server = _PasswordApi();
      final repo = server.client();
      await repo.login('admin', '1234', UserRole.admin);
      final state = AppState(repository: repo);
      final pablo = AppUser.fromJson(server.users['pablo']!);

      // Cambio de nombre en UserEditorScreen dejando la contraseña vacía.
      await _open(tester, state, UserEditorScreen(user: pablo));
      await _enterField(tester, 'Nombre *', 'Pablo Nuevo');
      await tester.ensureVisible(find.text('Guardar usuario'));
      await tester.tap(find.text('Guardar usuario'));
      await tester.pumpAndSettle();

      final userPut = server.requests.lastWhere((r) => r.method == 'PUT');
      expect((jsonDecode(userPut.body) as Map).containsKey('password'), false);
      expect(server.passwords['pablo'], '1234');
      expect(server.passwordLengths['pablo'], 4);

      // Cambio de ajuste de accesibilidad sin tocar la contraseña.
      await _open(
        tester,
        state,
        AccessSettingsScreen(
          user: pablo,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      await tester.tap(find.text('Puede crear y borrar tareas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final accessPut = server.requests.lastWhere((r) => r.method == 'PUT');
      expect(jsonDecode(accessPut.body), {'stud_access_task_mod': true});
      expect(server.passwords['pablo'], '1234');
      expect(server.passwordLengths['pablo'], 4);
      await _close(tester, state);
    },
  );

  testWidgets(
    'el administrador adapta la longitud de contraseña numérica y la anterior deja de funcionar sin afectar a otros alumnos',
    (tester) async {
      final server = _PasswordApi();
      final adminRepo = server.client();
      await adminRepo.login('admin', '1234', UserRole.admin);
      final adminState = AppState(repository: adminRepo);
      final pablo = AppUser.fromJson(server.users['pablo']!);

      // Cambia la contraseña numérica de Pablo (4 -> 2 dígitos) desde Accesibilidad.
      await _open(
        tester,
        adminState,
        AccessSettingsScreen(
          user: pablo,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pumpAndSettle();
      // El conjunto disponible se configura antes de elegir la longitud de la secuencia.
      await tester.tap(find.text('Elegir contraseña'));
      await tester.pumpAndSettle();
      await _tapNumericDigits(tester, '42');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await _tapNumericDigits(tester, '42');
      await tester.tap(find.text('Confirmar contraseña'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(server.passwords['pablo'], '42');
      expect(server.passwordLengths['pablo'], 2);
      expect(server.passwords['ana'], '1234');
      expect(server.passwordLengths['ana'], 4);
      await _close(tester, adminState);

      // El login de Pablo muestra 2 casillas, rechaza una contraseña vieja/errónea y entra con 42.
      final loginState = AppState(repository: server.client());
      await _open(tester, loginState, LoginScreen(student: pablo));
      final pad = tester.widget<StudentNumericPasswordPad>(
        find.byType(StudentNumericPasswordPad),
      );
      expect(pad.maxLength, 2);

      // Al completar los 2 dígitos intenta acceder automáticamente.
      await _tapNumericDigits(tester, '12');
      await tester.pumpAndSettle();
      expect(loginState.user, isNull);
      expect(pad.password.text, isEmpty);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // La contraseña anterior ya no funciona tampoco contra el backend.
      await expectLater(
        server.client().login('pablo', '1234', UserRole.student),
        throwsA(isA<ApiException>()),
      );

      // Con la nueva contraseña de 2 dígitos entra.
      await _tapNumericDigits(tester, '42');
      await tester.pumpAndSettle();
      expect(loginState.user?.username, 'pablo');
      await _close(tester, loginState);

      // Ana conserva su contraseña de 4 símbolos sin verse afectada.
      final anaLogin = AppState(repository: server.client());
      await _open(
        tester,
        anaLogin,
        LoginScreen(student: AppUser.fromJson(server.users['ana']!)),
      );
      expect(
        tester
            .widget<StudentImagePasswordPad>(
              find.byType(StudentImagePasswordPad),
            )
            .maxLength,
        4,
      );
      await _tapImages(tester, [1, 2, 3, 4]);
      await tester.pumpAndSettle();
      expect(anaLogin.user?.username, 'ana');
      await _close(tester, anaLogin);
    },
  );

  testWidgets(
    'el administrador adapta la longitud de contraseña de imágenes (4 -> 1 y 3) y el alumno entra con ella',
    (tester) async {
      final server = _PasswordApi();
      final adminRepo = server.client();
      await adminRepo.login('admin', '1234', UserRole.admin);
      final adminState = AppState(repository: adminRepo);
      final ana = AppUser.fromJson(server.users['ana']!);

      // Ana ya usa imágenes: admin cambia su longitud a 1 símbolo sin cambiar de modo.
      await _open(
        tester,
        adminState,
        AccessSettingsScreen(
          user: ana,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pumpAndSettle();
      // El conjunto disponible se configura antes de elegir la longitud de la secuencia.
      await tester.tap(find.text('Elegir contraseña'));
      await tester.pumpAndSettle();
      await _tapImages(tester, [6]);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await _tapImages(tester, [6]);
      await tester.tap(find.text('Confirmar contraseña'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(server.passwords['ana'], '6');
      expect(server.passwordLengths['ana'], 1);
      await _close(tester, adminState);

      // Login de Ana con 1 imagen.
      final anaState = AppState(repository: server.client());
      await _open(tester, anaState, LoginScreen(student: ana));
      expect(
        tester
            .widget<StudentImagePasswordPad>(
              find.byType(StudentImagePasswordPad),
            )
            .maxLength,
        1,
      );
      expect(
        find.bySemanticsLabel('0 imágenes seleccionadas; máximo 1'),
        findsOneWidget,
      );
      await _tapImages(tester, [6]);
      await tester.pumpAndSettle();
      expect(anaState.user?.username, 'ana');
      await _close(tester, anaState);

      // Admin cambia a 3 imágenes (con repetición) y Ana entra con 3.
      final adminRepo2 = server.client();
      await adminRepo2.login('admin', '1234', UserRole.admin);
      final adminState2 = AppState(repository: adminRepo2);
      await _open(
        tester,
        adminState2,
        AccessSettingsScreen(
          user: ana,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pumpAndSettle();
      // El conjunto disponible se configura antes de elegir la longitud de la secuencia.
      await tester.tap(find.text('Elegir contraseña'));
      await tester.pumpAndSettle();
      await _tapImages(tester, [2, 2, 9]);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await _tapImages(tester, [2, 2, 9]);
      await tester.tap(find.text('Confirmar contraseña'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(server.passwords['ana'], '229');
      expect(server.passwordLengths['ana'], 3);
      await _close(tester, adminState2);

      final anaState2 = AppState(repository: server.client());
      await _open(tester, anaState2, LoginScreen(student: ana));
      expect(
        tester
            .widget<StudentImagePasswordPad>(
              find.byType(StudentImagePasswordPad),
            )
            .maxLength,
        3,
      );
      await _tapImages(tester, [2, 2, 9]);
      await tester.pumpAndSettle();
      expect(anaState2.user?.username, 'ana');
      await _close(tester, anaState2);
    },
  );

  for (final role in [UserRole.student, UserRole.staff, UserRole.parent]) {
    testWidgets('${role.name}: no puede cambiar la contraseña ni su longitud', (
      tester,
    ) async {
      final server = _PasswordApi();
      final repo = server.client();
      final username = role == UserRole.student
          ? 'pablo'
          : role == UserRole.staff
          ? 'lucia'
          : 'familia';
      await repo.login(username, '1234', role);
      final state = AppState(repository: repo);
      final pablo = AppUser.fromJson(server.users['pablo']!);

      await _open(
        tester,
        state,
        AccessSettingsScreen(
          user: pablo,
          section: AccessSettingsSection.actions,
          permissions: true,
        ),
      );
      expect(find.text('Actualizar contraseña'), findsNothing);
      expect(
        find.text('Esta categoría solo está disponible para administración.'),
        findsOneWidget,
      );

      await _open(
        tester,
        state,
        StudentPasswordChangeScreen(student: pablo, imageMode: false),
      );
      expect(find.byType(StudentNumericPasswordPad), findsNothing);
      expect(
        find.text(
          'Solo administración puede cambiar la contraseña de un alumno.',
        ),
        findsOneWidget,
      );
      await _close(tester, state);
    });
  }

  test(
    'en modo demo solo admin cambia contraseña de alumno y studentLoginSettings refleja su longitud',
    () async {
      final demo = DemoRepository();
      await demo.login('lucia', '1234', UserRole.staff);
      await expectLater(
        demo.saveUser(
          {'password': '12'},
          previous: AppUser(
            username: 'pablo',
            fullName: 'Pablo',
            role: UserRole.student,
          ),
        ),
        throwsA(isA<ApiException>()),
      );
      await demo.logout();
      await demo.login('admin', '1234', UserRole.admin);
      final pablo = (await demo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      await demo.saveUser({'password': '321'}, previous: pablo);
      expect((await demo.studentLoginSettings('pablo')).passwordLength, 3);
      expect((await demo.studentLoginSettings('ana')).passwordLength, 4);
      demo.close();
    },
  );
}
