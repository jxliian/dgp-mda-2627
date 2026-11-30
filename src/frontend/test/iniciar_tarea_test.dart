import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/widgets/task_countdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Al iniciar una tarea aparecen el primer paso y el tiempo que queda.
void main() {
  final dia = DateTime.now();

  /// Tarea de dos pasos en la agenda de Pablo, puesta por el personal.
  Future<AgendaTask> tareaDePasos(
    DemoRepository repo, {
    int duracion = 15,
  }) async {
    await repo.login('lucia', '1234', UserRole.staff);
    final creada = await repo.saveTask(
      'pablo',
      TaskDraft(
        title: 'Poner la mesa',
        date: dia,
        duration: duracion,
        startHour: '10:00:00',
      ),
    );
    for (final texto in ['Saca los platos.', 'Pon los vasos.']) {
      await repo.createTaskStep(creada, texto);
    }
    await repo.logout();
    await repo.login('pablo', '1234', UserRole.student);
    return (await repo.agenda(
      'pablo',
      dia,
    )).firstWhere((t) => t.id == creada.id);
  }

  Future<AppState> abrir(
    WidgetTester tester,
    DemoRepository repo,
    AgendaTask tarea, {
    Size tamano = const Size(1280, 1024),
  }) async {
    tester.view.physicalSize = tamano;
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
    return state;
  }

  Future<void> pulsar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester, AppState state) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  }

  testWidgets('la tarea se abre sin paso y con el tiempo entero', (
    tester,
  ) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    final state = await abrir(tester, repo, tarea);

    // Todavía no es un paso: es la tarea, con su botón de empezar.
    expect(find.text('¿Qué hay que hacer?'), findsOneWidget);
    expect(find.textContaining('Paso 1 de 2'), findsNothing);
    expect(find.text('Empezar tarea'), findsOneWidget);

    // Y el temporizador, con los quince minutos sin gastar.
    final aro = find.byType(TaskCountdown);
    expect(aro, findsOneWidget);
    expect(tester.widget<TaskCountdown>(aro).showTime, true);
    expect(find.text('15:00'), findsOneWidget);
    expect(find.text('Pausar tarea'), findsNothing);

    await cerrar(tester, state);
  });

  testWidgets('el aro está aunque el alumno no lleve el tiempo en números', (
    tester,
  ) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    repo.currentUser!.access.values['stud_access_timebar'] = false;
    final state = await abrir(tester, repo, tarea);

    // Toda tarea tiene duración, así que el aro no depende del ajuste: lo que
    // el ajuste quita es la cifra de dentro.
    final aro = find.byType(TaskCountdown);
    expect(aro, findsOneWidget);
    expect(tester.widget<TaskCountdown>(aro).showTime, false);
    expect(find.text('15:00'), findsNothing);
    expect(find.text('Empezar tarea'), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('al iniciarla aparece el primer paso con el tiempo al lado', (
    tester,
  ) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    final state = await abrir(tester, repo, tarea);

    await pulsar(tester, 'Empezar tarea');

    // El primer paso de la lista, y el reloj corriendo junto a él.
    expect(find.text('Paso 1 de 2'), findsOneWidget);
    expect(find.text('Saca los platos.'), findsOneWidget);
    expect(find.text('Pon los vasos.'), findsNothing);
    expect(find.text('En curso'), findsOneWidget);
    expect(find.byType(TaskCountdown), findsOneWidget);
    expect(find.text('Empezar tarea'), findsNothing);

    // El reloj va dentro de la tarjeta del paso, no en la cabecera.
    expect(
      find.descendant(
        of: find.byType(Card),
        matching: find.byType(TaskCountdown),
      ),
      findsOneWidget,
    );

    // Y queda guardado en el servidor, no solo en la pantalla.
    final guardada = (await repo.agenda(
      'pablo',
      dia,
    )).firstWhere((t) => t.id == tarea.id);
    expect(guardada.status, TaskStatus.inProgress);
    expect(guardada.startedAt, isNotNull);
    expect(guardada.remainingSeconds, 15 * 60);

    await cerrar(tester, state);
  });

  testWidgets('se pausa y se reanuda desde el propio reloj', (tester) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    final state = await abrir(tester, repo, tarea);
    await pulsar(tester, 'Empezar tarea');

    await pulsar(tester, 'Pausar tarea');
    expect(find.text('Pausada'), findsOneWidget);
    expect(find.text('En pausa'), findsOneWidget);
    expect(find.text('Reanudar tarea'), findsOneWidget);
    expect(find.text('Pausar tarea'), findsNothing);
    expect(
      (await repo.agenda(
        'pablo',
        dia,
      )).firstWhere((t) => t.id == tarea.id).status,
      TaskStatus.paused,
    );

    // El paso sigue a la vista mientras está parada.
    expect(find.text('Paso 1 de 2'), findsOneWidget);

    await pulsar(tester, 'Reanudar tarea');
    expect(find.text('En curso'), findsOneWidget);
    expect(find.text('Pausar tarea'), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('sin temporizador en la tarea no hay reloj ni que empezar', (
    tester,
  ) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    // El servidor dice que esta tarea no lleva reloj.
    final sinReloj = AgendaTask.fromJson({
      ...tarea.toJson(),
      'has_timer': false,
    });
    final state = await abrir(tester, repo, sinReloj);

    expect(find.byType(TaskCountdown), findsNothing);
    expect(find.text('Empezar tarea'), findsNothing);
    // Y, sin nada que iniciar, el paso se ve desde el principio.
    expect(find.text('Paso 1 de 2'), findsOneWidget);
    expect(find.text('He hecho este paso'), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('si no da tiempo, el servidor no la arranca y se avisa', (
    tester,
  ) async {
    final repo = _ServidorSinHueco();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    final state = await abrir(tester, repo, tarea);

    await pulsar(tester, 'Empezar tarea');
    expect(find.textContaining('te toca la siguiente tarea'), findsOneWidget);
    expect(find.text('Paso 1 de 2'), findsNothing);
    expect(find.text('Empezar tarea'), findsOneWidget);

    await cerrar(tester, state);
  });

  testWidgets('quien acompaña ve el paso sin iniciar nada', (tester) async {
    final repo = DemoRepository();
    addTearDown(repo.close);
    final tarea = await tareaDePasos(repo);
    await repo.logout();
    await repo.login('familia', '1234', UserRole.parent);
    final state = await abrir(tester, repo, tarea);

    expect(find.text('Empezar tarea'), findsNothing);
    expect(find.byType(TaskCountdown), findsNothing);
    expect(find.text('Paso 1 de 2'), findsOneWidget);

    await cerrar(tester, state);
  });
}

/// Un servidor que se niega a arrancar la tarea porque su tiempo se solapa con
/// la siguiente: la deja pendiente y contesta `skipped`.
class _ServidorSinHueco extends DemoRepository {
  @override
  Future<TaskRun> resumeTask(String student, AgendaTask task) async =>
      TaskRun(task: task, skipped: true);
}
