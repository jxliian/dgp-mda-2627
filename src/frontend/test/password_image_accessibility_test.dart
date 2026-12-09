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

  test('se conserva tras reiniciar, separado por alumno y servidor', () async {
    final state = await _state();
    await state.savePasswordImagePageSize('pablo', 4);
    expect(await state.passwordImagePageSize('ana'), 10);
    final restarted = await _state();
    expect(await restarted.passwordImagePageSize('pablo'), 4);
    restarted.serverUrl = 'https://otro-servidor.example';
    expect(await restarted.passwordImagePageSize('pablo'), 10);
    restarted.serverUrl = state.serverUrl;
    await restarted.savePasswordImagePageSize('pablo', 10);
    expect(await (await _state()).passwordImagePageSize('pablo'), 10);
  });

  test(
    'respeta permisos y no permite cantidades fuera de los límites',
    () async {
      final state = await _state();
      await expectLater(
        state.savePasswordImagePageSize('ana', 2),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        state.savePasswordImagePageSize('pablo', 11),
        throwsA(isA<ApiException>()),
      );
      state.access.values['stud_access_profile_mod'] = false;
      await expectLater(
        state.savePasswordImagePageSize('pablo', 2),
        throwsA(isA<ApiException>()),
      );
      await state.login('admin', '1234', UserRole.admin);
      await state.savePasswordImagePageSize('ana', 6);
      expect(await state.passwordImagePageSize('ana'), 6);
    },
  );

  test('la demostración no lee ni sobrescribe preferencias reales', () async {
    final real = await _state();
    await real.savePasswordImagePageSize('pablo', 4);
    final demo = await _state(demo: true);
    expect(await demo.passwordImagePageSize('pablo'), 10);
    await demo.savePasswordImagePageSize('pablo', 2);
    expect(await demo.passwordImagePageSize('pablo'), 2);
    expect(await (await _state(demo: true)).passwordImagePageSize('pablo'), 10);
    expect(await (await _state()).passwordImagePageSize('pablo'), 4);
  });

  test('acepta enteros de 1 a 10 y rechaza entradas fuera de rango', () async {
    final state = await _state();
    for (var count = 1; count <= 10; count++) {
      await state.savePasswordImagePageSize('pablo', count);
      expect(await state.passwordImagePageSize('pablo'), count);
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
    for (final count in [-1, 0, 11]) {
      await expectLater(
        state.savePasswordImagePageSize('pablo', count),
        throwsA(isA<ApiException>()),
      );
    }
  });

  test('recupera la antigua opción Todos como diez pictogramas', () async {
    final state = await _state();
    await state.savePasswordImagePageSize('pablo', 4);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefs.getKeys().single, 0);
    expect(await (await _state()).passwordImagePageSize('pablo'), 10);
  });

  testWidgets('una cantidad inválida no guarda cambios locales ni remotos', (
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
      expect(await state.passwordImagePageSize('pablo'), 10);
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
    testWidgets('guardar accesibilidad; cambios remotos: $mixed', (
      tester,
    ) async {
      final state = await _state(autoDispose: false);
      await _open(tester, state, AccessSettingsScreen(user: state.user!));
      await tester.enterText(
        find.byKey(const ValueKey('password-image-count')),
        '3',
      );
      if (mixed) await tester.tap(find.text('Alto contraste'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(await state.passwordImagePageSize('pablo'), 3);
      expect(
        (state.repository as _Server).writes,
        mixed
            ? [
                {'stud_access_contrast': true},
              ]
            : isEmpty,
      );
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
    expect(await state.passwordImagePageSize('pablo'), 10);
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
        await state.savePasswordImagePageSize(student.username, count);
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
