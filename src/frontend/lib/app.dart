import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'models/domain.dart';
import 'screens/admin_screen.dart';
import 'screens/agenda_screen.dart';
import 'screens/days_screen.dart';
import 'screens/login_screen.dart';
import 'screens/staff_classes_screen.dart';
import 'screens/staff_students_screen.dart';
import 'screens/student_classes_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/app_state.dart';
import 'ui/ui.dart';
import 'ui/widgets/task_reminder_host.dart';

/// Aplicación AUTOVIDA: la selección de aulas abre primero; desde ella se
/// conserva el acceso a la portada con las dos opciones de usuario.
class AutovidaApp extends StatefulWidget {
  const AutovidaApp({super.key, this.state});

  /// Estado inyectado en las pruebas; en producción se crea aquí.
  final AppState? state;

  @override
  State<AutovidaApp> createState() => _AutovidaAppState();
}

class _AutovidaAppState extends State<AutovidaApp> {
  late final AppState state;

  bool get _estadoPropio => widget.state == null;

  @override
  void initState() {
    super.initState();
    state = widget.state ?? AppState();
    if (_estadoPropio && const bool.fromEnvironment('DEMO')) {
      state.setDemo(true);
    }
    state.loadAdultAccess();
  }

  @override
  void dispose() {
    if (_estadoPropio) state.dispose();
    super.dispose();
  }

  /// Cualquier sesión ---alumnado, profesorado o familia--- puede agrandar la
  /// letra desde sus ajustes; se multiplica por el tamaño que ya tenga
  /// configurado el sistema operativo.
  Widget _conTamanoDeLetra(BuildContext context, Widget? child) {
    final media = MediaQuery.of(context);
    // Accesibilidad: la preferencia del perfil amplía el contenido legible.
    // Los controles compartidos aplican un límite propio para que esa
    // preferencia no cambie de forma brusca columnas, cabeceras o navegación.
    // El zoom configurado en el sistema operativo sí se respeta en toda la UI.
    final factorDelPerfil = (state.display.number('fontsize') / 16).clamp(
      1.0,
      2.5,
    );
    return EscalaTextoPerfil(
      factor: factorDelPerfil,
      child: MediaQuery(
        data: media.copyWith(
          textScaler: TextScaler.linear(
            media.textScaler.scale(1) * factorDelPerfil,
          ),
        ),
        child: child!,
      ),
    );
  }

  Widget get _inicio => switch (state.user?.role) {
    // Sin sesión se entra por donde se salió: la selección de aula para el
    // alumnado y la pantalla de credenciales para el resto.
    null =>
      state.roleAfterLogout == null
          ? StudentClassesScreen(
              welcomePageBuilder: (_) => const WelcomeScreen(),
            )
          : const LoginScreen(roles: LoginScreen.perfilesDelCentro),
    // Y el alumno entra donde diga su ajuste: a sus tareas de hoy o a elegir
    // día. Lo decide el frontend; el servidor solo guarda el booleano.
    UserRole.student =>
      state.access.flag('mainpage_tasks')
          ? AgendaScreen(student: state.user!, isHomeScreen: true)
          : DaysScreen(
              selected: DateTime.now(),
              isHomeScreen: true,
              student: state.user!,
            ),
    UserRole.staff => const StaffClassesScreen(),
    UserRole.parent => const FamilyStudentsScreen(),
    UserRole.admin => const AdminScreen(),
  };

  @override
  Widget build(BuildContext context) => AppScope(
    state: state,
    child: AnimatedBuilder(
      animation: state,
      builder: (context, _) => MaterialApp(
        // Un acceso público puede haber sustituido la ruta raíz. Al entrar o
        // salir, la nueva identidad reconstruye la pila con su inicio correcto.
        key: ValueKey((
          state.sessionVersion,
          state.user?.role,
          state.user?.username,
        )),
        title: 'Autovida',
        debugShowCheckedModeBanner: false,
        locale: const Locale('es', 'ES'),
        supportedLocales: const [Locale('es', 'ES')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(state.display, personalized: true),
        builder: _conTamanoDeLetra,
        home: TaskReminderHost(
          key: ValueKey((state.sessionVersion, state.user?.username)),
          state: state,
          child: _inicio,
        ),
      ),
    ),
  );
}
