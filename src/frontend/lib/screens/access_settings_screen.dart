import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'access_editor.dart';

/// Permisos y apoyos de un alumno, en su propia pantalla.
///
/// Estaban incrustados en mitad del formulario de datos personales, de modo
/// que para cambiar el tamaño de letra había que bajar entre el nombre de
/// usuario y la contraseña. Son dos cosas distintas y se editan por separado:
/// esta pantalla guarda lo suyo con su propio botón y no arrastra cambios de
/// la otra.
///
/// Vale para las dos situaciones: administración editando a un alumno y el
/// propio alumno en sus ajustes. Solo cambia quién puede tocar los permisos.
class AccessSettingsScreen extends StatefulWidget {
  const AccessSettingsScreen({
    super.key,
    required this.user,
    this.permissions = false,
    this.enabled = true,
  });

  /// Alumno cuyos ajustes se editan.
  final AppUser user;

  /// Si se muestran los interruptores de permisos, que solo ve quien
  /// administra la cuenta.
  final bool permissions;

  /// Si se pueden modificar. Un alumno sin permiso los ve pero no los cambia.
  final bool enabled;

  @override
  State<AccessSettingsScreen> createState() => _AccessSettingsScreenState();
}

class _AccessSettingsScreenState extends State<AccessSettingsScreen> {
  final form = GlobalKey<FormState>();
  final nuevaContrasena = TextEditingController();
  final repetirContrasena = TextEditingController();
  late AccessSettings ajustes;
  late AccessSettings originales;
  bool guardando = false;
  String? error;

  bool get _cambioModoImagenes =>
      ajustes.flag('img_pwd') != originales.flag('img_pwd');

  @override
  void initState() {
    super.initState();
    originales = widget.user.access.copy();
    ajustes = originales.copy();
  }

  @override
  void dispose() {
    nuevaContrasena.dispose();
    repetirContrasena.dispose();
    super.dispose();
  }

  /// Solo se envía lo que ha cambiado: así esta pantalla no pisa datos que se
  /// editan en la otra.
  Json get _cambios => {
    for (final entrada in ajustes.toJson().entries)
      if (entrada.value != originales.values[entrada.key])
        entrada.key: entrada.value,
    if (_cambioModoImagenes) 'password': nuevaContrasena.text,
  };

  String? _validarNuevaContrasena(String? value) {
    if (!_cambioModoImagenes) return null;
    if (value == null || value.isEmpty) {
      return 'Define una nueva contraseña para cambiar el modo de acceso.';
    }
    return ajustes.flag('img_pwd')
        ? studentPasswordError(value)
        : studentNumericPasswordError(value);
  }

  Future<void> guardar() async {
    if (guardando || !widget.enabled) return;
    if (!form.currentState!.validate()) return;
    final state = AppScope.of(context);
    final cambios = _cambios;
    if (cambios.isEmpty) {
      state.confirm('No había cambios');
      if (widget.permissions && mounted) {
        Navigator.of(context).pop(ajustes.copy());
      }
      return;
    }
    setState(() {
      guardando = true;
      error = null;
    });
    try {
      await state.repository.saveUser(cambios, previous: widget.user);
      if (state.user?.username == widget.user.username) {
        await state.refreshProfile();
      }
      if (mounted) {
        state.confirm('Ajustes guardados');
        if (widget.permissions) {
          Navigator.of(context).pop(ajustes.copy());
        } else {
          setState(() => originales = ajustes.copy());
        }
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Accesibilidad',
    subtitle: widget.user.displayName,
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.enabled) const Notice(_protegidos),
          AccessEditor(
            settings: ajustes,
            permissions: widget.permissions,
            enabled: widget.enabled && !guardando,
            onChange: () => setState(() {}),
          ),
          if (widget.permissions && _cambioModoImagenes) ...[
            const SizedBox(height: 16),
            Notice(
              ajustes.flag('img_pwd')
                  ? 'Al activar el acceso con imágenes, define una secuencia nueva de cuatro imágenes.'
                  : 'Al desactivar el acceso con imágenes, define una contraseña nueva de cuatro dígitos.',
            ),
            TextFormField(
              controller: nuevaContrasena,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              obscureText: true,
              validator: _validarNuevaContrasena,
              decoration: InputDecoration(
                labelText: 'Nueva contraseña del alumno',
                helperText: ajustes.flag('img_pwd')
                    ? 'Usa cuatro imágenes; puedes repetirlas.'
                    : 'Usa exactamente cuatro dígitos. Puedes repetirlos.',
              ),
            ),
            TextFormField(
              controller: repetirContrasena,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              obscureText: true,
              validator: (value) => value == nuevaContrasena.text
                  ? null
                  : 'Las contraseñas no coinciden.',
              decoration: const InputDecoration(
                labelText: 'Repetir nueva contraseña',
              ),
            ),
          ],
          if (error != null) Notice(error!, error: true),
          FormActions(
            busy: guardando || !widget.enabled,
            onSave: guardar,
            label: 'Guardar',
            topPadding: 18,
          ),
        ],
      ),
    ),
  );

  static const _protegidos =
      'Estos ajustes están protegidos. Pide ayuda al administrador.';
}
