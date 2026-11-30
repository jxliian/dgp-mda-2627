import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:autovida/ui/widgets/task_countdown.dart';
import 'package:flutter_test/flutter_test.dart';

/// Al abrir una tarea solo se muestra el primer paso; se avanza con botones.
void main() {
  AgendaTask tareaConPasos(String creador) => AgendaTask(
    id: 900,
    title: 'Poner la mesa',
    date: DateTime.now(),
    duration: 15,
    creator: creador,
    startHour: '13:00:00',
    steps: [
      TaskStep(
        id: 1,
        title: 'Saca los platos',
        description: 'Coge tres platos del armario.',
        index: 0,
      ),
      TaskStep(
        id: 2,
        title: 'Pon los cubiertos',
        description: 'Tenedor a la izquierda, cuchillo a la derecha.',
        index: 1,
      ),
      TaskStep(
        id: 3,
        title: 'Pon los vasos',
        description: 'Un vaso para cada sitio.',
        index: 2,
      ),
    ],
  );

  /// Cuánto habría que desplazar la pantalla para verla entera.
  double desplazamiento(WidgetTester tester) {
    var sobra = 0.0;
    for (final st in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      if (st.position.hasContentDimensions &&
          st.position.maxScrollExtent > sobra) {
        sobra = st.position.maxScrollExtent;
      }
    }
    return sobra;
  }

  Future<AppState> abrir(
    WidgetTester tester,
    AgendaTask tarea, {
    Size tamano = const Size(1280, 960),
    UserRole role = UserRole.student,
    DemoRepository? repository,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = repository ?? DemoRepository();
    await repo.login(
      switch (role) {
        UserRole.parent => 'familia',
        UserRole.staff => 'lucia',
        _ => 'pablo',
      },
      '1234',
      role,
    );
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

  testWidgets('el alumno solo tiene dos botones, del mismo tamaño', (
    tester,
  ) async {
    final state = await abrir(tester, tareaConPasos('lucia'));

    // Sin iniciar, lo que se ve es la tarea y el botón de empezar.
    expect(find.text('¿Qué hay que hacer?'), findsOneWidget);
    expect(find.textContaining('Paso 1 de 3'), findsNothing);
    expect(find.text('Empezar tarea'), findsOneWidget);
    expect(find.byType(TaskCountdown), findsOneWidget);

    // Recorrer y gestionar los pasos no es cosa suya: estorba.
    for (final sobra in [
      'Paso anterior',
      'Siguiente paso',
      'Ver los pasos',
      'Pasos de la tarea',
      'He terminado la tarea',
      'He hecho este paso',
    ]) {
      expect(find.text(sobra), findsNothing, reason: '$sobra sigue ahí');
    }

    // Las dos que quedan, una al lado de la otra y del mismo tamaño: si una se
    // ve más grande, deja de ser una elección.
    final hecho = find.widgetWithText(FilledButton, 'Empezar tarea');
    final noPuedo = find.widgetWithText(OutlinedButton, 'Hoy no he podido');
    expect(hecho, findsOneWidget);
    expect(noPuedo, findsOneWidget);
    expect(tester.getSize(hecho), tester.getSize(noPuedo));
    expect(tester.getSize(hecho).height, greaterThanOrEqualTo(72));
    expect(tester.getTopLeft(hecho).dy, tester.getTopLeft(noPuedo).dy);
    expect(
      tester.getTopLeft(noPuedo).dx,
      lessThan(tester.getTopLeft(hecho).dx),
    );

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('quien acompaña recorre los pasos y abre la lista', (
    tester,
  ) async {
    final state = await abrir(
      tester,
      tareaConPasos('lucia'),
      role: UserRole.parent,
    );

    expect(find.textContaining('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Saca los platos'), findsOneWidget);
    expect(find.text('Coge tres platos del armario.'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Paso anterior'),
          )
          .onPressed,
      isNull,
    );
    // Marcar los pasos y terminar la tarea son cosa del alumno.
    expect(find.text('He terminado la tarea'), findsNothing);
    expect(find.text('He hecho este paso'), findsNothing);
    expect(find.text('Hoy no he podido'), findsNothing);
    // Los demás pasos no se enseñan de entrada.
    expect(find.textContaining('Tenedor a la izquierda'), findsNothing);
    expect(find.text('Ver los pasos'), findsOneWidget);

    await tester.tap(find.text('Siguiente paso'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paso 2 de 3'), findsOneWidget);
    expect(find.textContaining('Tenedor a la izquierda'), findsOneWidget);
    expect(find.text('Saca los platos'), findsNothing);
    await tester.tap(find.text('Paso anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Saca los platos'), findsOneWidget);

    await tester.tap(find.text('Ver los pasos'));
    await tester.pumpAndSettle();
    expect(find.text('Pasos de la tarea'), findsOneWidget);
    await tester.tap(find.text('Paso 3: Pon los vasos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Pon los vasos'), findsOneWidget);
    expect(find.text('Siguiente paso'), findsNothing);
    expect(find.text('He terminado la tarea'), findsNothing);
    expect(find.text('Volver a las tareas'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('un solo paso muestra su título y descripción', (tester) async {
    final multiple = tareaConPasos('lucia');
    // Con la sesión de quien acompaña, que ve el paso sin iniciar la tarea.
    final state = await abrir(
      tester,
      multiple.withProgress([multiple.steps.first]),
      role: UserRole.parent,
    );
    expect(find.text('Paso 1 de 1'), findsOneWidget);
    expect(find.text('Saca los platos'), findsOneWidget);
    expect(find.text('Coge tres platos del armario.'), findsOneWidget);
    expect(find.text('¿Qué hay que hacer?'), findsNothing);
    expect(find.text('Paso anterior'), findsNothing);
    expect(find.text('Siguiente paso'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  for (final role in [UserRole.student, UserRole.parent, UserRole.staff]) {
    testWidgets(
      '${role.name}: respuestas reales sin título avanzan paso a paso en móvil',
      (tester) async {
        final task = AgendaTask.fromJson({
          'task_id': 900,
          'task_title': 'Mi actividad',
          'task_date': isoDate(DateTime.now()),
          'task_duration': 15,
          'task_creator': 'lucia',
          'task_start_hour': '13:00:00',
          'steps': [
            {
              'step_id': 7,
              'step_description': 'Preparar el material.',
              'step_index': 0,
              'step_finished': false,
            },
            {
              'step_id': 8,
              'step_description': 'Guardar el material.',
              'step_index': 1,
              'step_finished': false,
            },
          ],
        });
        final state = await abrir(
          tester,
          task,
          tamano: const Size(390, 844),
          role: role,
          repository: _ReadOnlyStepsRepository(),
        );
        if (role == UserRole.student) {
          // El alumno ve el paso al poner la tarea en marcha.
          expect(find.text('Paso 1'), findsNothing);
          await tester.ensureVisible(find.text('Empezar tarea'));
          await tester.tap(find.text('Empezar tarea'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Paso 1'), findsOneWidget);
        expect(find.text('Preparar el material.'), findsOneWidget);
        expect(find.text('Guardar el material.'), findsNothing);
        final next = find.text('Siguiente paso');
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.text('Paso 2 de 2'), findsOneWidget);
        expect(find.text('Paso 2'), findsOneWidget);
        expect(find.text('Guardar el material.'), findsOneWidget);
        expect(find.text('Preparar el material.'), findsNothing);
        expect(find.text('Siguiente paso'), findsNothing);
        expect(find.text('He terminado la tarea'), findsNothing);
        expect(find.text('Volver a las tareas'), findsOneWidget);
        final previous = find.text('Paso anterior');
        if (role == UserRole.student) {
          // Sin flechas en la pantalla del alumno: para atrás no se vuelve.
          expect(previous, findsNothing);
        } else {
          await tester.ensureVisible(previous);
          await tester.tap(previous);
          await tester.pumpAndSettle();
          expect(find.text('Preparar el material.'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      },
    );
  }

  // La tarea por pasos y su lista son las dos únicas pantallas del alumno a
  // las que no se llega con los datos de demostración, que traen tareas de un
  // solo paso: por eso se miden aquí y no en sin_scroll_test.
  for (final tamano in [const Size(1280, 800), const Size(800, 1280)]) {
    final nombre = '${tamano.width.toInt()}x${tamano.height.toInt()}';
    testWidgets('los pasos caben en una tablet de $nombre', (tester) async {
      var state = await abrir(tester, tareaConPasos('lucia'), tamano: tamano);
      expect(tester.takeException(), isNull);
      expect(desplazamiento(tester), 0, reason: 'El paso 1 no cabe en $nombre');
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();

      state = await abrir(
        tester,
        tareaConPasos('lucia'),
        tamano: tamano,
        role: UserRole.parent,
      );
      await tester.tap(find.text('Ver los pasos'));
      await tester.pumpAndSettle();
      expect(find.text('Pasos de la tarea'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        desplazamiento(tester),
        0,
        reason: 'La lista de pasos no cabe en $nombre',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }

  testWidgets('la insignia dice quién ha puesto la tarea', (tester) async {
    var state = await abrir(tester, tareaConPasos('lucia'));
    expect(find.text('Creada por el profesor'), findsOneWidget);
    expect(find.text('Hoy'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();

    state = await abrir(tester, tareaConPasos('pablo'));
    expect(find.text('Creada por mí'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });
}

/// Un servidor que solo lee: ni guarda progreso ni sabe de temporizadores, así
/// que el reloj de la tarea vive en el propio dispositivo.
class _ReadOnlyStepsRepository extends DemoRepository {
  @override
  bool get canTrackProgress => false;
  @override
  bool get canTimeTasks => false;
}
