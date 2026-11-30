import 'package:autovida/app.dart';
import 'package:autovida/models/validation.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo/servidor_con_dibujos.dart';

/// La contraseña de dibujos del alumnado: exactamente cuatro imágenes, que se
/// pueden repetir —como valida el backend—, y que se vacían solas al fallar.
void main() {
  /// Las teclas no llevan texto, solo la imagen; se buscan por su etiqueta.
  Finder tecla(int id) =>
      find.bySemanticsLabel('Seleccionar imagen de animal ${id + 1}');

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

  Future<AppState> abrirTeclado(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(repository: ServidorConDibujos());
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soy alumno'));
    await tester.pumpAndSettle();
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
    await tester.ensureVisible(find.text('Iniciar sesión'));
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester, AppState state) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  }

  testWidgets('la contraseña son cuatro dibujos y no caben más', (
    tester,
  ) async {
    final state = await abrirTeclado(tester);
    expect(marcadorDeDibujos(), findsOneWidget);

    await pulsar(tester, [1, 2, 3]);
    expect(find.bySemanticsLabel(puestas(3)), findsOneWidget);

    await pulsar(tester, [4]);
    expect(find.bySemanticsLabel(puestas(4)), findsOneWidget);

    // Con las cuatro puestas, el teclado entero queda deshabilitado.
    expect(botonDe(tester, tecla(5)).onPressed, isNull);
    await pulsar(tester, [5]);
    expect(find.bySemanticsLabel(puestas(4)), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('se puede repetir una imagen, como acepta el backend', (
    tester,
  ) async {
    final state = await abrirTeclado(tester);
    await pulsar(tester, [7]);
    expect(botonDe(tester, tecla(7)).onPressed, isNotNull);
    await pulsar(tester, [7, 7, 7]);
    expect(find.bySemanticsLabel(puestas(4)), findsOneWidget);

    final entrar = find.widgetWithText(FilledButton, 'Iniciar sesión');
    expect(tester.widget<FilledButton>(entrar).onPressed, isNotNull);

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
      find.bySemanticsLabel('Contraseña incorrecta. La secuencia se ha '
          'borrado.'),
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

  testWidgets('con menos de cuatro dibujos no se puede entrar', (tester) async {
    final state = await abrirTeclado(tester);
    final entrar = find.widgetWithText(FilledButton, 'Iniciar sesión');

    await pulsar(tester, [1, 2, 3]);
    expect(tester.widget<FilledButton>(entrar).onPressed, isNull);

    await pulsar(tester, [4]);
    expect(tester.widget<FilledButton>(entrar).onPressed, isNotNull);

    await cerrar(tester, state);
  });
}
