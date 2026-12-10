// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Para pictogramas futuros (ARASAAC), facilitar su integración con recursos compartidos; no llamar la API desde cada pantalla.

import 'dart:async';

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';

/// Icono asociado a cada perfil del centro.
IconData roleIcon(UserRole role) => switch (role) {
  UserRole.student => Icons.backpack_outlined,
  UserRole.staff => Icons.supervisor_account_outlined,
  UserRole.parent => Icons.family_restroom_outlined,
  UserRole.admin => Icons.admin_panel_settings_outlined,
};

/// Nombre corto, para cuando varios perfiles comparten una fila.
String roleShortLabel(UserRole role) => switch (role) {
  UserRole.student => 'Alumno',
  UserRole.staff => 'Personal',
  UserRole.parent => 'Familia',
  UserRole.admin => 'Dirección',
};

/// Pantalla de credenciales.
///
/// Se llega desde la portada, que ya ha decidido el camino: el personal y las
/// familias escriben usuario y contraseña, administración entra con su cuenta,
/// y el alumno llega con su foto ya elegida y solo pone su clave.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.roles = perfilesDelCentro, this.student});

  /// Perfiles que puede elegir quien entra. Con uno solo no se muestra
  /// selector: la portada ya lo ha decidido.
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
  static const _anchoFormulario = 560.0;
  static const _anchoConTeclado = 1500.0;

  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  late UserRole role;
  bool entrando = false;
  bool _falloAccesoAlumno = false;
  bool _botonRecuperado = false;
  Timer? _temporizadorFallo;
  bool ocultarContrasena = true;
  String? error;
  bool _modoAlumnoCargado = false;
  bool _cargandoModoAlumno = false;
  bool _alumnoUsaImagenes = false;
  bool _solicitudModoIniciada = false;
  String? _errorModoAlumno;
  List<PasswordLoginImage> _imagenesContrasena = const [];
  int _imagenesPorGrupo = 0;
  int _longitudContrasena = maxContrasenaAlumno;

  bool get esAlumno => role == UserRole.student;
  bool get _ajustarTeclado =>
      esAlumno && widget.student != null && _alumnoUsaImagenes;
  bool get _puedeEnviar =>
      !esAlumno ||
      ((_modoAlumnoCargado || widget.student == null) &&
          _errorModoAlumno == null &&
          (_modoAlumnoCargado
              ? password.text.length == _longitudContrasena
              : validStudentPasswordLength(password.text.length)));
  bool get hayQueElegirPerfil =>
      widget.student == null && widget.roles.length > 1;

  void _cambioContrasena() => setState(() {
    error = null;
    _botonRecuperado = false;
  });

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
      if (usaImagenes && imagenes.length < minImagenesContrasena) {
        throw const ApiException(
          'El catálogo de contraseñas no tiene suficientes imágenes activas.',
        );
      }
      if (!mounted) return;
      setState(() {
        _alumnoUsaImagenes = usaImagenes;
        _imagenesContrasena = imagenes;
        _imagenesPorGrupo = modo.visibleImages;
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
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> entrar() async {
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
            ? 'La secuencia debe tener $_longitudContrasena '
                  '${_longitudContrasena == 1 ? 'imagen' : 'imágenes'}.'
            : 'La contraseña debe tener $_longitudContrasena '
                  '${_longitudContrasena == 1 ? 'dígito' : 'dígitos'}.',
      );
      return;
    }
    if (!form.currentState!.validate()) return;
    setState(() {
      entrando = true;
      error = null;
      _falloAccesoAlumno = false;
    });
    try {
      await AppScope.of(
        context,
      ).login(username.text.trim(), password.text, role);
      password.clear();
      if (mounted) goHome(context);
    } on Object catch (e) {
      if (!mounted) return;
      if (esAlumno && e is ApiException && e.code == 1001) {
        _mostrarFalloAcceso();
        return;
      }
      if (!esAlumno && e is ApiException && e.code == 1001) {
        setState(() {
          error = e.message;
          entrando = false;
        });
        return;
      }
      setState(() {
        entrando = false;
      });
      await showAppErrorDialog(
        context,
        title: 'No se pudo iniciar sesión',
        message: _mensajeErrorAcceso(e),
        actionLabel: 'Volver al inicio',
        onAction: () => goHome(context),
      );
    }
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
    subtitle: esAlumno ? null : _subtitulo,
    headerAvatar: esAlumno && widget.student != null
        ? UserAvatar(
            user: widget.student!,
            size: _ajustarTeclado && MediaQuery.sizeOf(context).height < 500
                ? 40
                : 64,
          )
        : null,
    centerHeader: esAlumno && widget.student != null,
    maxContentWidth: esAlumno ? _anchoConTeclado : Medidas.anchoMaximo,
    fitContentToViewport: _ajustarTeclado,
    backButtonHeight: _ajustarTeclado ? 48 : 76,
    child: _ajustarTeclado
        ? _formulario(ajustar: true)
        : Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: esAlumno ? _anchoConTeclado : _anchoFormulario,
              ),
              child: Column(
                children: [
                  if (!esAlumno) ...[
                    const Brand(large: true),
                    const SizedBox(height: 24),
                  ],
                  _formulario(),
                ],
              ),
            ),
          ),
  );

  String get _subtitulo => hayQueElegirPerfil
      ? 'Elige tu tipo de cuenta y escribe tus datos.'
      : role.label;

  Widget _formulario({bool ajustar = false}) => Card(
    child: Padding(
      padding: ajustar
          ? EdgeInsets.all(MediaQuery.sizeOf(context).height < 500 ? 4 : 8)
          : const EdgeInsets.fromLTRB(24, 8, 24, 18),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.student == null) ...[
              if (hayQueElegirPerfil) ...[
                const SectionTitle('¿Quién eres?', centered: true),
                _FilaDePerfiles(
                  perfiles: widget.roles,
                  seleccionado: role,
                  habilitado: !entrando,
                  onSelect: (elegido) => setState(() {
                    role = elegido;
                    error = null;
                  }),
                ),
              ],
              const SectionTitle('Tus datos', centered: true),
              TextFormField(
                controller: username,
                validator: usernameError,
                enabled: !entrando,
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
                password: password,
                minLength: _modoAlumnoCargado
                    ? _longitudContrasena
                    : minContrasenaAlumno,
                maxLength: _modoAlumnoCargado
                    ? _longitudContrasena
                    : maxContrasenaAlumno,
                habilitado: !entrando,
                puedeEnviar: _puedeEnviar && !entrando,
                enviando: entrando,
                fallo: _falloAccesoAlumno,
                recuperado: _botonRecuperado,
                onSubmit: entrar,
                onChange: _cambioContrasena,
              )
            else
              _campoContrasena(),
            if (error != null &&
                (!esAlumno || (_alumnoUsaImagenes && password.text.isEmpty)))
              Notice(error!, error: true),
            if (!esAlumno) const SizedBox(height: 14),
            if (!esAlumno)
              FilledButton.icon(
                onPressed: entrando || !_puedeEnviar ? null : entrar,
                icon: const Icon(Icons.login),
                label: Text(entrando ? 'Entrando…' : 'Iniciar sesión'),
              ),
            if (!esAlumno) _recordatorioDeContrasena(),
            if (AppScope.of(context).demo && !ajustar) Notice(_cuentasDePrueba),
          ],
        ),
      ),
    ),
  );

  Widget _tecladoDeImagenes() => StudentImagePasswordPad(
    password: password,
    images: _imagenesContrasena,
    imagesPerPage: _imagenesPorGrupo,
    minLength: _modoAlumnoCargado ? _longitudContrasena : minContrasenaAlumno,
    maxLength: _modoAlumnoCargado ? _longitudContrasena : maxContrasenaAlumno,
    habilitado: !entrando,
    puedeEnviar: _puedeEnviar && !entrando,
    enviando: entrando,
    fallo: _falloAccesoAlumno,
    recuperado: _botonRecuperado,
    onSubmit: entrar,
    onChange: _cambioContrasena,
  );

  Widget _campoContrasena() => TextFormField(
    controller: password,
    validator: passwordError,
    enabled: !entrando,
    obscureText: ocultarContrasena,
    autofillHints: const [AutofillHints.password],
    onFieldSubmitted: (_) => entrando ? null : entrar(),
    decoration: InputDecoration(
      labelText: 'Contraseña',
      suffixIcon: IconButton(
        tooltip: ocultarContrasena
            ? 'Mostrar contraseña'
            : 'Ocultar contraseña',
        onPressed: () => setState(() => ocultarContrasena = !ocultarContrasena),
        icon: Icon(
          ocultarContrasena
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );

  Widget _recordatorioDeContrasena() => TextButton(
    onPressed: () => setState(() => error = _pedirCambioAlAdministrador),
    child: const Text('¿Has olvidado tu contraseña?'),
  );

  String get _cuentasDePrueba => switch (role) {
    UserRole.admin => 'Cuenta de prueba: admin. Contraseña: 1234.',
    UserRole.student => 'Cuenta de prueba: el alumnado usa 1234.',
    _ =>
      'Cuentas de prueba: lucia (personal) y familia (tutor). '
          'Contraseña: 1234.',
  };

  static const _pedirCambioAlAdministrador =
      'Si has olvidado tu contraseña, pide al administrador del centro que la cambie.';
}

/// Perfiles disponibles, todos en una fila y del mismo tamaño.
class _FilaDePerfiles extends StatelessWidget {
  const _FilaDePerfiles({
    required this.perfiles,
    required this.seleccionado,
    required this.habilitado,
    required this.onSelect,
  });

  final List<UserRole> perfiles;
  final UserRole seleccionado;
  final bool habilitado;
  final ValueChanged<UserRole> onSelect;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final perfil in perfiles) ...[
        if (perfil != perfiles.first) const SizedBox(width: 10),
        Expanded(
          child: _BotonDePerfil(
            role: perfil,
            seleccionado: seleccionado == perfil,
            onPressed: habilitado ? () => onSelect(perfil) : null,
          ),
        ),
      ],
    ],
  );
}

class _BotonDePerfil extends StatelessWidget {
  const _BotonDePerfil({
    required this.role,
    required this.seleccionado,
    required this.onPressed,
  });

  final UserRole role;
  final bool seleccionado;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(roleIcon(role), size: 40),
        const SizedBox(height: 8),
        Text(
          role.label,
          textAlign: TextAlign.center,
          // Con la letra muy ampliada se recorta en pantalla, pero el nombre
          // completo del perfil sigue anunciándose al lector.
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ],
    );
    const relleno = EdgeInsets.symmetric(horizontal: 6, vertical: 20);
    return Semantics(
      selected: seleccionado,
      button: true,
      label: role.label,
      excludeSemantics: true,
      child: seleccionado
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(padding: relleno),
              child: contenido,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(padding: relleno),
              child: contenido,
            ),
    );
  }
}
