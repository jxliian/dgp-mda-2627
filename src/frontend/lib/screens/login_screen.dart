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
  static const _anchoConTeclado = 1080.0;

  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  late UserRole role;
  bool entrando = false;
  bool ocultarContrasena = true;
  String? error;
  bool _modoAlumnoCargado = false;
  bool _cargandoModoAlumno = false;
  bool _alumnoUsaImagenes = false;
  bool _solicitudModoIniciada = false;
  String? _errorModoAlumno;
  List<PasswordLoginImage> _imagenesContrasena = const [];

  bool get esAlumno => role == UserRole.student;
  bool get _puedeEnviar =>
      !esAlumno ||
      ((_modoAlumnoCargado || widget.student == null) &&
          _errorModoAlumno == null &&
          password.text.isNotEmpty &&
          password.text.length >= minContrasenaAlumno &&
          password.text.length <= maxContrasenaAlumno);
  bool get hayQueElegirPerfil =>
      widget.student == null && widget.roles.length > 1;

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

  /// Consulta si el alumno entra con dibujos. Sin `usuario` se usa el de la
  /// ficha que se ha pulsado; quien escribe su nombre lo pasa al enviar.
  Future<void> _cargarModoAccesoAlumno([String? usuario]) async {
    final nombre = usuario ?? widget.student!.username;
    setState(() {
      _cargandoModoAlumno = true;
      _errorModoAlumno = null;
    });
    try {
      final repositorio = AppScope.of(context).repository;
      final usaImagenes = await repositorio.usesImagePassword(nombre);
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
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> entrar() async {
    // El alumno que escribe su nombre no ha pasado por su foto, así que el modo
    // de acceso no se ha consultado todavía: sin esto la pantalla se quedaba
    // girando y no se podía entrar nunca en un servidor sin fotos de clase.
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
    if (esAlumno &&
        (password.text.length < minContrasenaAlumno ||
            password.text.length > maxContrasenaAlumno)) {
      setState(
        () => error = _alumnoUsaImagenes
            ? 'La secuencia debe tener exactamente 4 imágenes.'
            : 'La contraseña debe tener exactamente 4 dígitos.',
      );
      return;
    }
    if (!form.currentState!.validate()) return;
    setState(() {
      entrando = true;
      error = null;
    });
    try {
      await AppScope.of(
        context,
      ).login(username.text.trim(), password.text, role);
      password.clear();
      if (mounted) goHome(context);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          // Si falla una contraseña gráfica, el alumno vuelve a empezar.
          if (esAlumno && _alumnoUsaImagenes) {
            password.clear();
            error = '$e Vuelve a seleccionar tus animales.';
          } else {
            error = e.toString();
          }
          entrando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: esAlumno ? 'Introduce tu contraseña' : 'Iniciar sesión',
    subtitle: esAlumno ? null : _subtitulo,
    child: Center(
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

  Widget _formulario() => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.student != null)
              _AlumnoElegido(student: widget.student!)
            else ...[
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
              _TecladoDeDibujos(
                password: password,
                images: _imagenesContrasena,
                habilitado: !entrando,
                onChange: () => setState(() => error = null),
              )
            else if (esAlumno)
              _TecladoDeDigitos(
                password: password,
                habilitado: !entrando,
                onChange: () => setState(() => error = null),
              )
            else
              _campoContrasena(),
            if (error != null) Notice(error!, error: true),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: entrando || !_puedeEnviar ? null : entrar,
              icon: const Icon(Icons.login),
              style: esAlumno
                  ? FilledButton.styleFrom(
                      minimumSize: Size(
                        0,
                        MediaQuery.of(context).size.height <
                                Pantalla.altoHolgado
                            ? 72
                            : 88,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
              label: Text(entrando ? 'Entrando…' : 'Iniciar sesión'),
            ),
            if (!esAlumno) _recordatorioDeContrasena(),
            if (AppScope.of(context).demo) Notice(_cuentasDePrueba),
          ],
        ),
      ),
    ),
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

/// Cabecera cuando el alumno ya se ha identificado con su foto.
class _AlumnoElegido extends StatelessWidget {
  const _AlumnoElegido({required this.student});

  final AppUser student;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        UserAvatar(user: student, size: 96),
        const SizedBox(width: 20),
        Flexible(
          child: Text(
            student.displayName,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
      ],
    ),
  );
}

/// Teclado gráfico: cada selección añade al PIN el ID devuelto por el backend.
class _TecladoDeDibujos extends StatelessWidget {
  const _TecladoDeDibujos({
    required this.password,
    required this.images,
    required this.habilitado,
    required this.onChange,
  });

  final TextEditingController password;
  final List<PasswordLoginImage> images;
  final bool habilitado;
  final VoidCallback onChange;

  static const _anchoMinimoTecla = 180.0;
  static const _separacion = 10.0;

  bool get _completa => password.text.length >= maxImagenesContrasena;

  void _escribir(int id) {
    if (_completa) return;
    password.text += '$id';
    onChange();
  }

  void _borrar() {
    if (password.text.isNotEmpty) {
      password.text = password.text.substring(0, password.text.length - 1);
      onChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return Column(
      children: [
        _marcador(bajo),
        SizedBox(height: bajo ? 10 : 16),
        LayoutBuilder(
          builder: (context, restricciones) {
            final columnas = _columnasQueCaben(restricciones.maxWidth);
            final ancho =
                (restricciones.maxWidth - _separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < images.length; i++)
                  SizedBox(
                    width: ancho,
                    child: _tecla(images[i], i, bajo, ancho),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: bajo ? 10 : 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: habilitado && password.text.isNotEmpty ? _borrar : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, bajo ? 72 : 88),
              textStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            icon: Icon(Icons.backspace_outlined, size: bajo ? 30 : 36),
            label: const Text(
              'Borrar el último dibujo',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  int _columnasQueCaben(double ancho) {
    final caben = ((ancho + _separacion) / (_anchoMinimoTecla + _separacion))
        .floor();
    return caben.clamp(2, 5);
  }

  /// Casillas que muestran cuántos dibujos se han pulsado, como en el boceto.
  Widget _marcador(bool bajo) => Semantics(
    liveRegion: true,
    label:
        '${password.text.length} imágenes seleccionadas; máximo '
        '$maxImagenesContrasena',
    excludeSemantics: true,
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        for (var i = 0; i < maxContrasenaAlumno; i++) _casilla(i, bajo),
      ],
    ),
  );

  Widget _casilla(int index, bool bajo) {
    final id = index < password.text.length
        ? int.parse(password.text[index])
        : null;
    PasswordLoginImage? image;
    if (id != null) {
      for (final candidate in images) {
        if (candidate.id == id) {
          image = candidate;
          break;
        }
      }
    }
    final seleccionada = image;
    final casilla = Container(
      width: bajo ? 92 : 108,
      height: bajo ? 94 : 110,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: seleccionada == null ? Paleta.blanco : Paleta.bosqueSuave,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: seleccionada == null
          ? null
          : ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                seleccionada.bytes,
                width: bajo ? 78 : 94,
                height: bajo ? 78 : 94,
                fit: BoxFit.contain,
              ),
            ),
    );
    return index >= minContrasenaAlumno && seleccionada == null
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }

  Widget _tecla(PasswordLoginImage image, int index, bool bajo, double ancho) {
    final ladoImagen = (ancho - (bajo ? 8 : 16))
        .clamp(96.0, bajo ? 124.0 : 144.0)
        .toDouble();
    return Semantics(
      label: 'Seleccionar imagen de animal ${index + 1}',
      button: true,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: habilitado && !_completa ? () => _escribir(image.id) : null,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.all(bajo ? 4 : 8),
          minimumSize: Size(0, bajo ? 132 : 160),
        ),
        child: Image.memory(
          image.bytes,
          width: ladoImagen,
          height: ladoImagen,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

/// Teclado numérico para alumnos que usan una contraseña de cifras.
/// Las cifras se muestran en las casillas para que no queden censuradas.
class _TecladoDeDigitos extends StatelessWidget {
  const _TecladoDeDigitos({
    required this.password,
    required this.habilitado,
    required this.onChange,
  });

  final TextEditingController password;
  final bool habilitado;
  final VoidCallback onChange;

  static const _minAnchoTecla = 88.0;
  static const _separacion = 10.0;

  bool get _completa => password.text.length >= maxContrasenaAlumno;

  void _escribir(int digito) {
    if (_completa) return;
    password.text += '$digito';
    onChange();
  }

  void _borrar() {
    if (password.text.isNotEmpty) {
      password.text = password.text.substring(0, password.text.length - 1);
      onChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          label: '${password.text.length} dígitos introducidos',
          excludeSemantics: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < maxContrasenaAlumno; i++) _casilla(i, bajo),
            ],
          ),
        ),
        SizedBox(height: bajo ? 8 : 12),
        LayoutBuilder(
          builder: (context, restricciones) {
            final columnas =
                ((restricciones.maxWidth + _separacion) /
                        (_minAnchoTecla + _separacion))
                    .floor()
                    .clamp(2, 5);
            final ancho =
                (restricciones.maxWidth - _separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var digit = 0; digit <= 9; digit++)
                  SizedBox(
                    width: ancho,
                    child: Semantics(
                      label: 'Dígito $digit',
                      button: true,
                      excludeSemantics: true,
                      child: OutlinedButton(
                        onPressed: habilitado && !_completa
                            ? () => _escribir(digit)
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            vertical: bajo ? 8 : 14,
                          ),
                          minimumSize: Size(0, bajo ? 72 : 88),
                          textStyle: TextStyle(
                            fontSize: bajo ? 28 : 34,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text('$digit'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: bajo ? 10 : 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: habilitado && password.text.isNotEmpty ? _borrar : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, bajo ? 72 : 88),
              textStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            icon: Icon(Icons.backspace_outlined, size: bajo ? 30 : 36),
            label: const Text('Borrar el último dígito'),
          ),
        ),
      ],
    );
  }

  Widget _casilla(int index, bool bajo) {
    final tieneDigito = index < password.text.length;
    final casilla = Container(
      width: bajo ? 92 : 108,
      height: bajo ? 94 : 110,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tieneDigito ? Paleta.bosqueSuave : Paleta.blanco,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: tieneDigito
          ? Text(
              password.text[index],
              style: TextStyle(
                color: Paleta.bosque,
                fontSize: bajo ? 42 : 48,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
    return index >= minContrasenaAlumno && !tieneDigito
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }
}
