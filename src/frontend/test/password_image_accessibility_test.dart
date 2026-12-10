import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/screens/login_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/theme.dart';
import 'package:autovida/models/validation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'apoyo/servidor_con_dibujos.dart';

class _Server extends ServidorConDibujos {
  _Server({this.demo = false});
  final bool demo;
  final List<Json> writes = [];
  @override
  bool get isDemo => demo;

  @override
  Future<void> saveUser(Json payload, {AppUser? previous}) async {
    writes.add({...payload});
    await super.saveUser(payload, previous: previous);
  }
}

Future<AppState> _state({bool demo = false, bool autoDispose = true}) async {
  final repo = _Server(demo: demo);
  await repo.login('pablo', '1234', UserRole.student);
  repo.currentUser!.access.values['stud_access_profile_mod'] = true;
  final state = AppState(repository: repo);
  if (autoDispose) addTearDown(state.dispose);
  return state;
}

Future<void> _open(
  WidgetTester tester,
  AppState state,
  Widget page, {
  Size size = const Size(1280, 800),
  double scale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        theme: appTheme(AccessSettings()),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'el campo se conserva en el perfil y limita el alfabeto, no la longitud',
    () {
      final user = AppUser.fromJson({
        'username': 'pablo',
        'role': 'student',
        'stud_access_npwd_imgs_visible': 3,
      });
      expect(user.access.copy().number('npwd_imgs_visible'), 3);
      expect(user.toJson()['stud_access_npwd_imgs_visible'], 3);
      for (final password in ['0', '21', '012', '2222']) {
        expect(studentPasswordSymbolsError(password, 3), isNull);
      }
      for (final password in ['', '3', '0123', 'a', '00000']) {
        expect(studentPasswordSymbolsError(password, 3), isNotNull);
      }
      expect(studentPasswordSymbolsError('0000', 1), isNull);
    },
  );

  test(
    'cantidad y contraseña se guardan juntas y la demostración se reinicia',
    () async {
      final state = await _state();
      final student = state.user!;
      await state.login('admin', '1234', UserRole.admin);
      await state.repository.saveUser({
        'stud_access_npwd_imgs_visible': 3,
        'password': '021',
      }, previous: student);
      await state.login('pablo', '021', UserRole.student);
      expect(state.access.number('npwd_imgs_visible'), 3);
      await state.logout();
      final mode = await state.repository.studentLoginSettings('pablo');
      expect(mode.visibleImages, 3);
      expect(mode.passwordLength, 3);
      expect((await _state()).access.number('npwd_imgs_visible'), 10);
    },
  );

  test(
    'no se puede reducir la cantidad sin una contraseña compatible',
    () async {
      final state = await _state();
      for (final payload in [
        {'stud_access_npwd_imgs_visible': 3},
        {'stud_access_npwd_imgs_visible': 3, 'password': '1234'},
        {'stud_access_npwd_imgs_visible': 0, 'password': '0'},
        {'stud_access_npwd_imgs_visible': 11, 'password': '0'},
      ]) {
        await expectLater(
          state.repository.saveUser(payload, previous: state.user),
          throwsA(isA<ApiException>()),
        );
      }
      expect(state.access.number('npwd_imgs_visible'), 10);
    },
  );

  testWidgets(
    'el alumno puede cambiar apoyos y consulta la cantidad sin editarla',
    (tester) async {
      final state = await _state(autoDispose: false);
      await _open(tester, state, AccessSettingsScreen(user: state.user!));
      expect(find.text('Símbolos disponibles: 10'), findsOneWidget);
      expect(find.byKey(const ValueKey('password-image-count')), findsNothing);
      expect(find.text('Actualizar contraseña'), findsNothing);
      await tester.tap(find.text('Alto contraste'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect((state.repository as _Server).writes, [
        {'stud_access_contrast': true},
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(568, 320),
    const Size(800, 1280),
    const Size(1280, 800),
  ]) {
    for (final count in [1, 2, 3, 4, 6, 7, 9, 10]) {
      testWidgets('$count animales fijos sin navegación en $size', (
        tester,
      ) async {
        final state = await _state(autoDispose: false);
        final student = state.user!;
        await state.login('admin', '1234', UserRole.admin);
        await state.repository.saveUser({
          'stud_access_npwd_imgs_visible': count,
          'password': '0000',
        }, previous: student);
        await state.logout();
        await _open(
          tester,
          state,
          LoginScreen(student: student),
          size: size,
          scale: 2,
        );
        expect(find.byTooltip('Más pictogramas'), findsNothing);
        expect(find.byTooltip('Pictogramas anteriores'), findsNothing);
        expect(find.textContaining(RegExp(r'Grupo \d')), findsNothing);
        for (var id = 0; id < 10; id++) {
          final key = find.byKey(ValueKey('password-image-$id'));
          expect(key, id < count ? findsOneWidget : findsNothing);
          if (id < count) {
            expect(key.hitTestable(), findsOneWidget);
            expect(tester.getSize(key).shortestSide, greaterThanOrEqualTo(48));
          }
        }
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const ValueKey('password-image-0')));
          await tester.pump();
        }
        expect(
          find.bySemanticsLabel('3 imágenes seleccionadas; máximo 4'),
          findsOneWidget,
        );
        for (final scrollable in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        )) {
          expect(scrollable.position.maxScrollExtent, 0);
        }
        await tester.tap(find.text('Borrar'));
        await tester.pump();
        expect(
          find.bySemanticsLabel('2 imágenes seleccionadas; máximo 4'),
          findsOneWidget,
        );
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(const ValueKey('password-image-0')));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(state.user?.username, student.username);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      });
    }
  }
}
