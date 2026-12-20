// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// controles táctiles amplios, diseño responsive para tablets, evitar scroll
// y desplazamientos innecesarios, mantener coherencia, reutilizar componentes
// y usar pictogramas ARASAAC desde el catálogo compartido.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'dart:async';

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'student_classes_screen.dart';
import 'welcome_screen.dart';

/// Icono asociado a cada perfil del centro.
IconData roleIcon(UserRole role) => switch (role) {
  UserRole.student => Icons.backpack_outlined,
  UserRole.staff => Icons.supervisor_account_outlined,
  UserRole.parent => Icons.family_restroom_outlined,
  UserRole.admin => Icons.admin_panel_settings_outlined,
};

/// Pantalla de credenciales.
///
/// Los perfiles del centro comparten usuario y contraseña; el frontend prueba
/// los roles permitidos por esta ruta, sin pedir que la persona elija uno.
/// El alumnado llega desde el directorio y solo introduce su contraseña.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.roles = perfilesDelCentro, this.student});

  /// Roles permitidos en esta ruta. En acceso al centro se prueban en orden
  /// hasta autenticar; el formulario no pide elegir uno.
  final List<UserRole> roles;

  /// Alumno elegido en el directorio de fotos. Fija perfil y usuario.
  final AppUser? student;

  /// Personal, familias y dirección comparten pantalla: son las mismas
  /// credenciales y cambia solo el perfil que se elige arriba.
  static const perfilesDelCentro = [
    UserRole.staff,
    UserRole.parent,
    UserRole.admin,
  ];

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _errorInesperadoCentro =
      'Error inesperado. Comprueba la conexión e inténtalo de nuevo.';
  static const _anchoFormularioCentro = 760.0;
  static const _anchoConTeclado = 1500.0;

  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  late UserRole role;
  bool entrando = false;
  bool _falloAccesoAlumno = false;
  bool _botonRecuperado = false;
  Timer? _temporizadorFallo;
  bool _falloAccesoCentro = false;
  Timer? _temporizadorFalloCentro;
  bool ocultarContrasena = true;
  String? error;
  bool _modoAlumnoCargado = false;
  bool _cargandoModoAlumno = false;
  bool _alumnoUsaImagenes = false;
  bool _solicitudModoIniciada = false;
  String? _errorModoAlumno;
  List<PasswordLoginImage> _imagenesContrasena = const [];
  int _simbolosDisponibles = maxPictogramasVisiblesContrasena;
  int _longitudContrasena = maxContrasenaAlumno;

  bool get esAlumno => role == UserRole.student;
  bool get _ajustarTeclado =>
      esAlumno && widget.student != null && _alumnoUsaImagenes;
  bool get _puedeEnviar =>
      !esAlumno ||
      ((_modoAlumnoCargado || widget.student == null) &&
          _errorModoAlumno == null &&
          password.text.isNotEmpty &&
          (!_modoAlumnoCargado && widget.student == null ||
              password.text.length == _longitudContrasena) &&
          studentPasswordSymbolsError(password.text, _simbolosDisponibles) ==
              null);
  void _cambioContrasena() => setState(() {
    error = null;
    _botonRecuperado = false;
  });

  void _cambioCredencialesCentro() {
    if (error == null) return;
    setState(() => error = null);
  }

  /// Mantiene el formulario de personal bloqueado brevemente tras un fallo.
  /// El aviso tiene un espacio fijo reservado para no desplazar sus controles.
  void _bloquearAccesoCentro({String? mensaje}) {
    _temporizadorFalloCentro?.cancel();
    setState(() {
      error = mensaje;
      entrando = false;
      _falloAccesoCentro = true;
    });
    _temporizadorFalloCentro = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _falloAccesoCentro = false);
    });
  }

  void _mostrarFalloAcceso() {
    _temporizadorFallo?.cancel();
    setState(() {
      password.clear();
      error = null;
      _falloAccesoAlumno = true;
      _botonRecuperado = false;
      entrando = false;
    });
    _temporizadorFallo = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _falloAccesoAlumno = false;
          _botonRecuperado = true;
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    role = widget.student != null ? UserRole.student : widget.roles.first;
    username.text = widget.student?.username ?? '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.student != null && !_solicitudModoIniciada) {
      _solicitudModoIniciada = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cargarModoAccesoAlumno();
      });
    }
  }

  /// Consulta el modo de acceso de la ficha seleccionada o del usuario escrito.
  Future<void> _cargarModoAccesoAlumno([String? usuario]) async {
    final nombre = usuario ?? widget.student!.username;
    setState(() {
      _cargandoModoAlumno = true;
      _errorModoAlumno = null;
    });
    try {
      final repositorio = AppScope.of(context).repository;
      final modo = await repositorio.studentLoginSettings(nombre);
      final usaImagenes = modo.imagePassword;
      final imagenes = usaImagenes
          ? await repositorio.passwordImages()
          : const <PasswordLoginImage>[];
      if (usaImagenes &&
          List.generate(
            modo.visibleImages,
            (id) => id,
          ).any((id) => !imagenes.any((image) => image.id == id))) {
        throw const ApiException(
          'Faltan pictogramas del conjunto de acceso. Pide ayuda al administrador.',
        );
      }
      if (!mounted) return;
      setState(() {
        _alumnoUsaImagenes = usaImagenes;
        _imagenesContrasena = imagenes;
        _simbolosDisponibles = modo.visibleImages;
        _longitudContrasena = modo.passwordLength;
        _modoAlumnoCargado = true;
        _cargandoModoAlumno = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _errorModoAlumno = e.toString();
        _cargandoModoAlumno = false;
      });
    }
  }

  @override
  void dispose() {
    _temporizadorFallo?.cancel();
    _temporizadorFalloCentro?.cancel();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> entrar() async {
    if (!esAlumno) {
      final validacionUsuario = usernameError(username.text);
      final validacionContrasena = passwordError(password.text);
      if (validacionUsuario != null || validacionContrasena != null) {
        // Se informa en una sola zona reservada para que los errores no creen
        // mensajes pequeños bajo cada campo ni desplacen el formulario.
        late final String mensaje;
        if (validacionUsuario != null && validacionContrasena != null) {
          if (username.text.trim().isEmpty && password.text.isEmpty) {
            mensaje = 'Introduce tu usuario y tu contraseña.';
          } else {
            mensaje = 'Revisa el usuario y la contraseña.';
          }
        } else if (validacionUsuario != null) {
          mensaje = validacionUsuario;
        } else {
          mensaje = validacionContrasena!;
        }
        setState(() {
          error = mensaje;
        });
        return;
      }
    }
    // Si el alumno escribe su usuario, primero se consulta su modo de acceso.
    if (esAlumno && widget.student == null && !_modoAlumnoCargado) {
      if (!form.currentState!.validate()) return;
      await _cargarModoAccesoAlumno(username.text.trim());
      if (!mounted || _errorModoAlumno != null) return;
      if (_alumnoUsaImagenes) {
        setState(() {
          password.clear();
          error = 'Entras con dibujos: elige tus animales.';
        });
        return;
      }
    }
    if (esAlumno && !_modoAlumnoCargado) return;
    if (esAlumno && password.text.isEmpty) {
      setState(() => error = 'Introduce tu contraseña.');
      return;
    }
    if (esAlumno && password.text.length != _longitudContrasena) {
      setState(
        () => error = _alumnoUsaImagenes
            ? 'La secuencia debe tener exactamente $_longitudContrasena '
                  '${_longitudContrasena == 1 ? 'imagen' : 'imágenes'}.'
            : 'La contraseña debe tener exactamente $_longitudContrasena '
                  '${_longitudContrasena == 1 ? 'dígito' : 'dígitos'}.',
      );
      return;
    }
    if (esAlumno) {
      final symbolError = studentPasswordSymbolsError(
        password.text,
        _simbolosDisponibles,
      );
      if (symbolError != null) {
        setState(() => error = symbolError);
        return;
      }
    }
    if (!form.currentState!.validate()) return;
    setState(() {
      entrando = true;
      error = null;
      _falloAccesoAlumno = false;
    });
    try {
      await _iniciarSesionConRoles();
      password.clear();
      if (mounted) goHome(context);
    } on Object catch (e) {
      if (!mounted) return;
      if (esAlumno && e is ApiException && e.code == 1001) {
        _mostrarFalloAcceso();
        return;
      }
      if (!esAlumno && e is ApiException && e.code == 1001) {
        _bloquearAccesoCentro(mensaje: 'Usuario o contraseña incorrectos.');
        return;
      }
      if (!esAlumno) {
        _bloquearAccesoCentro(mensaje: _errorInesperadoCentro);
      } else {
        setState(() => entrando = false);
      }
      await showAppErrorDialog(
        context,
        title: 'No se pudo iniciar sesión',
        message: _mensajeErrorAcceso(e),
        actionLabel: 'Volver al inicio',
        onAction: () => goHome(context),
      );
    }
  }

  /// El endpoint actual requiere un rol. Para no pedirlo a la persona,
  /// intentamos los roles permitidos por esta ruta y solo avanzamos ante
  /// credenciales incorrectas; errores de conexión u otros errores se muestran
  /// inmediatamente.
  Future<void> _iniciarSesionConRoles() async {
    final app = AppScope.of(context);
    final roles = esAlumno
        ? [role]
        : widget.roles.where((candidate) => candidate != UserRole.student);
    ApiException? errorCredenciales;
    for (final candidate in roles) {
      try {
        await app.login(username.text.trim(), password.text, candidate);
        return;
      } on ApiException catch (exception) {
        if (exception.code != 1001) rethrow;
        errorCredenciales = exception;
      }
    }
    throw errorCredenciales ??
        const ApiException('Usuario o contraseña incorrectos', code: 1001);
  }

  String _mensajeErrorAcceso(Object error) {
    if (error is ApiException && error.message.trim().isNotEmpty) {
      return error.message;
    }
    return 'Ha ocurrido un error inesperado al iniciar sesión. Comprueba la conexión e inténtalo de nuevo.';
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title:
        _ajustarTeclado &&
            (MediaQuery.sizeOf(context).width < Pantalla.media ||
                MediaQuery.sizeOf(context).height < 500)
        ? 'Contraseña'
        : esAlumno && widget.student != null
        ? 'Hola ${widget.student!.displayName}, introduce tu contraseña'
        : esAlumno
        ? 'Introduce tu contraseña'
        : 'Iniciar sesión',
    subtitle: null,
    headerAvatar: esAlumno && widget.student != null
        ? UserAvatar(
            user: widget.student!,
            size: _ajustarTeclado && MediaQuery.sizeOf(context).height < 500
                ? 40
                : 64,
          )
        : esAlumno
        ? null
        : const BrandLogo(),
    onHeaderPressed: esAlumno ? null : _volverALaPortada,
    headerActionLabel: 'Iniciar sesión. Ir a la portada de acceso',
    centerHeader: !esAlumno || widget.student != null,
    showBackButton: esAlumno,
    actions: esAlumno
        ? const []
        : [
            AccessRouteButton(
              accessibleLabel: 'Volver a la selección de aulas de alumno',
              concept: 'alumno',
              icon: Icons.backpack_outlined,
              onPressed: _irALaSeleccionDeAulas,
            ),
          ],
    maxContentWidth: esAlumno ? _anchoConTeclado : Medidas.anchoMaximo,
    fitContentToViewport: _ajustarTeclado,
    backButtonHeight: _ajustarTeclado ? 48 : 76,
    child: _ajustarTeclado
        ? _formulario(ajustar: true)
        : Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: esAlumno ? _anchoConTeclado : _anchoFormularioCentro,
              ),
              child: Column(children: [_formulario()]),
            ),
          ),
  );

  void _volverALaPortada() =>
      replaceStackWithPage(context, const WelcomeScreen());

  void _irALaSeleccionDeAulas() => replaceStackWithPage(
    context,
    StudentClassesScreen(welcomePageBuilder: (_) => const WelcomeScreen()),
  );

  Widget _formulario({bool ajustar = false}) => Card(
    child: Padding(
      padding: ajustar
          ? EdgeInsets.all(MediaQuery.sizeOf(context).height < 500 ? 4 : 8)
          : EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width < Pantalla.compacta ? 18 : 32,
              8,
              MediaQuery.sizeOf(context).width < Pantalla.compacta ? 18 : 32,
              18,
            ),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!esAlumno)
              const SectionTitle('Bienvenido a AUTOVIDA', centered: true),
            if (widget.student == null) ...[
              TextFormField(
                controller: username,
                validator: esAlumno ? usernameError : null,
                enabled: !entrando && !_falloAccesoCentro,
                onChanged: esAlumno ? null : (_) => _cambioCredencialesCentro(),
                autocorrect: false,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(labelText: 'Usuario'),
              ),
              const SizedBox(height: 20),
            ],
            if (esAlumno && _errorModoAlumno != null)
              Notice(_errorModoAlumno!, error: true)
            else if (esAlumno &&
                (_cargandoModoAlumno ||
                    (widget.student != null && !_modoAlumnoCargado)))
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (esAlumno && _alumnoUsaImagenes)
              if (ajustar)
                Expanded(child: _tecladoDeImagenes())
              else
                _tecladoDeImagenes()
            else if (esAlumno)
              StudentNumericPasswordPad(
                visibleCount: _simbolosDisponibles,
                maxLength: _longitudContrasena,
                password: password,
                minLength: _longitudContrasena,
                habilitado: !entrando,
                puedeEnviar: _puedeEnviar && !entrando,
                enviando: entrando,
                autoSubmitOnComplete: _modoAlumnoCargado,
                fallo: _falloAccesoAlumno,
                recuperado: _botonRecuperado,
                onSubmit: entrar,
                onChange: _cambioContrasena,
              )
            else
              _campoContrasena(),
            if (!esAlumno)
              _huecoErrorAccesoCentro()
            else if (error != null &&
                (_alumnoUsaImagenes && password.text.isEmpty))
              Notice(error!, error: true),
            if (!esAlumno) const SizedBox(height: 14),
            if (!esAlumno)
              FilledButton.icon(
                onPressed: entrando || _falloAccesoCentro || !_puedeEnviar
                    ? null
                    : entrar,
                style: _falloAccesoCentro
                    ? FilledButton.styleFrom(
                        backgroundColor: Paleta.alertaTinta,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Paleta.alertaTinta,
                        disabledForegroundColor: Colors.white,
                      )
                    : null,
                icon: const Icon(Icons.login),
                label: Text(entrando ? 'Entrando…' : 'Iniciar sesión'),
              ),
            if (AppScope.of(context).demo && !ajustar) Notice(_cuentasDePrueba),
          ],
        ),
      ),
    ),
  );

  Widget _huecoErrorAccesoCentro() {
    // Reserva exactamente el espacio que ocuparía el aviso, incluido el
    // escalado de texto, para que el botón no salte cuando aparezca el error.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Se calcula el espacio para el mensaje más largo que se muestra aquí.
        // Los avisos de campos vacíos y credenciales incorrectas ocupan menos.
        const avisoHorizontal =
            Notice.compactPadding * 2 +
            Medidas.trazo * 2 +
            Notice.compactIconSize +
            Notice.compactIconSpacing;
        final texto =
            TextPainter(
              text: const TextSpan(
                text: _errorInesperadoCentro,
                style: TextStyle(
                  fontSize: Notice.compactFontSize,
                  height: Notice.compactLineHeight,
                ),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(
              maxWidth: (constraints.maxWidth - avisoHorizontal)
                  .clamp(1.0, double.infinity)
                  .toDouble(),
            );
        final altoAviso =
            Notice.compactVerticalMargin * 2 +
            Notice.compactPadding * 2 +
            Medidas.trazo * 2 +
            texto.height;
        return SizedBox(
          height: altoAviso,
          child: error == null
              ? null
              : Notice(error!, error: true, compact: true),
        );
      },
    );
  }

  Widget _tecladoDeImagenes() => StudentImagePasswordPad(
    password: password,
    images: _imagenesContrasena,
    visibleCount: _simbolosDisponibles,
    minLength: _longitudContrasena,
    maxLength: _longitudContrasena,
    habilitado: !entrando,
    puedeEnviar: _puedeEnviar && !entrando,
    enviando: entrando,
    autoSubmitOnComplete: true,
    fallo: _falloAccesoAlumno,
    recuperado: _botonRecuperado,
    onSubmit: entrar,
    onChange: _cambioContrasena,
  );

  Widget _campoContrasena() => TextFormField(
    controller: password,
    validator: esAlumno ? passwordError : null,
    enabled: !entrando && (esAlumno || !_falloAccesoCentro),
    obscureText: ocultarContrasena,
    autofillHints: const [AutofillHints.password],
    onChanged: esAlumno ? null : (_) => _cambioCredencialesCentro(),
    onFieldSubmitted: (_) => entrando ? null : entrar(),
    decoration: InputDecoration(
      labelText: 'Contraseña',
      suffixIcon: IconButton(
        tooltip: ocultarContrasena
            ? 'Mostrar contraseña'
            : 'Ocultar contraseña',
        onPressed: entrando || _falloAccesoCentro
            ? null
            : () => setState(() => ocultarContrasena = !ocultarContrasena),
        icon: Icon(
          ocultarContrasena
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );

  String get _cuentasDePrueba => esAlumno
      ? 'Cuenta de prueba del alumno: contraseña 1234.'
      : 'Cuentas de prueba: admin (administración), lucia (personal) y '
            'familia (tutor). Contraseña: 1234.';
}
