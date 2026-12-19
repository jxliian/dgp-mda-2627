// Criterios de calidad: pantalla compartida entre alumno y administración,
// responsive para tablets, controles táctiles amplios y guardado aislado por
// categoría. Los iconos de AccessEditor son provisionales y tienen preparado
// el punto de sustitución por el proveedor compartido de pictogramas ARASAAC.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/student_login_settings.dart';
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
  final minutos = TextEditingController();
  final form = GlobalKey<FormState>();
  late AccessSettings ajustes;
  late AccessSettings originales;
  bool guardando = false;
  bool abriendoCambioContrasena = false;
  bool? modoContrasenaActualizado;
  String? error;
  bool get _esAdministrador =>
      AppScope.of(context).user?.role == UserRole.admin;
  bool get _puedeGestionarPermisos => widget.permissions && _esAdministrador;
  bool get _puedeEditar {
    final state = AppScope.of(context);
    final actor = state.user;
    return widget.enabled &&
        widget.user.role == UserRole.student &&
        (actor?.role == UserRole.admin ||
            actor?.role == UserRole.parent ||
            actor?.role == UserRole.staff ||
            (actor?.role == UserRole.student &&
                actor?.username == widget.user.username &&
                state.canEditOwnSettings));
  }

  bool get _cambioModoImagenes =>
      ajustes.flag('img_pwd') != originales.flag('img_pwd');
  bool get _cambioCantidad =>
      ajustes.number('npwd_imgs_visible') !=
      originales.number('npwd_imgs_visible');
  bool get _necesitaActualizarContrasena =>
      (_cambioModoImagenes || _cambioCantidad) &&
      modoContrasenaActualizado != ajustes.flag('img_pwd');
  bool get _tieneNuevaContrasena =>
      nuevaContrasena.text.isNotEmpty &&
      modoContrasenaActualizado == ajustes.flag('img_pwd');

  Set<String> get _clavesDeSeccion => {
    ...widget.section.fieldNames,
    if (_esAdministrador &&
        widget.section == AccessSettingsSection.supports) ...{
      'notifications',
      'notice_minutes',
    },
  };

  bool get _hayPropuestas => _clavesDeSeccion.any(
    (clave) => !originales.knownKeys.contains('stud_access_$clave'),
  );

  @override
  void initState() {
    super.initState();
    originales = (widget.settings ?? widget.user.access).copy();
    ajustes = originales.copy();
    minutos.text = '${ajustes.number('notice_minutes')}';
  }

  @override
  void dispose() {
    nuevaContrasena.dispose();
    minutos.dispose();
    super.dispose();
  }

  /// La petición contiene exclusivamente los campos de esta categoría.
  Json get _cambios => {
    for (final clave in _clavesDeSeccion)
      if ((!originales.knownKeys.contains('stud_access_$clave') &&
              ajustes.knownKeys.contains('stud_access_$clave')) ||
          ajustes.values['stud_access_$clave'] !=
              originales.values['stud_access_$clave'])
        'stud_access_$clave': ajustes.values['stud_access_$clave'],
    if (_tieneNuevaContrasena) 'password': nuevaContrasena.text,
  };

  String? _validarNuevaContrasena() {
    if (_necesitaActualizarContrasena) {
      return 'Crea y confirma la nueva contraseña antes de cambiar los símbolos.';
    }
    if (nuevaContrasena.text.isEmpty) return null;
    return studentPasswordSymbolsError(
      nuevaContrasena.text,
      ajustes.number('npwd_imgs_visible'),
    );
  }

  Future<void> guardar() async {
    if (guardando ||
        !_puedeEditar ||
        (widget.section == AccessSettingsSection.actions &&
            !_puedeGestionarPermisos)) {
      return;
    }
    if (!form.currentState!.validate()) return;
    if (_esAdministrador && widget.section == AccessSettingsSection.supports) {
      ajustes.values['stud_access_notice_minutes'] = int.parse(
        minutos.text.trim(),
      );
    }
    if (_necesitaActualizarContrasena) {
      await _mostrarAvisoDeActualizacion();
      return;
    }
    final errorContrasena = _validarNuevaContrasena();
    if (errorContrasena != null) {
      setState(() => error = errorContrasena);
      return;
    }

    final cambios = _cambios;
    if (cambios.isEmpty) {
      Navigator.of(context).pop(ajustes.copy());
      return;
    }
    final state = AppScope.of(context);
    setState(() {
      guardando = true;
      error = null;
    });
    try {
      await state.repository.saveUser(cambios, previous: widget.user);
      if (state.user?.username == widget.user.username) {
        await state.refreshProfile();
      }
      if (!mounted) return;
      state.confirm('Ajustes guardados');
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
    if (!_esAdministrador ||
        (widget.section == AccessSettingsSection.actions &&
            !_puedeGestionarPermisos) ||
        !widget.enabled ||
        guardando ||
        abriendoCambioContrasena) {
      return;
    }
    final modoObjetivo = ajustes.flag('img_pwd');
    setState(() {
      abriendoCambioContrasena = true;
      error = null;
    });
    try {
      final nueva = await openPage<StudentPasswordDraft>(
        context,
        StudentPasswordChangeScreen(
          student: widget.user,
          imageMode: modoObjetivo,
          initialSymbolCount: ajustes.number('npwd_imgs_visible'),
        ),
      );
      if (!mounted) return;
      if (nueva != null) {
        setState(() {
          nuevaContrasena.text = nueva.password;
          ajustes.values['stud_access_npwd_imgs_visible'] = nueva.symbolCount;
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
    return PageShell(
      title: 'Accesibilidad: ${widget.section.title}',
      subtitle: widget.user.displayName,
      centerHeader: true,
      headerAvatar: UserAvatar(
        user: widget.user,
        size: Medidas.avatarCabeceraAlumno,
      ),
      actionsEnabled: !guardando && !abriendoCambioContrasena,
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_puedeEditar) const Notice(_ajustesProtegidos),
            if (_hayPropuestas)
              const Notice(
                'Configuración propuesta: los valores guardados no están disponibles. Solo se aplicarán los ajustes que elijas; los demás se conservan.',
              ),
            if (accionesNoAutorizadas)
              const Notice(
                'Esta categoría solo está disponible para administración.',
              ),
            if (!accionesNoAutorizadas) ...[
              AccessEditor(
                settings: ajustes,
                section: widget.section,
                enabled:
                    _puedeEditar && !guardando && !abriendoCambioContrasena,
                onChange: _alCambiarAjustes,
              ),
              if (_esAdministrador &&
                  widget.section == AccessSettingsSection.supports)
                _controlesDelAviso(),
              if (widget.section == AccessSettingsSection.supports) ...[
                const SizedBox(height: 18),
                Text(
                  originales.knownKeys.contains('stud_access_npwd_imgs_visible')
                      ? 'Símbolos disponibles: ${ajustes.number('npwd_imgs_visible')}'
                      : 'Los símbolos de acceso los gestiona administración.',
                ),
                if (!_esAdministrador)
                  const Text(
                    'Para cambiar los símbolos y la contraseña, pide ayuda al administrador.',
                  ),
              ],
              if (_esAdministrador &&
                  (widget.section == AccessSettingsSection.supports ||
                      (widget.section == AccessSettingsSection.actions &&
                          _puedeGestionarPermisos)))
                _controlActualizarContrasena(),
              FormActions(
                busy: guardando || abriendoCambioContrasena,
                canSave: _puedeEditar,
                onSave: guardar,
                label: 'Guardar',
                responsive: true,
                errorMessage: error,
                topPadding: 18,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _controlesDelAviso() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionTitle(
        'Avisos de tareas',
        hint: 'Se muestran al alumno mientras usa la aplicación.',
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Avisar antes de empezar una tarea'),
        secondary: const Icon(Icons.notifications_active_outlined),
        value: ajustes.flag('notifications'),
        onChanged: _puedeEditar && !guardando
            ? (value) => setState(() {
                ajustes.values['stud_access_notifications'] = value;
              })
            : null,
      ),
      TextFormField(
        controller: minutos,
        enabled: _puedeEditar && !guardando,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        decoration: const InputDecoration(
          labelText: 'Minutos de antelación',
          helperText: 'Entre 1 y 30 minutos.',
        ),
        validator: (value) => studentNoticeSettingsError({
          'stud_access_notice_minutes': int.tryParse(value?.trim() ?? ''),
        }, isAdmin: true),
      ),
    ],
  );

  Widget _controlActualizarContrasena() => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final boton = FilledButton.icon(
          onPressed: !abriendoCambioContrasena && !guardando && widget.enabled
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
        final estado =
            _cambioModoImagenes ||
                _cambioCantidad ||
                nuevaContrasena.text.isNotEmpty
            ? Text(
                _necesitaActualizarContrasena
                    ? 'Necesario para aplicar el cambio de modo.'
                    : 'Contraseña confirmada. Ya puedes guardar.',
                style: Theme.of(context).textTheme.bodyLarge,
              )
            : _tieneNuevaContrasena
            ? Text(
                'Contraseña confirmada. Ya puedes guardar.',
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
