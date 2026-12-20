// Pautas de calidad: prioriza las siguientes pautas: comprobar flujos accesibles, navegación
// semanal y adaptación responsive, manteniendo las pruebas alineadas con los
// textos y comportamientos visibles de la interfaz.
import 'package:autovida/app.dart';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/access_settings_screen.dart';
import 'package:autovida/screens/access_editor.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

/// La pantalla principal del alumno la decide su ajuste «pantalla principal:
/// tareas»: marcado, entra en sus tareas de hoy; sin marcar, en el selector de
/// día de la semana.
void main() {
  String textoSemana(DateTime fecha) {
    final lunes = fecha.subtract(Duration(days: fecha.weekday - 1));
    final domingo = lunes.add(const Duration(days: 6));
    final formato = DateFormat('dd/MM', 'es');
    return 'Semana ${formato.format(lunes)} - ${formato.format(domingo)}';
  }

  Future<AppState> abrirApp(WidgetTester tester, {required bool tareas}) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    addTearDown(repo.close);
    await repo.login('pablo', '1234', UserRole.student);
    repo.currentUser!.access.values['stud_access_mainpage_tasks'] = tareas;
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> cerrar(WidgetTester tester, AppState state) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  }

  testWidgets('marcada, la pantalla principal son las tareas de hoy', (
    tester,
  ) async {
    final state = await abrirApp(tester, tareas: true);

    expect(find.text('Mis tareas'), findsOneWidget);
    expect(find.text('Elige un día'), findsNothing);
    // Son las de hoy: la fecha de hoy está en el subtítulo.
    expect(
      find.textContaining(
        DateFormat('EEEE d MMMM', 'es').format(DateTime.now()),
      ),
      findsOneWidget,
    );
    // Es la primera pantalla: no hay a dónde volver.
    expect(find.byTooltip('Volver'), findsNothing);

    await cerrar(tester, state);
  });

  testWidgets('sin marcar, la pantalla principal es el selector de días', (
    tester,
  ) async {
    final state = await abrirApp(tester, tareas: false);

    expect(find.text(textoSemana(DateTime.now())), findsOneWidget);
    expect(find.text('Mis tareas'), findsNothing);
    expect(find.byTooltip('Volver'), findsNothing);
    // Con los siete días de la semana a la vista.
    for (final dia in ['lunes', 'martes', 'domingo']) {
      expect(find.text(dia), findsOneWidget);
    }

    await cerrar(tester, state);
  });

  testWidgets('desde el selector se entra en la agenda del día elegido', (
    tester,
  ) async {
    final state = await abrirApp(tester, tareas: false);

    // El jueves de esta semana, que no es hoy salvo que hoy sea jueves.
    final hoy = DateTime.now();
    final lunes = hoy.subtract(Duration(days: hoy.weekday - 1));
    final jueves = lunes.add(const Duration(days: 3));

    await tester.ensureVisible(find.text('jueves'));
    await tester.tap(find.text('jueves'));
    await tester.pumpAndSettle();

    expect(find.text('Mis tareas'), findsOneWidget);
    expect(
      find.textContaining(DateFormat('EEEE d MMMM', 'es').format(jueves)),
      findsOneWidget,
    );
    // Y desde aquí sí se vuelve, al selector.
    expect(find.byTooltip('Volver'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text(textoSemana(DateTime.now())), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('el ajuste lo maneja quien administra la cuenta', (tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    addTearDown(repo.close);
    await repo.login('admin', '1234', UserRole.admin);
    final alumno = AppUser(
      username: 'pablo',
      fullName: 'Pablo García',
      role: UserRole.student,
    );
    final state = AppState(repository: repo);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: AccessSettingsScreen(
            user: alumno,
            section: AccessSettingsSection.actions,
            permissions: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Está entre los permisos, no entre los apoyos: el servidor lo reserva a
    // quien administra la cuenta.
    final casilla = find.widgetWithText(
      SwitchListTile,
      'Pantalla principal: tareas',
    );
    expect(casilla, findsOneWidget);
    expect(tester.widget<SwitchListTile>(casilla).value, true);

    await tester.ensureVisible(casilla);
    await tester.tap(find.text('Pantalla principal: tareas'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(casilla).value, false);

    await cerrar(tester, state);
  });
}
