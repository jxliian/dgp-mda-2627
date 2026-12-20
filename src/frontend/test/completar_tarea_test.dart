// Pautas de calidad: prioriza accesibilidad, diseño responsive, coherencia, reutilización y
// comprobación del funcionamiento tras los cambios; no modificar backend.

import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/agenda_screen.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/screens/task_done_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Completar y no completar una tarea: el alumno elige, se ve en su lista y en
/// la de quien le acompaña, y al día siguiente cada estado hace lo suyo.
void main() {
  final ahora = DateTime.now();
  final dia = DateTime(ahora.year, ahora.month, ahora.day);
  final manana = dia.add(const Duration(days: 1));

  test('el estado completada activa la marca aunque falte el booleano', () {
    final tarea = AgendaTask.fromJson({
      'task_id': 999,
      'task_title': 'Preparar mochila',
      'task_date': isoDate(dia),
      'task_duration': 10,
      'task_status': 'completed',
    });

    expect(tarea.finished, isTrue);
  });

  /// Tarea de tres pasos en la agenda de Pablo, puesta por el personal.
  Future<AgendaTask> tareaDeTresPasos(DemoRepository repo) async {
    await repo.login('lucia', '1234', UserRole.staff);
    final creada = await repo.saveTask(
      'pablo',
      TaskDraft(
        title: 'Poner la mesa',
        date: dia,
        duration: 15,
        // El personal pone la tarea dentro del horario escolar.
        startHour: '10:00:00',
      ),
    );
    for (final texto in [
      'Saca los platos.',
      'Pon los cubiertos.',
      'Pon los vasos.',
    ]) {
      await repo.createTaskStep(creada, texto);
    }
    await repo.logout();
    await repo.login('pablo', '1234', UserRole.student);
    return (await repo.agenda(
      'pablo',
      dia,
    )).firstWhere((t) => t.id == creada.id);
  }

  Future<AgendaTask> recargar(DemoRepository repo, AgendaTask tarea) async =>
      (await repo.agenda(
        'pablo',
        tarea.date,
      )).firstWhere((t) => t.id == tarea.id);

  Future<AppState> abrirTarea(
    WidgetTester tester,
    DemoRepository repo,
    AgendaTask tarea,
  ) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(repository: repo);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: TaskDetailScreen(student: repo.currentUser!, task: tarea),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Los pasos se ven al poner la tarea en marcha.
    final empezar = find.text('Empezar tarea');
    if (empezar.evaluate().isNotEmpty) {
      await tester.ensureVisible(empezar);
      await tester.tap(empezar);
      await tester.pumpAndSettle();
    }
    return state;
  }

  Future<void> pulsar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  group('el alumno marca la tarea', () {
    testWidgets('terminar solo se ofrece con todos los pasos cumplidos', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDeTresPasos(repo);
      final state = await abrirTarea(tester, repo, tarea);

      // Paso 1 de 3: lo único que se puede decir es que este paso ya está.
      expect(find.text('Paso 1 de 3'), findsOneWidget);
      expect(find.text('He terminado la tarea'), findsNothing);
      await pulsar(tester, 'He hecho este paso');

      // Marcar un paso lleva solo al siguiente, no termina la tarea.
      expect(find.text('Paso 2 de 3'), findsOneWidget);
      expect(find.text('He terminado la tarea'), findsNothing);
      await pulsar(tester, 'He hecho este paso');
      expect(find.text('Paso 3 de 3'), findsOneWidget);
      expect(find.text('He terminado la tarea'), findsNothing);

      // Cumplido el último, y solo entonces, aparece el botón de terminar.
      await pulsar(tester, 'He hecho este paso');
      expect(find.text('He hecho este paso'), findsNothing);
      expect(find.text('He terminado la tarea'), findsOneWidget);

      expect((await recargar(repo, tarea)).canComplete, true);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('al terminarla queda completada y se felicita al alumno', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      var tarea = await tareaDeTresPasos(repo);
      for (final paso in tarea.steps) {
        tarea = await repo.markStep('pablo', tarea, paso.id);
      }
      final state = await abrirTarea(tester, repo, tarea);

      // Puesta en marcha por el guion de apertura.
      expect(find.text('En curso'), findsOneWidget);
      await tester.ensureVisible(find.text('He terminado la tarea'));
      await tester.tap(find.text('He terminado la tarea'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // El refuerzo va en su propia pantalla, no en una ventana emergente.
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('¡Tarea terminada!'), findsOneWidget);
      expect(
        find.textContaining('Has terminado «Poner la mesa»'),
        findsOneWidget,
      );
      await tester.pump(TaskDoneScreen.espera);
      await tester.pumpAndSettle();
      final guardada = await recargar(repo, tarea);
      expect(guardada.finished, true);
      expect(guardada.status, TaskStatus.completed);
      expect(guardada.movedToDate, isNull);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('«hoy no he podido» pide confirmación y la deja sin terminar', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDeTresPasos(repo);
      final state = await abrirTarea(tester, repo, tarea);

      // Cancelar no cambia nada.
      await pulsar(tester, 'Hoy no he podido');
      expect(find.textContaining('se quedará sin terminar'), findsOneWidget);
      await pulsar(tester, 'Cancelar');
      expect(
        (await recargar(repo, tarea)).status,
        isNot(TaskStatus.notCompleted),
      );

      await pulsar(tester, 'Hoy no he podido');
      await pulsar(tester, 'Dejarla para mañana');

      // El estado se ve en la pantalla y queda guardado.
      expect(find.text('La harás mañana'), findsOneWidget);
      expect(find.textContaining('Mañana la tendrás otra vez'), findsOneWidget);
      expect(find.text('Hoy no he podido'), findsNothing);
      final guardada = await recargar(repo, tarea);
      expect(guardada.status, TaskStatus.notCompleted);
      expect(guardada.finished, false);
      expect(guardada.movedToDate, manana);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('lo que pasa con el día siguiente', () {
    test(
      'la completada desaparece mañana; la no completada se repite',
      () async {
        final repo = DemoRepository();
        addTearDown(repo.close);
        var tarea = await tareaDeTresPasos(repo);

        // Sin terminar: mañana vuelve, pendiente y con los pasos sin hacer.
        await repo.markTaskNotCompleted('pablo', tarea);
        final deManana = await repo.agenda('pablo', manana);
        final repetida = deManana.firstWhere((t) => t.id == tarea.id);
        expect(repetida.status, TaskStatus.pending);
        expect(repetida.finished, false);
        expect(repetida.carriedFromDate, dia);
        expect(repetida.steps.every((paso) => !paso.finished), true);

        // Marcarla otra vez no duplica el traslado.
        await repo.markTaskNotCompleted('pablo', await recargar(repo, tarea));
        expect(
          (await repo.agenda('pablo', manana)).where((t) => t.id == tarea.id),
          hasLength(1),
        );

        // Y si al final la termina, el traslado se retira.
        tarea = await recargar(repo, tarea);
        for (final paso in tarea.steps) {
          tarea = await repo.markStep('pablo', tarea, paso.id);
        }
        await repo.completeTask('pablo', tarea);
        expect(
          (await repo.agenda('pablo', manana)).where((t) => t.id == tarea.id),
          isEmpty,
        );
        expect((await recargar(repo, tarea)).finished, true);
      },
    );

    test('desmarcar un paso devuelve la tarea a pendiente', () async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      var tarea = await tareaDeTresPasos(repo);
      for (final paso in tarea.steps) {
        tarea = await repo.markStep('pablo', tarea, paso.id);
      }
      tarea = await repo.completeTask('pablo', tarea);
      expect(tarea.status, TaskStatus.completed);

      tarea = await repo.markStep(
        'pablo',
        tarea,
        tarea.steps.first.id,
        done: false,
      );
      expect(tarea.status, TaskStatus.pending);
      expect(tarea.finished, false);
      expect(tarea.canComplete, false);
    });

    test('no se puede completar con pasos pendientes', () async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDeTresPasos(repo);
      await expectLater(
        repo.completeTask('pablo', tarea),
        throwsA(
          isA<ApiException>().having(
            (e) => e.toString(),
            'mensaje',
            contains('todos sus pasos'),
          ),
        ),
      );
      expect((await recargar(repo, tarea)).finished, false);
    });
  });

  group('lo ve quien le acompaña', () {
    test('el personal que la asignó ve el estado del alumno', () async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      var tarea = await tareaDeTresPasos(repo);
      for (final paso in tarea.steps) {
        tarea = await repo.markStep('pablo', tarea, paso.id);
      }
      await repo.completeTask('pablo', tarea);
      await repo.logout();

      await repo.login('lucia', '1234', UserRole.staff);
      final vista = (await repo.agenda(
        'pablo',
        dia,
      )).firstWhere((t) => t.id == tarea.id);
      expect(vista.finished, true);
      expect(vista.status, TaskStatus.completed);
    });

    test('el tutor ve la que se ha quedado sin terminar', () async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDeTresPasos(repo);
      await repo.markTaskNotCompleted('pablo', tarea);
      await repo.logout();

      await repo.login('familia', '1234', UserRole.parent);
      final hoy = (await repo.agenda(
        'pablo',
        dia,
      )).firstWhere((t) => t.id == tarea.id);
      expect(hoy.status, TaskStatus.notCompleted);
      // Y la ve otra vez mañana, que es donde el alumno la tendrá.
      expect(
        (await repo.agenda('pablo', manana)).where((t) => t.id == tarea.id),
        hasLength(1),
      );
    });
  });

  group('la lista del alumno lo marca', () {
    testWidgets('cada estado se distingue en la agenda', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      var tarea = await tareaDeTresPasos(repo);
      await repo.markTaskNotCompleted('pablo', tarea);
      tarea = await recargar(repo, tarea);

      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState(repository: repo);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            locale: const Locale('es', 'ES'),
            supportedLocales: const [Locale('es', 'ES')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: AgendaScreen(student: repo.currentUser!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Poner la mesa'), findsOneWidget);
      expect(find.text('La harás mañana'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });
}
