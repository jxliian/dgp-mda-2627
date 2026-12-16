import 'dart:typed_data';

import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/screens/task_editor_screen.dart';
import 'package:autovida/screens/task_steps_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/content_images.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/profile_photos.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Imágenes de apoyo visual de las tareas (SCRUM-735) y de sus pasos
/// (SCRUM-705): quién puede ponerlas, qué archivos se aceptan, qué les pasa
/// cuando se edita alrededor y qué acaba viendo el alumno.
void main() {
  final ahora = DateTime.now();
  final dia = DateTime(ahora.year, ahora.month, ahora.day);

  /// Un PNG de un píxel: lo justo para que pase por firma y tamaño.
  Uint8List png() => Uint8List.fromList(const [
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
    0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
    0xde, 0x00, 0x00, 0x00, 0x0c, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0x00,
    0x00, 0x03, 0x01, 0x01, 0x00, 0xc9, 0xfe, 0x92,
    0xef, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e,
    0x44, 0xae, 0x42, 0x60, 0x82,
  ]);

  /// Otra imagen distinta, para comprobar que reemplazar cambia los bytes.
  Uint8List otroPng() => Uint8List.fromList([...png(), 0]);

  setUp(ContentImages.compartido.olvidar);

  /// Tarea de dos pasos puesta por el personal en la agenda de Pablo.
  Future<AgendaTask> tareaDelPersonal(DemoRepository repo) async {
    await repo.login('lucia', '1234', UserRole.staff);
    final creada = await repo.saveTask(
      'pablo',
      TaskDraft(
        title: 'Poner la mesa',
        date: dia,
        duration: 15,
        startHour: '10:00:00',
      ),
    );
    await repo.createTaskStep(creada, 'Saca los platos.');
    await repo.createTaskStep(creada, 'Pon los vasos.');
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

  Future<List<TaskStep>> pasos(DemoRepository repo, AgendaTask tarea) =>
      repo.taskSteps(tarea, student: 'pablo');

  group('la imagen de un paso (SCRUM-705)', () {
    testWidgets('el personal la sube, la reemplaza y la quita', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final paso = (await pasos(repo, tarea)).first;

      final conImagen = await repo.setTaskStepImage(
        tarea,
        paso.id,
        png(),
        'foto.png',
      );
      expect(conImagen.imageUrl, isNotNull);
      expect(await repo.contentImage(conImagen.imageUrl!), png());

      // Reemplazar deja la misma dirección con otros bytes.
      final cambiada = await repo.setTaskStepImage(
        tarea,
        paso.id,
        otroPng(),
        'otra.png',
      );
      expect(cambiada.imageUrl, conImagen.imageUrl);
      expect(await repo.contentImage(cambiada.imageUrl!), otroPng());

      final sinImagen = await repo.removeTaskStepImage(tarea, paso.id);
      expect(sinImagen.imageUrl, isNull);
      expect(sinImagen.imageAlt, isNull);
      expect(await repo.contentImage(conImagen.imageUrl!), isNull);
    });

    testWidgets('el tutor familiar la gestiona fuera del horario escolar', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('familia', '1234', UserRole.parent);
      final creada = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Recoger la ropa',
          date: dia,
          duration: 10,
          // Fuera del horario del centro, que es lo que puede el tutor.
          startHour: '18:00:00',
        ),
      );
      final paso = await repo.createTaskStep(creada, 'Dobla el pijama.');

      final conImagen = await repo.setTaskStepImage(
        creada,
        paso.id,
        png(),
        'foto.png',
      );
      expect(conImagen.imageUrl, isNotNull);
      expect(
        (await repo.removeTaskStepImage(creada, paso.id)).imageUrl,
        isNull,
      );
    });

    testWidgets('el alumno la gestiona solo con permiso de modificación', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('pablo', '1234', UserRole.student);
      final acceso = repo.currentUser!.access.values;
      acceso['stud_access_task_mod'] = true;
      final suya = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Ordenar mi cuarto',
          date: dia,
          duration: 10,
          startHour: '18:30:00',
        ),
      );
      final paso = await repo.createTaskStep(suya, 'Haz la cama.');
      expect(
        (await repo.setTaskStepImage(
          suya,
          paso.id,
          png(),
          'foto.png',
        )).imageUrl,
        isNotNull,
      );

      // Sin el permiso, ni poner ni quitar.
      acceso['stud_access_task_mod'] = false;
      await expectLater(
        repo.setTaskStepImage(suya, paso.id, png(), 'foto.png'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.removeTaskStepImage(suya, paso.id),
        throwsA(isA<ApiException>()),
      );
    });

    test('solo se aceptan PNG, JPEG o WebP de hasta 5 MB', () async {
      // Lo que vale pasa.
      expect(await prepareProfilePhoto(png()), isNotEmpty);

      // Un archivo que no es imagen, aunque se llame .png.
      await expectLater(
        prepareProfilePhoto(Uint8List.fromList('no soy una imagen'.codeUnits)),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'aviso',
            contains('PNG, JPEG o WebP'),
          ),
        ),
      );

      // Y una imagen de verdad pero demasiado grande.
      final enorme = Uint8List(5 * 1024 * 1024 + 1)
        ..setRange(0, png().length, png());
      await expectLater(
        prepareProfilePhoto(enorme),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'aviso',
            contains('5 MB'),
          ),
        ),
      );
    });

    testWidgets('sobrevive a editar la descripción, reordenar y progresar', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final primero = (await pasos(repo, tarea)).first;
      final url = (await repo.setTaskStepImage(
        tarea,
        primero.id,
        png(),
        'foto.png',
      )).imageUrl;

      // Editar su descripción.
      await repo.updateTaskStep(tarea, primero.id, description: 'Otra cosa.');
      var actual = (await pasos(
        repo,
        tarea,
      )).firstWhere((p) => p.id == primero.id);
      expect(actual.description, 'Otra cosa.');
      expect(actual.imageUrl, url);

      // Reordenar: la imagen viaja con su paso.
      final ids = (await pasos(repo, tarea)).map((p) => p.id).toList();
      await repo.reorderTaskSteps(tarea, ids.reversed.toList());
      actual = (await pasos(repo, tarea)).firstWhere((p) => p.id == primero.id);
      expect(actual.index, 1);
      expect(actual.imageUrl, url);

      // Y registrar el progreso del alumno.
      await repo.logout();
      await repo.login('pablo', '1234', UserRole.student);
      final registrado = await repo.progress(
        'pablo',
        tarea,
        stepId: primero.id,
        finished: true,
      );
      actual = registrado.steps.firstWhere((p) => p.id == primero.id);
      expect(actual.finished, isTrue);
      expect(actual.imageUrl, url);
      expect(await repo.contentImage(url!), png());
    });

    testWidgets('quitarla conserva el paso y su posición', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final segundo = (await pasos(repo, tarea))[1];
      await repo.setTaskStepImage(tarea, segundo.id, png(), 'foto.png');

      final sinImagen = await repo.removeTaskStepImage(tarea, segundo.id);
      expect(sinImagen.imageUrl, isNull);
      expect(sinImagen.description, segundo.description);
      expect(sinImagen.index, segundo.index);
      expect((await pasos(repo, tarea)).length, 2);
      expect((await pasos(repo, tarea))[1].id, segundo.id);
    });

    testWidgets('el texto alternativo nunca queda vacío', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final paso = (await pasos(repo, tarea)).first;

      // Sin indicarlo, se genera a partir del paso.
      final automatico = await repo.setTaskStepImage(
        tarea,
        paso.id,
        png(),
        'foto.png',
      );
      expect(automatico.imageAlt, 'Imagen del paso: Saca los platos.');

      // Indicando solo espacios, tampoco queda vacío.
      final enBlanco = await repo.setTaskStepImage(
        tarea,
        paso.id,
        png(),
        'foto.png',
        altText: '   ',
      );
      expect(enBlanco.imageAlt, 'Imagen del paso: Saca los platos.');

      // Y el que se indica se respeta.
      final propio = await repo.setTaskStepImage(
        tarea,
        paso.id,
        png(),
        'foto.png',
        altText: 'Los platos están en el mueble azul',
      );
      expect(propio.imageAlt, 'Los platos están en el mueble azul');
    });
  });

  group('la imagen de una tarea (SCRUM-735)', () {
    testWidgets('solo la llevan las tareas a las que se les pone', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      expect(tarea.imageUrl, isNull);
      expect(tarea.imageAlt, isNull);
      for (final paso in await pasos(repo, tarea)) {
        expect(paso.imageUrl, isNull);
      }
    });

    testWidgets('el personal la sube, la reemplaza y la quita', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);

      final alt = await repo.setTaskImage(tarea, png(), 'foto.png');
      expect(alt, 'Imagen de la tarea: Poner la mesa');
      var actual = await recargar(repo, tarea);
      expect(actual.imageUrl, isNotNull);
      expect(actual.imageAlt, alt);
      expect(await repo.contentImage(actual.imageUrl!), png());

      await repo.setTaskImage(tarea, otroPng(), 'otra.png');
      actual = await recargar(repo, tarea);
      expect(await repo.contentImage(actual.imageUrl!), otroPng());

      await repo.removeTaskImage(tarea);
      actual = await recargar(repo, tarea);
      expect(actual.imageUrl, isNull);
      expect(actual.imageAlt, isNull);
    });

    testWidgets('el tutor y el alumno con permiso también', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('familia', '1234', UserRole.parent);
      final delTutor = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Preparar la mochila',
          date: dia,
          duration: 10,
          startHour: '18:00:00',
        ),
      );
      expect(
        await repo.setTaskImage(delTutor, png(), 'foto.png'),
        'Imagen de la tarea: Preparar la mochila',
      );
      await repo.logout();

      await repo.login('pablo', '1234', UserRole.student);
      repo.currentUser!.access.values['stud_access_task_mod'] = true;
      final suya = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Ordenar mi cuarto',
          date: dia,
          duration: 10,
          startHour: '18:30:00',
        ),
      );
      expect(await repo.setTaskImage(suya, png(), 'foto.png'), isNotEmpty);
      repo.currentUser!.access.values['stud_access_task_mod'] = false;
      await expectLater(
        repo.setTaskImage(suya, png(), 'foto.png'),
        throwsA(isA<ApiException>()),
      );
    });

    testWidgets('sobrevive a editar los datos y a añadir pasos', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      await repo.setTaskImage(tarea, png(), 'foto.png');
      final url = (await recargar(repo, tarea)).imageUrl;

      await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Poner la mesa del comedor',
          date: dia,
          duration: 25,
          startHour: '10:00:00',
        ),
        previous: tarea,
      );
      var actual = await recargar(repo, tarea);
      expect(actual.title, 'Poner la mesa del comedor');
      expect(actual.imageUrl, url);

      await repo.createTaskStep(actual, 'Pon las servilletas.');
      actual = await recargar(repo, tarea);
      expect(actual.imageUrl, url);
      expect(await repo.contentImage(url!), png());
    });

    testWidgets('al borrar la tarea, su imagen se va con ella', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      await repo.setTaskImage(tarea, png(), 'foto.png');
      final url = (await recargar(repo, tarea)).imageUrl!;
      expect(await repo.contentImage(url), isNotNull);

      await repo.deleteTask('pablo', tarea);
      expect(await repo.contentImage(url), isNull);
    });
  });

  group('crear la tarea con fotos', () {
    // El caso que pidió el centro: el profesor entra en el alumno, crea la
    // tarea y en cada paso puede ponerle su dibujo de ARASAAC **y** su foto.
    // Los pasos todavía no existen mientras se escriben, así que la foto se
    // queda elegida y se sube justo detrás del alta de su paso.
    testWidgets('el profesor le pone foto a un paso mientras la crea', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('lucia', '1234', UserRole.staff);
      final state = AppState(repository: repo);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            locale: const Locale('es', 'ES'),
            supportedLocales: const [Locale('es', 'ES')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: TaskEditorScreen(
              student: AppUser(
                username: 'pablo',
                fullName: 'Pablo García',
                role: UserRole.student,
              ),
              date: dia,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre de la tarea *'),
        'Regar las plantas',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Duración (minutos) *'),
        '15',
      );
      // El personal tiene la hora obligatoria: el selector propone las 09:00,
      // dentro del horario del centro.
      await tester.tap(find.text('Elegir hora de inicio'));
      await tester.pumpAndSettle();
      // En castellano el botón del selector es «ACEPTAR».
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Siguiente: pasos'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Descripción del paso 1'),
        'Llena la regadera.',
      );
      await tester.pumpAndSettle();

      // En el paso hay los dos apoyos: el dibujo y la foto.
      expect(find.byType(PictogramField), findsOneWidget);
      final campo = find.byType(ContentImageField);
      expect(campo, findsOneWidget);

      // Elegir el archivo abre un diálogo del sistema, que una prueba no
      // puede accionar: se entrega el resultado que daría el selector.
      await tester.widget<ContentImageField>(campo).onPick(png(), 'paso.png');
      await tester.pumpAndSettle();
      // Y se ve elegida antes de guardar.
      expect(
        tester.widget<ContentImageField>(campo).bytes ??
            tester
                .widget<ContentPicture>(
                  find.descendant(
                    of: campo,
                    matching: find.byType(ContentPicture),
                  ),
                )
                .bytes,
        isNotNull,
      );

      await tester.tap(find.text('Guardar tarea'));
      await tester.pumpAndSettle();

      // La tarea existe y su paso ha quedado con la foto puesta.
      final creada = (await repo.agenda(
        'pablo',
        dia,
      )).firstWhere((t) => t.title == 'Regar las plantas');
      final guardados = await repo.taskSteps(creada, student: 'pablo');
      expect(guardados, hasLength(1));
      expect(guardados.single.description, 'Llena la regadera.');
      expect(guardados.single.imageUrl, isNotNull);
      expect(guardados.single.imageAlt, 'Imagen del paso: Llena la regadera.');
      expect(await repo.contentImage(guardados.single.imageUrl!), png());

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('entrar a los pasos desde la tarea', () {
    /// Abre el formulario de una tarea que ya existe.
    Future<AppState> abrirEditor(
      WidgetTester tester,
      DemoRepository repo,
      AgendaTask tarea,
    ) async {
      tester.view.physicalSize = const Size(1280, 960);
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
            home: TaskEditorScreen(
              student: AppUser(
                username: 'pablo',
                fullName: 'Pablo García',
                role: UserRole.student,
              ),
              date: tarea.date,
              task: tarea,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('el profesor entra y edita los pasos con su dibujo y su foto', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final state = await abrirEditor(tester, repo, tarea);

      // Antes solo se podían cambiar el título y la foto desde aquí.
      expect(find.text('Pasos de la tarea'), findsOneWidget);
      await tester.tap(find.text('Pasos de la tarea'));
      await tester.pumpAndSettle();

      // Y en los pasos están los dos apoyos visuales.
      await tester.tap(find.text('Editar paso').first);
      await tester.pumpAndSettle();
      expect(find.byType(PictogramField), findsOneWidget);
      expect(find.byType(ContentImageField), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('el tutor familiar también, en su tarea de fuera del horario', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('familia', '1234', UserRole.parent);
      final suya = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Recoger la ropa',
          date: dia,
          duration: 10,
          startHour: '18:00:00',
        ),
      );
      final state = await abrirEditor(tester, repo, suya);

      expect(find.text('Pasos de la tarea'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('el alumno, solo con permiso de modificación', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      await repo.login('pablo', '1234', UserRole.student);
      final acceso = repo.currentUser!.access.values;
      acceso['stud_access_task_mod'] = true;
      final suya = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Ordenar mi cuarto',
          date: dia,
          duration: 10,
          startHour: '18:30:00',
        ),
      );
      var state = await abrirEditor(tester, repo, suya);
      expect(find.text('Pasos de la tarea'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();

      // Sin el permiso no se le ofrece: el servidor se lo rechazaría.
      acceso['stud_access_task_mod'] = false;
      state = await abrirEditor(tester, repo, suya);
      expect(find.text('Pasos de la tarea'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('el editor de pasos', () {
    // Los dos apoyos visuales ---dibujo y foto--- están uno al lado del otro
    // en el editor. En una tableta vertical el ancho es justo, así que esto
    // vigila que no se salga ni haga falta desplazarse.
    for (final medida in [const Size(1280, 800), const Size(800, 1280)]) {
      testWidgets('con dibujo y foto cabe sin desplazarse en $medida', (
        tester,
      ) async {
        tester.view.physicalSize = medida;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = DemoRepository();
        addTearDown(repo.close);
        final tarea = await tareaDelPersonal(repo);
        final paso = (await pasos(repo, tarea)).first;
        await repo.setTaskStepImage(tarea, paso.id, png(), 'foto.png');
        await repo.updateTaskStep(tarea, paso.id, pictogramId: 2475);

        final state = AppState(repository: repo);
        await tester.pumpWidget(
          AppScope(
            state: state,
            child: MaterialApp(
              locale: const Locale('es', 'ES'),
              supportedLocales: const [Locale('es', 'ES')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: TaskStepsScreen(
                task: tarea,
                student: AppUser(
                  username: 'pablo',
                  fullName: 'Pablo García',
                  role: UserRole.student,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Editar paso').first);
        await tester.pumpAndSettle();

        expect(find.text('Editar paso'), findsWidgets);
        for (final scroll in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        )) {
          expect(
            scroll.position.maxScrollExtent,
            0,
            reason: 'El editor de pasos no debe necesitar desplazarse.',
          );
        }
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      });
    }
  });

  group('lo que ve el alumno', () {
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
      final empezar = find.text('Empezar tarea');
      if (empezar.evaluate().isNotEmpty) {
        await tester.ensureVisible(empezar);
        await tester.tap(empezar);
        await tester.pumpAndSettle();
      }
      return state;
    }

    testWidgets('la imagen del paso se ve y se anuncia con su texto', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      final paso = (await pasos(repo, tarea)).first;
      await repo.setTaskStepImage(
        tarea,
        paso.id,
        png(),
        'foto.png',
        altText: 'Los platos están en el mueble azul',
      );
      await repo.setTaskImage(tarea, otroPng(), 'tarea.png');
      await repo.logout();
      await repo.login('pablo', '1234', UserRole.student);
      repo.currentUser!.access.values['stud_access_pictograms'] = true;

      final state = await abrirTarea(tester, repo, await recargar(repo, tarea));
      await tester.pumpAndSettle();

      // Manda la del paso, no la de la tarea.
      expect(
        tester.getSemantics(find.byType(ContentPicture)).label,
        contains('Los platos están en el mueble azul'),
      );
      // Y se está pintando una imagen propia, no un pictograma.
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .any((i) => i.image is MemoryImage),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('sin imagen en el paso se enseña la de la tarea', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      await repo.setTaskImage(
        tarea,
        png(),
        'tarea.png',
        altText: 'La mesa puesta, con los platos y los vasos',
      );
      await repo.logout();
      await repo.login('pablo', '1234', UserRole.student);
      repo.currentUser!.access.values['stud_access_pictograms'] = true;

      final state = await abrirTarea(tester, repo, await recargar(repo, tarea));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byType(ContentPicture)).label,
        contains('La mesa puesta, con los platos y los vasos'),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('sin apoyos visuales, tampoco se le enseña la foto', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaDelPersonal(repo);
      await repo.setTaskImage(
        tarea,
        png(),
        'tarea.png',
        altText: 'La mesa puesta',
      );
      await repo.logout();
      await repo.login('pablo', '1234', UserRole.student);
      // La casilla «Apoyos visuales» manda sobre los dos apoyos: quien la
      // tiene apagada no ve ni dibujos ni fotos, solo el texto.
      repo.currentUser!.access.values['stud_access_pictograms'] = false;

      final state = await abrirTarea(tester, repo, await recargar(repo, tarea));
      await tester.pumpAndSettle();

      // No hay apoyo visual ninguno, y el texto del paso sigue estando.
      expect(find.byType(ContentPicture), findsNothing);
      expect(find.text('Saca los platos.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });
}
