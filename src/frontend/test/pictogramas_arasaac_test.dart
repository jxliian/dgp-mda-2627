import 'dart:convert';

import 'package:autovida/app.dart';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/agenda_screen.dart';
import 'package:autovida/screens/pictogram_picker_screen.dart';
import 'package:autovida/screens/task_detail_screen.dart';
import 'package:autovida/screens/task_steps_screen.dart';
import 'package:autovida/services/arasaac.dart';
import 'package:autovida/services/demo_repository.dart';
import 'package:autovida/services/pictogram_provider.dart';
import 'package:autovida/state/app_state.dart';
import 'package:autovida/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Pictogramas de ARASAAC: se ven junto al texto, se eligen de un catálogo y,
/// cuando no se pueden traer, no rompen nada.
void main() {
  /// Respuesta de búsqueda de ARASAAC, recortada a lo que usa el cliente.
  String cuerpoDeBusqueda() => jsonEncode([
    {
      '_id': 2462,
      'keywords': [
        {'keyword': 'lavarse las manos'},
        {'keyword': 'higiene'},
      ],
    },
    {
      '_id': 1345,
      'keywords': [
        {'keyword': 'leer'},
      ],
    },
  ]);

  group('el catálogo de ARASAAC', () {
    test('busca por palabra y devuelve los pictogramas', () async {
      late Uri pedida;
      final catalogo = ArasaacCatalog(
        client: MockClient((peticion) async {
          pedida = peticion.url;
          return http.Response(
            cuerpoDeBusqueda(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final encontrados = await catalogo.search('  lavarse las manos ');

      expect(
        pedida.toString(),
        'https://api.arasaac.org/v1/pictograms/es/search/'
        '${Uri.encodeComponent('lavarse las manos')}',
      );
      expect(encontrados.map((p) => p.id), [2462, 1345]);
      expect(encontrados.first.label, 'lavarse las manos');
      expect(
        encontrados.first.imageUrl,
        'https://static.arasaac.org/pictograms/2462/2462_300.png',
      );
    });

    test('sin resultados contesta vacío, no un error', () async {
      final catalogo = ArasaacCatalog(
        client: MockClient((_) async => http.Response('Not found', 404)),
      );
      expect(await catalogo.search('xyzzy'), isEmpty);
    });

    test('una búsqueda vacía no llega a preguntar', () async {
      var peticiones = 0;
      final catalogo = ArasaacCatalog(
        client: MockClient((_) async {
          peticiones++;
          return http.Response('[]', 200);
        }),
      );
      expect(await catalogo.search('   '), isEmpty);
      expect(peticiones, 0);
    });

    test('si ARASAAC no contesta, se avisa sin bloquear', () async {
      final catalogo = ArasaacCatalog(
        client: MockClient((_) async => throw http.ClientException('sin red')),
      );
      await expectLater(
        catalogo.search('leer'),
        throwsA(
          isA<ArasaacUnavailable>().having(
            (e) => e.toString(),
            'mensaje',
            contains('Puedes guardar sin pictograma'),
          ),
        ),
      );
    });
  });

  group('el proveedor compartido', () {
    test('un mismo pictograma se pide una sola vez', () {
      final proveedor = Pictograms.compartido..olvidar();
      final primera = proveedor.imagen(2462);
      final segunda = proveedor.imagen(2462);
      final otra = proveedor.imagen(1345);

      // El mismo objeto para el mismo número: la caché de Flutter lo reconoce
      // y no vuelve a pedirlo, aunque veinte fichas lleven el mismo dibujo.
      expect(identical(primera, segunda), isTrue);
      expect(identical(primera, otra), isFalse);
      expect(
        (primera as NetworkImage).url,
        'https://static.arasaac.org/pictograms/2462/2462_300.png',
      );
    });

    test('los elementos fijos de la interfaz tienen su pictograma', () {
      for (final concepto in [
        'aula',
        'personalizacion',
        'apoyos',
        'acciones',
        'pictograms',
        'contrast',
        'talkback',
        'timebar',
        'task_mod',
        'img_pwd',
      ]) {
        expect(
          Pictograms.delInterfaz(concepto),
          isNotNull,
          reason: 'falta el pictograma de $concepto',
        );
      }
      expect(Pictograms.delInterfaz('loquesea'), isNull);
    });
  });

  group('la interfaz también lleva pictogramas', () {
    Future<AppState> abrirApp(WidgetTester tester, {UserRole? rol}) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = DemoRepository();
      addTearDown(repo.close);
      if (rol != null) await repo.login('pablo', '1234', rol);
      final state = AppState(repository: repo);
      await tester.pumpWidget(AutovidaApp(state: state));
      await tester.pumpAndSettle();
      return state;
    }

    Set<String> conceptosEnPantalla(WidgetTester tester) => tester
        .widgetList<PictogramIcon>(find.byType(PictogramIcon))
        .map((p) => p.concept)
        .toSet();

    testWidgets('la portada ofrece sus dos entradas con dibujo', (
      tester,
    ) async {
      final state = await abrirApp(tester);
      // La aplicación abre ya en la selección de aula: a la portada se llega
      // desde la cabecera.
      await tester.tap(
        find.bySemanticsLabel('AUTOVIDA. Ir a la portada de acceso'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alumno'), findsOneWidget);
      expect(find.text('Personal o Familia'), findsOneWidget);
      expect(
        conceptosEnPantalla(tester),
        containsAll(['alumno', 'personal_familia']),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('los botones de la barra llevan el suyo', (tester) async {
      final state = await abrirApp(tester, rol: UserRole.student);

      // En la agenda: elegir día, inicio y salir.
      expect(
        conceptosEnPantalla(tester),
        containsAll(['elegir_dia', 'inicio', 'salir']),
      );

      // Y al entrar en una pantalla con vuelta, la flecha de volver.
      await tester.tap(find.byTooltip('Elegir día'));
      await tester.pumpAndSettle();
      expect(conceptosEnPantalla(tester), contains('volver'));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('cada día de la semana enseña su dibujo', (tester) async {
      final state = await abrirApp(tester, rol: UserRole.student);
      await tester.tap(find.byTooltip('Elegir día'));
      await tester.pumpAndSettle();

      final dibujos = tester
          .widgetList<ContentPicture>(find.byType(ContentPicture))
          .map((c) => c.pictogramId)
          .whereType<int>()
          .toSet();
      // Todos los días llevan el suyo, también el de hoy: la serie no se
      // rompe en el día que más se mira.
      expect(dibujos.length, greaterThan(1));
      for (final id in dibujos) {
        expect(
          id,
          anyOf([for (var dia = 1; dia <= 7; dia++) Pictograms.delDia(dia)]),
        );
      }
      expect(dibujos, isNot(contains(Pictograms.delInterfaz('hoy'))));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('el pictograma se ve junto al texto', () {
    final dia = DateTime.now();

    Future<AgendaTask> tareaConDibujo(
      DemoRepository repo, {
      int? pictograma,
      int? pictogramaDelPaso,
    }) async {
      await repo.login('lucia', '1234', UserRole.staff);
      final creada = await repo.saveTask(
        'pablo',
        TaskDraft(
          title: 'Lavarse las manos',
          date: dia,
          duration: 10,
          startHour: '10:00:00',
          pictogramId: pictograma,
        ),
      );
      await repo.createTaskStep(
        creada,
        'Abre el grifo.',
        pictogramId: pictogramaDelPaso,
      );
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
      Widget pantalla,
    ) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      repo.currentUser!.access.values['stud_access_pictograms'] = true;
      final state = AppState(repository: repo);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            locale: const Locale('es', 'ES'),
            supportedLocales: const [Locale('es', 'ES')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: pantalla,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return state;
    }

    int? dibujoDe(WidgetTester tester, {int en = 0}) => tester
        .widgetList<ContentPicture>(find.byType(ContentPicture))
        .elementAt(en)
        .pictogramId;

    testWidgets('en la agenda, con el nombre de la tarea al lado', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaConDibujo(repo, pictograma: 2462);
      final state = await abrir(
        tester,
        repo,
        AgendaScreen(student: repo.currentUser!),
      );

      // La agenda de demostración trae más tareas: se mira la ficha de la
      // nuestra, que es la que lleva dibujo.
      expect(find.text(tarea.title), findsOneWidget);
      final ficha = find.ancestor(
        of: find.text(tarea.title),
        matching: find.byType(ActionTile),
      );
      final dibujo = find.descendant(
        of: ficha,
        matching: find.byType(ContentPicture),
      );
      expect(tester.widget<ContentPicture>(dibujo).pictogramId, 2462);
      // Y no revienta por no poder traer la imagen en una prueba sin red.
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('en el detalle, y el del paso manda sobre el de la tarea', (
      tester,
    ) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaConDibujo(
        repo,
        pictograma: 2462,
        pictogramaDelPaso: 1345,
      );
      final state = await abrir(
        tester,
        repo,
        TaskDetailScreen(student: repo.currentUser!, task: tarea),
      );

      // Sin iniciar la tarea se ve la tarea: su dibujo es el de la tarea.
      expect(find.text('Lavarse las manos'), findsWidgets);
      expect(dibujoDe(tester), 2462);

      await tester.ensureVisible(find.text('Empezar tarea'));
      await tester.tap(find.text('Empezar tarea'));
      await tester.pumpAndSettle();

      // Ya en el paso, manda el dibujo del paso, con su texto delante.
      expect(find.text('Abre el grifo.'), findsOneWidget);
      expect(dibujoDe(tester), 1345);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('en la lista de pasos, cada paso con el suyo', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaConDibujo(
        repo,
        pictograma: 2462,
        pictogramaDelPaso: 1345,
      );
      // La lista de pasos la abre quien acompaña al alumno.
      await repo.logout();
      await repo.login('familia', '1234', UserRole.parent);
      final state = await abrir(
        tester,
        repo,
        TaskStepsScreen.select(task: tarea, current: 0),
      );

      expect(find.textContaining('Abre el grifo.'), findsOneWidget);
      final dibujo = find.descendant(
        of: find.byType(ActionTile),
        matching: find.byType(ContentPicture),
      );
      expect(tester.widget<ContentPicture>(dibujo).pictogramId, 1345);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('sin dibujo, la tarea se ve y funciona igual', (tester) async {
      final repo = DemoRepository();
      addTearDown(repo.close);
      final tarea = await tareaConDibujo(repo);
      final state = await abrir(
        tester,
        repo,
        TaskDetailScreen(student: repo.currentUser!, task: tarea),
      );

      expect(find.text('Lavarse las manos'), findsWidgets);
      expect(dibujoDe(tester), isNull);
      expect(find.byType(ContentPicture), findsWidgets);
      expect(find.text('Empezar tarea'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });

  group('el catálogo que se consulta desde la aplicación', () {
    Future<AppState> abrirBuscador(
      WidgetTester tester,
      MockClient cliente, {
      String inicial = '',
    }) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = DemoRepository();
      await repo.login('lucia', '1234', UserRole.staff);
      final state = AppState(
        repository: repo,
        catalog: ArasaacCatalog(client: cliente),
      );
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
                    onPressed: () async {
                      final elegido = await openPage<int>(
                        context,
                        PictogramPickerScreen(initialSearch: inicial),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('elegido: $elegido')),
                        );
                      }
                    },
                    child: const Text('abrir catálogo'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('se busca por palabra y se elige un pictograma', (
      tester,
    ) async {
      final state = await abrirBuscador(
        tester,
        MockClient(
          (_) async => http.Response(
            cuerpoDeBusqueda(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      await tester.tap(find.text('abrir catálogo'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Escribe una palabra'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextField, 'Palabra que buscar'),
        'lavarse',
      );
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('lavarse las manos'), findsOneWidget);
      expect(find.text('leer'), findsOneWidget);

      await tester.tap(find.text('lavarse las manos'));
      await tester.pumpAndSettle();
      expect(find.text('elegido: 2462'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });

    testWidgets('sin resultados se dice, y sin ARASAAC se avisa', (
      tester,
    ) async {
      var fallar = false;
      final state = await abrirBuscador(
        tester,
        MockClient((_) async {
          if (fallar) throw http.ClientException('sin red');
          return http.Response('Not found', 404);
        }),
      );
      await tester.tap(find.text('abrir catálogo'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Palabra que buscar'),
        'xyzzy',
      );
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No hay pictogramas para «xyzzy»'),
        findsOneWidget,
      );

      fallar = true;
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No se ha podido consultar el catálogo'),
        findsOneWidget,
      );

      // Y se puede salir sin elegir: la tarea se guarda sin dibujo.
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('elegido: null'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  });
}
