import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'access_editor.dart';
import 'access_section_screen.dart';

/// Accesibilidad de un alumno: un menú con sus tres grupos.
///
/// Estaban incrustados en mitad del formulario de datos personales, de modo
/// que para cambiar el tamaño de letra había que bajar entre el nombre de
/// usuario y la contraseña. Son dos cosas distintas y se editan por separado.
///
/// Los doce ajustes caben en una pantalla, pero puestos en fila se leen como
/// un amasijo: por eso se reparten en Personalización, Apoyos y Acciones,
/// cada uno con su pantalla. Los ajustes son los mismos y se guardan juntos,
/// así que el botón de guardar está aquí y en cada una de las tres.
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

  /// Abre uno de los tres grupos. Los ajustes son el mismo objeto, así que lo
  /// que se cambia ahí dentro se ve al volver.
  Future<void> abrir(AccessSection seccion) async {
    await openPage<void>(
      context,
      AccessSectionScreen(
        user: widget.user,
        section: seccion,
        settings: ajustes,
        permissions: widget.permissions,
        enabled: widget.enabled && !guardando,
        form: form,
        nuevaContrasena: nuevaContrasena,
        repetirContrasena: repetirContrasena,
        cambioModoImagenes: () => _cambioModoImagenes,
        validarContrasena: _validarNuevaContrasena,
        onSave: guardar,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> guardar() async {
    if (guardando || !widget.enabled) return;
    // El formulario de la contraseña vive en la pantalla de Acciones: cuando
    // se guarda desde el menú no hay nada que validar.
    if (!(form.currentState?.validate() ?? true)) return;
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.enabled) const Notice(_protegidos),
        LayoutBuilder(
          builder: (context, restricciones) {
            final enFila =
                restricciones.maxWidth >= Pantalla.media &&
                !Pantalla.letraGrande(context);
            final fichas = [
              for (final seccion in AccessSection.values)
                if (seccion != AccessSection.acciones || widget.permissions)
                  _ficha(seccion, vertical: enFila),
            ];
            if (!enFila) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final ficha in fichas) ...[
                    ficha,
                    const SizedBox(height: 14),
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < fichas.length; i++) ...[
                  if (i > 0) const SizedBox(width: 18),
                  Expanded(child: fichas[i]),
                ],
              ],
            );
          },
        ),
        if (error != null) Notice(error!, error: true),
        FormActions(
          busy: guardando || !widget.enabled,
          onSave: guardar,
          label: 'Guardar',
          topPadding: 18,
        ),
      ],
    ),
  );

  Widget _ficha(AccessSection seccion, {required bool vertical}) => ActionTile(
    title: seccion.rotulo,
    subtitle: seccion.descripcion,
    icon: switch (seccion) {
      AccessSection.personalizacion => Icons.tune,
      AccessSection.apoyos => Icons.volunteer_activism_outlined,
      AccessSection.acciones => Icons.manage_accounts_outlined,
    },
    vertical: vertical,
    edge: Paleta.bosque,
    onTap: guardando ? null : () => abrir(seccion),
  );

  static const _protegidos =
      'Estos ajustes están protegidos. Pide ayuda al administrador.';
}
