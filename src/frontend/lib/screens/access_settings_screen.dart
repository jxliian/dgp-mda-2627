// Criterios de calidad: pantalla compartida entre alumno y administración,
// responsive para tablets, controles táctiles amplios y guardado aislado por
// categoría. Los iconos de AccessEditor son provisionales y tienen preparado
// el punto de sustitución por el proveedor compartido de pictogramas ARASAAC.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'access_editor.dart';
import 'student_password_change_screen.dart';

/// Formulario reutilizable para una categoría de accesibilidad.
class AccessSettingsScreen extends StatefulWidget {
  const AccessSettingsScreen({
    super.key,
    required this.user,
    this.section = AccessSettingsSection.supports,
    this.settings,
    this.permissions = false,
    this.enabled = true,
  });

  final AppUser user;
  final AccessSettingsSection section;
  final AccessSettings? settings;
  final bool permissions;
  final bool enabled;

  @override
  State<AccessSettingsScreen> createState() => _AccessSettingsScreenState();
}

class _AccessSettingsScreenState extends State<AccessSettingsScreen> {
  final nuevaContrasena = TextEditingController();
  final _cantidadPictogramas = TextEditingController();
  final _cantidadForm = GlobalKey<FormState>();
  late AccessSettings ajustes;
  late AccessSettings originales;
  bool guardando = false;
  bool abriendoCambioContrasena = false;
  bool? modoContrasenaActualizado;
  String? error;
  int? _imagenesPorGrupo;
  int? _imagenesPorGrupoOriginales;
  bool _cargaLocalIniciada = false;

  bool get _cargandoAjusteLocal =>
      widget.section == AccessSettingsSection.supports &&
      _imagenesPorGrupo == null;

  bool get _esAdministrador =>
      AppScope.of(context).user?.role == UserRole.admin;
  bool get _puedeGestionarPermisos => widget.permissions && _esAdministrador;
  bool get _cambioModoImagenes =>
      ajustes.flag('img_pwd') != originales.flag('img_pwd');
  bool get _necesitaActualizarContrasena =>
      _cambioModoImagenes &&
      modoContrasenaActualizado != ajustes.flag('img_pwd');

  Set<String> get _clavesDeSeccion => switch (widget.section) {
    AccessSettingsSection.personalization => {
      'fontsize',
      'ntasks_visible',
      'ndays_visible',
      'main_col',
      'sec_col',
    },
    AccessSettingsSection.supports => {
      'pictograms',
      'contrast',
      'talkback',
      'timebar',
    },
    AccessSettingsSection.actions => {
      'prof_mod',
      'profile_mod',
      'task_mod',
      'img_pwd',
    },
  };

