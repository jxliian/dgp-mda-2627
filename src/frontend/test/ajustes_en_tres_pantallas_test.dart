import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/accessibility_settings_menu_screen.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// La accesibilidad se reparte en tres pantallas: Personalización, Apoyos y
/// Acciones. Los doce ajustes son los mismos de antes y se guardan juntos.
void main() {
  Future<AppState> abrir(
    WidgetTester tester, {
    bool permisos = false,
    Size tamano = const Size(1280, 1024),
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    addTearDown(repo.close);
    await repo.login(
      permisos ? 'admin' : 'pablo',
      '1234',
      permisos ? UserRole.admin : UserRole.student,
    );
    final alumno = permisos
        ? AppUser(
            username: 'pablo',
            fullName: 'Pablo García',
            role: UserRole.student,
          )
        : repo.currentUser!;
    // Un alumno solo cambia sus ajustes si se lo han habilitado.
    repo.currentUser!.access.values['stud_access_profile_mod'] = true;
    final state = AppState(repository: repo);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: AccessibilitySettingsMenuScreen(
            user: alumno,
            managePermissions: permisos,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  /// Los botones de la barra ya no llevan rótulo: se buscan por su nombre.
  Future<void> volver(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
  }

  Future<void> pulsar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).first);
    await tester.tap(find.text(texto).first);
    await tester.pumpAndSettle();
  }

  testWidgets('el menú lleva a cada grupo y vuelve', (tester) async {
    final state = await abrir(tester, permisos: true);

    // El menú: tres fichas y ningún ajuste suelto.
    for (final grupo in ['Personalización', 'Apoyos', 'Acciones']) {
      expect(find.text(grupo), findsOneWidget);
    }
    expect(find.text('Tamaño de letra'), findsNothing);
    expect(find.text('Alto contraste'), findsNothing);

    await pulsar(tester, 'Personalización');
    expect(find.text('Accesibilidad: Personalización'), findsOneWidget);
    expect(find.text('Tamaño de letra'), findsOneWidget);
    expect(find.text('Tareas a la vez'), findsOneWidget);
    expect(find.text('Días que puede ver'), findsOneWidget);
    expect(find.text('Colores'), findsOneWidget);
    expect(find.text('Alto contraste'), findsNothing);

    await volver(tester);
    await pulsar(tester, 'Apoyos');
    expect(find.text('Accesibilidad: Apoyos'), findsOneWidget);
    for (final apoyo in [
      'Apoyos visuales',
      'Alto contraste',
      'Botones para escuchar',
      'Tiempo en números',
    ]) {
      expect(find.text(apoyo), findsOneWidget);
    }
    expect(find.text('Tamaño de letra'), findsNothing);

    await volver(tester);
    await pulsar(tester, 'Acciones');
    expect(find.text('Accesibilidad: Acciones'), findsOneWidget);
    for (final permiso in [
      'Personalización avanzada',
      'Puede cambiar sus ajustes',
      'Puede crear y borrar tareas',
      'Acceso con contraseña de imágenes',
    ]) {
      expect(find.text(permiso), findsOneWidget);
    }

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('sin permisos no hay grupo de acciones', (tester) async {
    final state = await abrir(tester);

    expect(find.text('Personalización'), findsOneWidget);
    expect(find.text('Apoyos'), findsOneWidget);
    expect(find.text('Acciones'), findsNothing);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('lo cambiado en un grupo sigue ahí al volver y se guarda', (
    tester,
  ) async {
    final state = await abrir(tester);

    await pulsar(tester, 'Apoyos');
    await pulsar(tester, 'Alto contraste');

    // Cada grupo guarda lo suyo y vuelve al menú.
    await pulsar(tester, 'Guardar');
    expect(state.access.flag('contrast'), true);

    // Y al volver a entrar, el cambio está puesto.
    await pulsar(tester, 'Apoyos');
    final interruptor = find.widgetWithText(SwitchListTile, 'Alto contraste');
    expect(tester.widget<SwitchListTile>(interruptor).value, true);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });
}
