import 'package:autovida/app.dart';
import 'package:autovida/models/validation.dart';
import 'package:autovida/models/domain.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo/servidor_con_dibujos.dart';

/// La contraseña de dibujos del alumnado: exactamente cuatro imágenes, que se
/// pueden repetir —como valida el backend—, y que se vacían solas al fallar.
void main() {
  /// Las teclas no llevan texto, solo la imagen; se buscan por su etiqueta.
  Finder tecla(int id) => find.bySemanticsLabel('Seleccionar imagen ${id + 1}');

  Finder marcadorDeDibujos() =>
      find.bySemanticsLabel(RegExp(r'imágenes seleccionadas; máximo'));

  String puestas(int cuantas) =>
      '$cuantas imágenes seleccionadas; máximo $maxImagenesContrasena';

  OutlinedButton botonDe(WidgetTester tester, Finder teclaBuscada) =>
      tester.widget<OutlinedButton>(
        find.descendant(
          of: teclaBuscada,
          matching: find.byType(OutlinedButton),
        ),
      );

  Future<AppState> abrirTeclado(
    WidgetTester tester, {
    String clave = '1234',
  }) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = ServidorConDibujos();
    if (clave != '1234') {
      await repo.login('admin', '1234', UserRole.admin);
      final student = (await repo.users()).firstWhere(
        (u) => u.username == 'pablo',
      );
      await repo.saveUser({'password': clave}, previous: student);
      await repo.logout();
    }
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    // La aplicación ya abre en la selección de aula.
    await tester.tap(find.text('Aula de la autonomía'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pablo García'));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> pulsar(WidgetTester tester, List<int> ids) async {
    for (final id in ids) {
      await tester.ensureVisible(tecla(id));
      await tester.tap(tecla(id));
      await tester.pump();
    }
  }

  Future<void> iniciarSesion(WidgetTester tester) async {
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester, AppState state) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  }

  testWidgets('cuatro dibujos completan el acceso automáticamente', (
    tester,
  ) async {
    final state = await abrirTeclado(tester);
    expect(marcadorDeDibujos(), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsNothing);
    await pulsar(tester, [1, 2, 3]);
    expect(find.bySemanticsLabel(puestas(3)), findsOneWidget);
    expect(state.user, isNull);
    await pulsar(tester, [4]);
    await iniciarSesion(tester);
    expect(state.user?.username, 'pablo');
    expect(find.text('Mis tareas'), findsOneWidget);
    await cerrar(tester, state);
  });

  testWidgets('se puede repetir una imagen y entrar al completar', (
    tester,
  ) async {
    final state = await abrirTeclado(tester, clave: '7777');
    await pulsar(tester, [7]);
    expect(botonDe(tester, tecla(7)).onPressed, isNotNull);
    await pulsar(tester, [7, 7]);
    expect(state.user, isNull);
    await pulsar(tester, [7]);
    await iniciarSesion(tester);
    expect(state.user?.username, 'pablo');
    expect(find.text('Mis tareas'), findsOneWidget);
    await cerrar(tester, state);
  });

  testWidgets('al equivocarse se vacían los dibujos y se puede reintentar', (
    tester,
  ) async {
    final state = await abrirTeclado(tester);
    await pulsar(tester, [5, 6, 7, 8]);
    await iniciarSesion(tester);

    // El fallo se cuenta en color y en voz, no con un mensaje de texto: la
    // secuencia se vacía y el teclado se bloquea unos segundos.
    expect(
      find.bySemanticsLabel(
        'Contraseña incorrecta. La secuencia se ha '
        'borrado.',
      ),
      findsOneWidget,
    );
    final borrar = find.widgetWithText(OutlinedButton, 'Borrar');
    expect(tester.widget<OutlinedButton>(borrar).onPressed, isNull);
    expect(botonDe(tester, tecla(1)).onPressed, isNull);

    // Pasado el bloqueo, el teclado vuelve vacío y se puede reintentar.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(puestas(0)), findsOneWidget);

    // Y con la correcta se entra sin tener que borrar nada antes.
    await pulsar(tester, [1, 2, 3, 4]);
    await iniciarSesion(tester);
    expect(find.text('Mis tareas'), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('no intenta entrar antes de completar la longitud configurada', (
    tester,
  ) async {
    final state = await abrirTeclado(tester);
    await pulsar(tester, [1, 2, 3]);
    expect(state.user, isNull);
    expect(find.bySemanticsLabel(puestas(3)), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsNothing);
    await pulsar(tester, [4]);
    await iniciarSesion(tester);
    expect(state.user?.username, 'pablo');
    await cerrar(tester, state);
  });
}