  @override
  void initState() {
    super.initState();
    originales = (widget.settings ?? widget.user.access).copy();
    ajustes = originales.copy();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.section == AccessSettingsSection.supports &&
        !_cargaLocalIniciada) {
      _cargaLocalIniciada = true;
      _cargarAjusteLocal();
    }
  }

  Future<void> _cargarAjusteLocal() async {
    final size = await AppScope.of(
      context,
    ).passwordImagePageSize(widget.user.username);
    if (!mounted) return;
    setState(() {
      _imagenesPorGrupo = size;
      _imagenesPorGrupoOriginales = size;
      _cantidadPictogramas.text = '$size';
    });
  }

  @override
  void dispose() {
    nuevaContrasena.dispose();
    _cantidadPictogramas.dispose();
    super.dispose();
  }

  /// La petición contiene exclusivamente los campos de esta categoría.
  Json get _cambios => {
    for (final clave in _clavesDeSeccion)
      if (ajustes.values['stud_access_$clave'] !=
          originales.values['stud_access_$clave'])
        'stud_access_$clave': ajustes.values['stud_access_$clave'],
    if (widget.section == AccessSettingsSection.actions &&
        _cambioModoImagenes &&
        !_necesitaActualizarContrasena)
      'password': nuevaContrasena.text,
  };

  String? _validarNuevaContrasena() {
    if (!_cambioModoImagenes) return null;
    if (_necesitaActualizarContrasena || nuevaContrasena.text.isEmpty) {
      return 'Actualiza la contraseña antes de guardar el cambio de modo.';
    }
    return ajustes.flag('img_pwd')
        ? studentPasswordError(nuevaContrasena.text)
        : studentNumericPasswordError(nuevaContrasena.text);
  }

  Future<void> guardar() async {
    if (guardando || !widget.enabled || _cargandoAjusteLocal) return;
    if (widget.section == AccessSettingsSection.supports) {
      if (!(_cantidadForm.currentState?.validate() ?? false)) return;
      _imagenesPorGrupo = int.parse(_cantidadPictogramas.text);
    }
    if (widget.section == AccessSettingsSection.actions &&
        _necesitaActualizarContrasena) {
      await _mostrarAvisoDeActualizacion();
      return;
    }
    final errorContrasena = _validarNuevaContrasena();
    if (errorContrasena != null) {
      setState(() => error = errorContrasena);
      return;
    }

    final cambios = _cambios;
    final cambioLocal =
        widget.section == AccessSettingsSection.supports &&
        _imagenesPorGrupo != _imagenesPorGrupoOriginales;
    if (cambios.isEmpty && !cambioLocal) {
      Navigator.of(context).pop(ajustes.copy());
      return;
    }
    final state = AppScope.of(context);
    setState(() {
      guardando = true;
      error = null;
    });
    try {
      if (cambios.isNotEmpty) {
        await state.repository.saveUser(cambios, previous: widget.user);
        originales = ajustes.copy();
        if (state.user?.username == widget.user.username) {
          await state.refreshProfile();
        }
      }
      if (cambioLocal) {
        await state.savePasswordImagePageSize(
          widget.user.username,
          _imagenesPorGrupo!,
        );
      }
      if (!mounted) return;
      state.confirm(
        cambios.isEmpty
            ? 'Ajuste guardado en este dispositivo'
            : 'Ajustes guardados',
      );
      Navigator.of(context).pop(ajustes.copy());
    } on Object catch (exception) {
      if (mounted) setState(() => error = exception.toString());
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  Future<void> _mostrarAvisoDeActualizacion() => showAppErrorDialog(
    context,
    title: 'Actualiza la contraseña',
    message: ajustes.flag('img_pwd')
        ? 'Para activar la contraseña con imágenes, primero crea y confirma '
              'la nueva contraseña con el botón «Actualizar contraseña».'
        : 'Para volver a la contraseña numérica, primero crea y confirma '
              'la nueva contraseña con el botón «Actualizar contraseña».',
    actionLabel: 'Volver a ajustes',
    actionIcon: Icons.arrow_back,
    onAction: () => Navigator.of(context).pop(),
  );

  void _alCambiarAjustes() {
    setState(() {
      error = null;
      if (modoContrasenaActualizado != ajustes.flag('img_pwd')) {
        modoContrasenaActualizado = null;
        nuevaContrasena.clear();
      }
    });
  }

  Future<void> _actualizarContrasena() async {
    if (!_puedeGestionarPermisos ||
        !widget.enabled ||
        !_cambioModoImagenes ||
        abriendoCambioContrasena) {
      return;
    }
    final modoObjetivo = ajustes.flag('img_pwd');
    setState(() {
      abriendoCambioContrasena = true;
      error = null;
    });
    try {
      final nueva = await openPage<String>(
        context,
        StudentPasswordChangeScreen(
          student: widget.user,
          imageMode: modoObjetivo,
        ),
      );
      if (!mounted) return;
      if (nueva != null) {
        setState(() {
          nuevaContrasena.text = nueva;
          modoContrasenaActualizado = modoObjetivo;
        });
      }
    } on Object catch (exception) {
      if (mounted) setState(() => error = exception.toString());
    } finally {
      if (mounted) setState(() => abriendoCambioContrasena = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Esta categoría contiene permisos de cuenta y el cambio de credenciales;
    // solo administración puede entrar. La pantalla y su editor son comunes.
    final accionesNoAutorizadas =
        widget.section == AccessSettingsSection.actions &&
        !_puedeGestionarPermisos;
    final titulo = switch (widget.section) {
      AccessSettingsSection.personalization => 'Personalización',
      AccessSettingsSection.supports => 'Apoyos',
      AccessSettingsSection.actions => 'Acciones',
    };
    return PageShell(
      title: 'Accesibilidad: $titulo',
      subtitle: widget.user.displayName,
      centerHeader: true,
      headerAvatar: UserAvatar(
        user: widget.user,
        size: Medidas.avatarCabeceraAlumno,
      ),
      actionsEnabled: !guardando && !abriendoCambioContrasena,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.enabled) const Notice(_ajustesProtegidos),
          if (accionesNoAutorizadas)
            const Notice(
              'Esta categoría solo está disponible para administración.',
            ),
          if (!accionesNoAutorizadas) ...[
            AccessEditor(
              settings: ajustes,
              section: widget.section,
              enabled:
                  widget.enabled && !guardando && !abriendoCambioContrasena,
              onChange: _alCambiarAjustes,
            ),
            if (widget.section == AccessSettingsSection.supports) ...[
              const SizedBox(height: 18),
              Form(
                key: _cantidadForm,
                child: TextFormField(
                  key: const ValueKey('password-image-count'),
                  controller: _cantidadPictogramas,
                  enabled:
                      widget.enabled && !guardando && !_cargandoAjusteLocal,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: passwordImageCountError,
                  decoration: const InputDecoration(
                    labelText: 'Pictogramas de la contraseña a la vez',
                    helperText: 'Entre 1 y 10. Solo en este dispositivo.',
                    helperMaxLines: 3,
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() => error = null),
                ),
              ),
            ],
            if (widget.section == AccessSettingsSection.actions &&
                _puedeGestionarPermisos)
              _controlActualizarContrasena(),
            FormActions(
              busy:
                  guardando ||
                  !widget.enabled ||
                  abriendoCambioContrasena ||
                  _cargandoAjusteLocal,
              onSave: guardar,
              label: 'Guardar',
              responsive: true,
              errorMessage: error,
              topPadding: 18,
            ),
          ],
        ],
      ),
    );
  }

  Widget _controlActualizarContrasena() => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final boton = FilledButton.icon(
          onPressed:
              _cambioModoImagenes &&
                  _necesitaActualizarContrasena &&
                  !abriendoCambioContrasena &&
                  widget.enabled
              ? _actualizarContrasena
              : null,
          icon: abriendoCambioContrasena
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_reset),
          label: const Text('Actualizar contraseña'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 68),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            textStyle: const TextStyle(fontSize: 20),
          ),
        );
        final estado = _cambioModoImagenes
            ? Text(
                _necesitaActualizarContrasena
                    ? 'Necesario para aplicar el cambio de modo.'
                    : 'Contraseña confirmada. Ya puedes guardar.',
                style: Theme.of(context).textTheme.bodyLarge,
              )
            : null;
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              boton,
              if (estado != null) ...[const SizedBox(height: 8), estado],
            ],
          );
        }
        return Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [boton, ?estado],
        );
      },
    ),
  );

  static const _ajustesProtegidos =
      'Estos ajustes están protegidos. Pide ayuda al administrador.';
}
