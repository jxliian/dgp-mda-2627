import 'dart:convert';
import 'package:autovida/models/domain.dart';
import 'package:autovida/screens/accessibility_settings_menu_screen.dart';
import 'package:autovida/services/api_client.dart';
import 'package:autovida/services/repository.dart';
import 'package:autovida/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'lee ajustes anidados sin perder compatibilidad con el perfil plano',
    () {
      for (final nested in [true, false]) {
        final fields = {
          'stud_access_contrast': true,
          'stud_access_fontsize': 26,
          'stud_access_notifications': false,
          'stud_access_notice_minutes': 17,
        };
        final user = AppUser.fromJson({
          'username': 'pablo',
          if (nested) 'accessibility': fields else ...fields,
        });
        expect(user.access.flag('contrast'), true);
        expect(user.access.number('fontsize'), 26);
        expect(user.access.flag('notifications'), false);
        expect(user.access.number('notice_minutes'), 17);
        expect(user.access.knownKeys, fields.keys.toSet());
        expect(user.access.copy().knownKeys, fields.keys.toSet());
      }
    },
  );

  for (final role in [UserRole.staff, UserRole.parent]) {
    testWidgets(
      '${role.name}: consulta valores reales, guarda solo el cambio y los recupera al reabrir',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fields = {
          ...AccessSettings.defaults,
          'stud_access_contrast': true,
          'stud_access_fontsize': 26,
          'stud_access_notifications': false,
          'stud_access_notice_minutes': 17,
        };
        final actor = role == UserRole.staff ? 'lucia' : 'familia';
        final type = role == UserRole.staff ? 'staff' : 'parents';
        final writes = <Json>[];
        var extendedReads = 0;
        var ordinaryReads = 0;
        final repo = LiveRepository(
          ApiClient(
            'http://test.local',
            client: MockClient((req) async {
              Json data = {};
              if (req.url.path == '/auth/login') {
                data = {
                  'access_token': 'test',
                  'user': {'username': actor, 'role': role.name},
                };
              } else if (req.url.path == '/openapi.json') {
                data = {'paths': {}};
              } else if (req.url.path ==
                  '/student-links/$type/$actor/students') {
                final extended =
                    req.url.queryParameters['include_accessibility'] == 'true';
                if (extended) {
                  extendedReads++;
                } else {
                  ordinaryReads++;
                }
                data = {
                  'students': [
                    {
                      'username': 'pablo',
                      'full_name': 'Pablo',
                      if (extended) 'accessibility': {...fields},
                    },
                  ],
                };
              } else if (req.method == 'PUT' &&
                  req.url.path == '/users/student/pablo') {
                final changes = Map<String, dynamic>.from(
                  jsonDecode(req.body) as Map,
                );
                writes.add(changes);
                fields.addAll(changes);
              } else if (req.url.path.endsWith('/avatar-image')) {
                return http.Response('', 404);
              } else {
                fail('Petición inesperada: ${req.method} ${req.url}');
              }
              return http.Response(jsonEncode({'errorCode': 0, ...data}), 200);
            }),
          ),
        );
        await repo.login(actor, '1234', role);
        // El listado habitual sigue siendo ligero; el menú solicita los ajustes.
        final pupil = (await repo.linkedStudents(repo.currentUser!)).single;
        expect(pupil.access.knownKeys, isEmpty);
        final state = AppState(repository: repo);
        await tester.pumpWidget(
          AppScope(
            state: state,
            child: MaterialApp(
              locale: const Locale('es', 'ES'),
              supportedLocales: const [Locale('es', 'ES')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AccessibilitySettingsMenuScreen(user: pupil),
                      ),
                    ),
                    child: const Text('Abrir accesibilidad'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir accesibilidad'));
        await tester.pumpAndSettle();
        expect(find.text('Acciones'), findsNothing);
        await tester.tap(find.text('Apoyos'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Configuración propuesta:'), findsNothing);
        expect(find.text('Propuesta sin guardar'), findsNothing);
        expect(find.text('Minutos de antelación'), findsNothing);
        final contrast = find.widgetWithText(SwitchListTile, 'Alto contraste');
        expect(tester.widget<SwitchListTile>(contrast).value, true);
        await tester.tap(contrast);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Guardar'));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(writes, [
          {'stud_access_contrast': false},
        ]);
        expect(fields['stud_access_fontsize'], 26);
        expect(fields['stud_access_notifications'], false);
        expect(fields['stud_access_notice_minutes'], 17);
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Abrir accesibilidad'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Apoyos'));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(contrast).value, false);
        expect(extendedReads, 2);
        expect(
          ordinaryReads,
          2,
        ); // Listado y comprobación de asociación al guardar.
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      },
    );
  }
}
