import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/login_screen.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'apoyo/servidor_con_dibujos.dart';

class _ImageServer extends ServidorConDibujos {
  _ImageServer({this.demo = false});
  final bool demo;
  @override
  bool get isDemo => demo;
}

final _student = AppUser(
  username: 'pablo',
  fullName: 'Pablo García',
  role: UserRole.student,
);

Future<AppState> _open(
  WidgetTester tester,
  Size size, {
  double scale = 1,
  bool demo = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  final state = AppState(repository: _ImageServer(demo: demo));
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
        home: LoginScreen(student: _student),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return state;
}

void _fits(WidgetTester tester, Size viewport) {
  expect(tester.takeException(), isNull);
  for (final scrollable in tester.stateList<ScrollableState>(
    find.byType(Scrollable),
  )) {
    expect(scrollable.position.maxScrollExtent, 0);
  }
  for (var id = 0; id <= 9; id++) {
    final key = find.byKey(ValueKey('password-image-$id'));
    expect(key.hitTestable(), findsOneWidget);
    final bounds = tester.getRect(key);
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(viewport.width));
    expect(bounds.top, greaterThanOrEqualTo(24));
    expect(bounds.bottom, lessThanOrEqualTo(viewport.height - 24));
    expect(bounds.size.shortestSide, greaterThanOrEqualTo(48));
  }
  expect(find.text('Iniciar sesión'), findsNothing);
  for (final label in ['Borrar']) {
    final finder = find.text(label);
    expect(finder.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(finder).bottom,
      lessThanOrEqualTo(viewport.height - 24),
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const sizes = [
    Size(320, 568),
    Size(360, 640),
    Size(390, 844),
    Size(568, 320),
    Size(640, 360),
    Size(800, 1280),
    Size(1280, 800),
    Size(1024, 768),
    Size(1366, 768),
    Size(1920, 1080),
  ];
  for (final size in sizes) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('all images and actions fit $size with text scale $scale', (
        tester,
      ) async {
        final state = await _open(tester, size, scale: scale);
        _fits(tester, size);
        await tester.tap(find.byKey(const ValueKey('password-image-1')));
        await tester.pump();
        expect(
          find.bySemanticsLabel('1 imágenes seleccionadas; máximo 4'),
          findsOneWidget,
        );
        _fits(tester, size);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      });
    }
  }

  testWidgets(
    'resizing makes images smaller without clearing the selected password',
    (tester) async {
      final state = await _open(tester, const Size(1280, 800));
      final image = find.byKey(const ValueKey('password-image-2'));
      final largeHeight = tester.getSize(image).height;
      await tester.tap(image);
      await tester.pump();
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      expect(tester.getSize(image).height, lessThan(largeHeight));
      expect(
        find.bySemanticsLabel('1 imágenes seleccionadas; máximo 4'),
        findsOneWidget,
      );
      _fits(tester, const Size(360, 640));
      await tester.tap(find.text('Borrar'));
      await tester.pump();
      expect(
        find.bySemanticsLabel('0 imágenes seleccionadas; máximo 4'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets(
    'demo banner leaves enough room for the complete keyboard on a phone',
    (tester) async {
      final state = await _open(tester, const Size(360, 640), demo: true);
      _fits(tester, const Size(360, 640));
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  for (final size in [const Size(568, 320), const Size(640, 360)]) {
    testWidgets('demo keyboard fits landscape $size with large text', (
      tester,
    ) async {
      final state = await _open(tester, size, demo: true, scale: 2);
      _fits(tester, size);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }
}
