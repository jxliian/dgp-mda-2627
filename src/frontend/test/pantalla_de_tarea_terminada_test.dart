import 'package:autovida/app.dart';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/task_done_screen.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Al completar una tarea el refuerzo positivo ocupa una pantalla entera, y de
/// ahí se vuelve solo a la lista, colocada en la siguiente tarea sin hacer.
void main() {
  void prepararTablet(WidgetTester tester) {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> abrirSola(
    WidgetTester tester,
    Widget pantalla, {
    AppState? state,
  }) async {
    prepararTablet(tester);
    final app = MaterialApp(
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: pantalla,
    );
    await tester.pumpWidget(
      state == null ? app : AppScope(state: state, child: app),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('la pantalla del mensaje', () {
    testWidgets('dice qué se ha terminado y qué toca después', (tester) async {
      final state = AppState(repository: DemoRepository());
      await abrirSola(
        tester,
        const TaskDoneScreen(task: 'Poner la mesa', next: 'Regar las plantas'),
        state: state,
      );

      // Es una pantalla, no una ventanita emergente encima de la tarea.
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('¡Muy bien!'), findsOneWidget);
      expect(find.text('¡Tarea terminada!'), findsOneWidget);
      expect(
        find.textContaining('Has terminado «Poner la mesa»'),
        findsOneWidget,
      );
      expect(
        find.textContaining('La siguiente es «Regar las plantas»'),
        findsOneWidget,
      );
      expect(find.text('Ir a mis tareas'), findsOneWidget);
      expect(find.textContaining('Vuelves a tus tareas'), findsOneWidget);

      // El botón es de tablet: alto de sobra para un dedo.
      expect(
        tester
            .getSize(find.widgetWithText(FilledButton, 'Ir a mis tareas'))
            .height,
        greaterThanOrEqualTo(72),
      );

      await tester.pump(TaskDoneScreen.espera);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('sin más tareas el mensaje lo dice', (tester) async {
      final state = AppState(repository: DemoRepository());
      await abrirSola(
        tester,
        const TaskDoneScreen(task: 'Poner la mesa'),
        state: state,
      );
      expect(
        find.textContaining('No te queda ninguna tarea para hoy'),
        findsOneWidget,
      );
      await tester.pump(TaskDoneScreen.espera);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('se va sola pasado el tiempo, y el botón no espera', (
      tester,
    ) async {
      final state = AppState(repository: DemoRepository());
      prepararTablet(tester);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            locale: const Locale('es', 'ES'),
            supportedLocales: const [Locale('es', 'ES')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TaskDoneScreen(
                          task: 'Poner la mesa',
                          wait: Duration(seconds: 2),
                        ),
                      ),
                    ),
                    child: const Text('abrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vuelve sola al agotarse la espera.
      await tester.tap(find.text('abrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('¡Tarea terminada!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('¡Tarea terminada!'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);

      // Y el botón hace lo mismo sin agotar la espera.
      await tester.tap(find.text('abrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Ir a mis tareas'));
      await tester.pumpAndSettle();
      expect(find.text('¡Tarea terminada!'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('desde la tarea hasta la lista', () {
    testWidgets('al completar se ve el mensaje y se vuelve a la lista en la '
        'siguiente tarea sin hacer', (tester) async {
      prepararTablet(tester);
      final repo = DemoRepository();
      await repo.login('pablo', '1234', UserRole.student);
      final state = AppState(repository: repo);
      await tester.pumpWidget(AutovidaApp(state: state));
      await tester.pumpAndSettle();

      // La agenda de demostración trae varias tareas del día.
      final deHoy = await repo.agenda('pablo', DateTime.now());
      expect(deHoy.length, greaterThan(1));
      final primera = deHoy.first;
      final siguiente = deHoy.firstWhere((t) => t.id != primera.id);

      await tester.tap(find.text(primera.title).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Empezar tarea'));
      await tester.tap(find.text('Empezar tarea'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('He terminado la tarea'));
      await tester.tap(find.text('He terminado la tarea'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('¡Tarea terminada!'), findsOneWidget);
      expect(
        find.textContaining('Has terminado «${primera.title}»'),
        findsOneWidget,
      );
      expect(
        find.textContaining('La siguiente es «${siguiente.title}»'),
        findsOneWidget,
      );

      // Al agotarse la espera vuelve a la lista, no a la tarea siguiente.
      await tester.pump(TaskDoneScreen.espera);
      await tester.pumpAndSettle();
      expect(find.text('Mis tareas'), findsOneWidget);
      expect(find.text('He terminado la tarea'), findsNothing);

      // Y la siguiente sin hacer queda señalada.
      expect(find.bySemanticsLabel('Tu siguiente tarea'), findsOneWidget);
      expect(find.text(siguiente.title), findsWidgets);
      expect(
        (await repo.agenda(
          'pablo',
          DateTime.now(),
        )).firstWhere((t) => t.id == primera.id).finished,
        true,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('la última tarea del día no señala ninguna siguiente', (
      tester,
    ) async {
      prepararTablet(tester);
      final repo = DemoRepository();
      await repo.login('pablo', '1234', UserRole.student);
      // Todas hechas menos una: al terminarla no queda ninguna por delante.
      final deHoy = await repo.agenda('pablo', DateTime.now());
      final ultima = deHoy.first;
      for (final tarea in deHoy.where((t) => t.id != ultima.id)) {
        var actual = tarea;
        for (final paso in tarea.steps) {
          actual = await repo.markStep('pablo', actual, paso.id);
        }
        await repo.completeTask('pablo', actual);
      }
      final state = AppState(repository: repo);
      await tester.pumpWidget(AutovidaApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text(ultima.title).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Empezar tarea'));
      await tester.tap(find.text('Empezar tarea'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('He terminado la tarea'));
      await tester.tap(find.text('He terminado la tarea'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.textContaining('No te queda ninguna tarea para hoy'),
        findsOneWidget,
      );

      await tester.pump(TaskDoneScreen.espera);
      await tester.pumpAndSettle();
      expect(find.text('Mis tareas'), findsOneWidget);
      expect(find.bySemanticsLabel('Tu siguiente tarea'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });
}
