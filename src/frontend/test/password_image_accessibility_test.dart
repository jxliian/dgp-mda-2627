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

  test('el campo del perfil se conserva al leer, copiar y serializar', () {
    final user = AppUser.fromJson({
      'username': 'pablo',
      'role': 'student',
      'stud_access_npwd_imgs_visible': 7,
    });
    expect(user.access.number('npwd_imgs_visible'), 7);
    expect(user.access.copy().number('npwd_imgs_visible'), 7);
    expect(user.toJson()['stud_access_npwd_imgs_visible'], 7);
    expect(AccessSettings().number('npwd_imgs_visible'), 10);
  });

  test(
    'la demostración mantiene la preferencia en el perfil y la reinicia',
    () async {
      final state = await _state();
      await state.repository.saveUser({
        'stud_access_npwd_imgs_visible': 3,
      }, previous: state.user);
      await state.refreshProfile();
      expect(state.access.number('npwd_imgs_visible'), 3);
      await state.logout();
      expect(
        (await state.repository.studentLoginSettings('pablo')).visibleImages,
        3,
      );
      final fresh = await _state();
      expect(fresh.access.number('npwd_imgs_visible'), 10);
    },
  );

  test('acepta enteros de 1 a 10 y rechaza entradas fuera de rango', () async {
    final state = await _state();
    for (var count = 1; count <= 10; count++) {
      expect(passwordImageCountError('$count'), isNull);
      await state.repository.saveUser({
        'stud_access_npwd_imgs_visible': count,
      }, previous: state.user);
      await state.refreshProfile();
      expect(state.access.number('npwd_imgs_visible'), count);
    }
    for (final input in [
      '',
      '0',
      '-1',
      '11',
      '3.5',
      'abc',
      '99999999999999999999',
    ]) {
      expect(passwordImageCountError(input), isNotNull);
    }
    for (final value in [-1, 0, 11, 3.5, '3', true, null]) {
      await expectLater(
        state.repository.saveUser({
          'stud_access_npwd_imgs_visible': value,
        }, previous: state.user),
        throwsA(isA<ApiException>()),
      );
    }
  });

  testWidgets('una cantidad inválida no envía cambios al servidor', (
    tester,
  ) async {
    final state = await _state(autoDispose: false);
    await _open(tester, state, AccessSettingsScreen(user: state.user!));
    await tester.tap(find.text('Alto contraste'));
    final field = find.byKey(const ValueKey('password-image-count'));
    for (final input in ['', '0', '-1', '11', '3.5', 'abc']) {
      await tester.enterText(field, input);
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      expect(tester.widget<TextFormField>(field).controller!.text, input);
      expect(state.access.number('npwd_imgs_visible'), 10);
      expect((state.repository as _Server).writes, isEmpty);
      expect(
        find.textContaining(RegExp(r'(entero del 1 al 10|entre 1 y 10)')),
        findsOneWidget,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  for (final mixed in [false, true]) {
    testWidgets('guardar cantidad y otros apoyos: $mixed', (tester) async {
      final state = await _state(autoDispose: false);
      await _open(tester, state, AccessSettingsScreen(user: state.user!));
      await tester.enterText(
        find.byKey(const ValueKey('password-image-count')),
        '3',
      );
      if (mixed) await tester.tap(find.text('Alto contraste'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(state.access.number('npwd_imgs_visible'), 3);
      expect((state.repository as _Server).writes, [
        {
          'stud_access_npwd_imgs_visible': 3,
          if (mixed) 'stud_access_contrast': true,
        },
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }

  testWidgets('volver sin guardar descarta el ajuste y se respeta el bloqueo', (
    tester,
  ) async {
    final state = await _state(autoDispose: false);
    await _open(
      tester,
      state,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccessSettingsScreen(user: state.user!),
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('password-image-count')),
      '2',
    );
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(state.access.number('npwd_imgs_visible'), 10);
    await _open(
      tester,
      state,
      AccessSettingsScreen(user: state.user!, enabled: false),
      settle: false,
    );
    final field = tester.widget<TextFormField>(
      find.byKey(const ValueKey('password-image-count')),
    );
    expect(field.enabled, false);
    expect((state.repository as _Server).writes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  for (final size in [
    const Size(320, 568),
    const Size(568, 320),
    const Size(800, 1280),
    const Size(1280, 800),
  ]) {
    for (final count in [1, 2, 3, 4, 6, 7, 9, 10]) {
      testWidgets('$count pictogramas por grupo en $size con letra ampliada', (
        tester,
      ) async {
        final state = await _state(autoDispose: false);
        final student = state.user!;
        await state.repository.saveUser({
          'stud_access_npwd_imgs_visible': count,
        }, previous: student);
        await state.refreshProfile();
        await state.logout();
        await _open(
          tester,
          state,
          LoginScreen(student: student),
          size: size,
          scale: 2,
        );
        final seen = <int>{};
        final pages = (10 / count).ceil();
        for (var page = 0; page < pages; page++) {
          expect(find.textContaining(RegExp(r'Grupo \d')), findsNothing);
          var visible = 0;
          for (var id = 0; id < 10; id++) {
            final key = find.byKey(ValueKey('password-image-$id'));
            if (key.evaluate().isEmpty) continue;
            visible++;
            seen.add(id);
            expect(key.hitTestable(), findsOneWidget);
            expect(tester.getSize(key).shortestSide, greaterThanOrEqualTo(48));
            // La contraseña 1234 cruza los grupos de 2 y de 4.
            if (id >= 1 && id <= 4) {
              await tester.tap(key);
              await tester.pump();
            }
          }
          expect(visible, lessThanOrEqualTo(count));
          for (final tooltip in ['Pictogramas anteriores', 'Más pictogramas']) {
            final arrow = find.byTooltip(tooltip);
            expect(
              arrow.hitTestable(),
              pages > 1 ? findsOneWidget : findsNothing,
            );
            if (pages > 1) {
              expect(
                tester.getSize(arrow).shortestSide,
                greaterThanOrEqualTo(64),
              );
              final icon = tester.widget<Icon>(
                find.descendant(of: arrow, matching: find.byType(Icon)),
              );
              expect(icon.size, greaterThanOrEqualTo(48));
            }
          }
          if (page + 1 < pages) {
            await tester.tap(find.byTooltip('Más pictogramas'));
            await tester.pump();
          }
        }
        expect(seen, {0, 1, 2, 3, 4, 5, 6, 7, 8, 9});
        expect(
          find.bySemanticsLabel('4 imágenes seleccionadas; máximo 4'),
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
          find.bySemanticsLabel('3 imágenes seleccionadas; máximo 4'),
          findsOneWidget,
        );
        // Regresar al grupo que contiene el ID 4 y completar de nuevo.
        for (var page = pages - 1; page > 4 ~/ count; page--) {
          await tester.tap(find.byTooltip('Pictogramas anteriores'));
          await tester.pump();
        }
        await tester.tap(find.byKey(const ValueKey('password-image-4')));
        await tester.pump();
        await tester.tap(find.text('Iniciar sesión'));
        await tester.pumpAndSettle();
        expect(state.user?.username, student.username);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      });
    }
  }
}
