import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:autovida/app.dart';
import 'package:autovida/models/domain.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/widgets/task_countdown.dart';

import 'apoyo/servidor_con_dibujos.dart';

void main() {
  testWidgets('the welcome screen offers the two ways in', (tester) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(repository: DemoRepository());
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    // La aplicación abre ya en la selección de aula: a la portada se llega
    // desde la cabecera.
    expect(find.text('¿A qué aula perteneces?'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel('AUTOVIDA. Ir a la portada de acceso'),
    );
    await tester.pumpAndSettle();
    expect(find.text('AUTOVIDA'), findsOneWidget);
    expect(find.text('Alumno'), findsOneWidget);
    expect(find.text('Personal o Familia'), findsOneWidget);

    // Personal, familias y dirección comparten pantalla de credenciales.
    await tester.tap(find.text('Personal o Familia'));
    await tester.pumpAndSettle();
    expect(find.text(UserRole.staff.label), findsNothing);
    expect(find.text(UserRole.parent.label), findsNothing);
    expect(find.text(UserRole.admin.label), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'lucia');
    await tester.enterText(find.byType(TextField).at(1), '1234');
    await tester.ensureVisible(find.text('Iniciar sesión').last);
    await tester.tap(find.text('Iniciar sesión').last);
    await tester.pumpAndSettle();
    expect(find.text('Mis aulas'), findsOneWidget);
    await state.logout();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('¿A qué aula perteneces?'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('administration enters through the same credentials screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(repository: DemoRepository());
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel('AUTOVIDA. Ir a la portada de acceso'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Personal o Familia'));
    await tester.pumpAndSettle();
    // Un único acceso: dirección es un perfil más de la misma pantalla.
    expect(find.text(UserRole.admin.label), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'admin');
    await tester.enterText(find.byType(TextField).at(1), '1234');
    await tester.ensureVisible(find.text('Iniciar sesión').last);
    await tester.tap(find.text('Iniciar sesión').last);
    await tester.pumpAndSettle();
    expect(find.text('Gestión de usuarios y aulas'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets(
    'student follows classroom, own photo, visual password and agenda',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState(repository: ServidorConDibujos());
      await tester.pumpWidget(AutovidaApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aula de la autonomía'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pablo García'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Escribir la contraseña con el teclado'), findsNothing);
      // Ambas acciones se adaptan al espacio y mantienen un objetivo táctil
      // de al menos 48 px, sin desplazar el teclado fuera de la pantalla.
      final erase = find.widgetWithText(OutlinedButton, 'Borrar');
      expect(find.widgetWithText(FilledButton, 'Iniciar sesión'), findsNothing);
      expect(tester.getSize(erase).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(erase).width, greaterThan(300));
      await tester.tap(find.bySemanticsLabel('Seleccionar imagen 1'));
      await tester.pump();
      await tester.ensureVisible(erase);
      await tester.tap(erase);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(erase).onPressed, isNull);
      // La contraseña «1234» del alumno de prueba son las imágenes 1 a 4, que
      // ocupan las posiciones 2 a 5 del catálogo.
      for (var posicion = 2; posicion <= 5; posicion++) {
        final tecla = find.bySemanticsLabel('Seleccionar imagen $posicion');
        await tester.ensureVisible(tecla);
        await tester.tap(tecla);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Mis tareas'), findsOneWidget);
      expect(find.text('Preparar la mochila'), findsOneWidget);
      await state.logout();
      await tester.pumpAndSettle();
      expect(find.text('¿A qué aula perteneces?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets('a task opens on its first step and chains to the next one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    await repo.login('pablo', '1234', UserRole.student);
    // De base un alumno no crea tareas: se lo habilita quien le acompaña.
    repo.currentUser!.access.values['stud_access_task_mod'] = true;
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();

    // La tarea se abre sin paso: primero hay que ponerla en marcha.
    await tester.tap(find.text('Preparar la mochila').first);
    await tester.pumpAndSettle();
    expect(find.text('¿Qué hay que hacer?'), findsOneWidget);
    expect(find.text('Paso 1 de 1'), findsNothing);
    expect(find.byType(TaskCountdown), findsOneWidget);

    // Al iniciarla aparece el primer paso, con su título y su posición.
    await tester.tap(find.text('Empezar tarea'));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué hay que hacer?'), findsNothing);
    expect(find.textContaining('Cierra la cremallera'), findsOneWidget);
    expect(find.text('Empezar'), findsNothing);
    expect(find.text('Paso 1 de 1'), findsOneWidget);
    expect(find.text('Ver los pasos'), findsNothing);
    expect(find.text('He terminado la tarea'), findsOneWidget);

    // Al terminar, el refuerzo ocupa su propia pantalla, y de ahí se vuelve a
    // la lista de tareas colocada en la siguiente sin completar.
    await tester.tap(find.text('He terminado la tarea'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('¡Tarea terminada!'), findsOneWidget);
    expect(find.textContaining('Regar las plantas'), findsOneWidget);
    await tester.tap(find.text('Ir a mis tareas'));
    await tester.pumpAndSettle();
    expect(find.text('Mis tareas'), findsOneWidget);
    expect(find.text('Regar las plantas'), findsWidgets);

    // La creación empieza por los datos y continúa con los pasos opcionales.
    await tester.ensureVisible(find.byTooltip('Añadir mi tarea'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Añadir mi tarea'));
    await tester.pumpAndSettle();
    expect(find.text('Crear tarea'), findsOneWidget);
    expect(find.text('Siguiente: pasos'), findsOneWidget);
    expect(find.text('Añadir paso'), findsNothing);
    expect(find.text('Descripción del paso 1'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('staff manages its classes, enrolments and group tasks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    await repo.login('lucia', '1234', UserRole.staff);
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aula de la autonomía'));
    await tester.pumpAndSettle();
    expect(find.text('Pablo García'), findsOneWidget);
    await tester.tap(find.text('Gestionar matrículas'));
    await tester.pumpAndSettle();
    expect(find.text('Matrículas del aula'), findsOneWidget);
    await tester.tap(find.text('Tareas de toda el aula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear tarea para toda el aula'));
    await tester.pumpAndSettle();
    expect(find.text('Crear tarea'), findsOneWidget);
    expect(find.text('Siguiente: pasos'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('administration opens the user and classroom editors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    await repo.login('admin', '1234', UserRole.admin);
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lucía Martín'));
    await tester.pumpAndSettle();
    expect(find.text('Modificar usuario'), findsOneWidget);
    await tester.ensureVisible(find.text('Gestionar asociaciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gestionar asociaciones'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Asociaciones de'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aulas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aula de la autonomía'));
    await tester.pumpAndSettle();
    expect(find.text('Modificar aula'), findsOneWidget);
    expect(find.text('Personal del aula'), findsOneWidget);
    expect(find.text('Alumnos del aula'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  for (final role in [
    UserRole.student,
    UserRole.parent,
    UserRole.staff,
    UserRole.admin,
  ]) {
    testWidgets('${role.name} home fits a phone with enlarged system text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = DemoRepository();
      await repo.login(
        switch (role) {
          UserRole.student => 'pablo',
          UserRole.parent => 'familia',
          UserRole.staff => 'lucia',
          UserRole.admin => 'admin',
        },
        '1234',
        role,
      );
      final state = AppState(repository: repo);
      await tester.pumpWidget(AutovidaApp(state: state));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Salir'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }

  testWidgets('a student only creates tasks when it has been enabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DemoRepository();
    await repo.login('pablo', '1234', UserRole.student);
    final state = AppState(repository: repo);
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();

    // De base el permiso está apagado: no hay por dónde crear.
    expect(repo.currentUser!.access.flag('task_mod'), false);
    expect(find.byTooltip('Añadir mi tarea'), findsNothing);

    // Al habilitarlo, el botón aparece.
    repo.currentUser!.access.values['stud_access_task_mod'] = true;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(AutovidaApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Añadir mi tarea'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  test('every accessibility support starts switched off', () {
    final ajustes = AccessSettings();
    for (final apoyo in [
      'pictograms',
      'contrast',
      'filters',
      'talkback',
      'prof_mod',
      'profile_mod',
      'task_mod',
    ]) {
      expect(
        ajustes.flag(apoyo),
        false,
        reason: '$apoyo debería nacer apagado',
      );
    }
    // El temporizador es la excepción, y no es de este cliente: el servidor
    // crea a cada alumno con `stud_access_timebar` en true
    // (users_mng_backend.py). El respaldo local decía lo contrario y dejaba la
    // tarea sin reloj justo cuando se queda sin conexión.
    expect(ajustes.flag('timebar'), true);
  });

  test('demo group progress stays independent between students', () async {
    final repo = DemoRepository();
    await repo.login('lucia', '1234', UserRole.staff);
    final task = await repo.saveTask(
      'pablo',
      TaskDraft(
        title: 'Trabajo común',
        date: DateTime.now(),
        duration: 10,
        startHour: '10:00:00',
        description: 'Trabajamos todos juntos en la mesa grande.',
      ),
      classroom: 'Aula de la autonomía',
    );
    await repo.logout();
    await repo.login('pablo', '1234', UserRole.student);
    // Cada alumno cumple sus propios pasos antes de poder completarla.
    var suya = task;
    for (final paso in task.steps) {
      suya = await repo.progress(
        'pablo',
        suya,
        stepId: paso.id,
        finished: true,
      );
    }
    await repo.progress('pablo', suya, complete: true);
    await repo.logout();
    await repo.login('ana', '1234', UserRole.student);
    final other = (await repo.agenda(
      'ana',
      DateTime.now(),
    )).firstWhere((t) => t.id == task.id);
    expect(other.finished, false);
    repo.close();
  });
}
