import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/domain.dart';
import '../ui/ui.dart';
import 'access_editor.dart';

/// Uno de los tres grupos de accesibilidad, en su propia pantalla.
///
/// No guarda por su cuenta: los doce ajustes son un solo objeto y una sola
/// llamada al servidor, así que el botón de aquí es el mismo que el del menú.
class AccessSectionScreen extends StatefulWidget {
  const AccessSectionScreen({
    super.key,
    required this.user,
    required this.section,
    required this.settings,
    required this.form,
    required this.nuevaContrasena,
    required this.repetirContrasena,
    required this.cambioModoImagenes,
    required this.validarContrasena,
    required this.onSave,
    this.permissions = false,
    this.enabled = true,
  });

  final AppUser user;
  final AccessSection section;
  final AccessSettings settings;
  final bool permissions;
  final bool enabled;

  /// El formulario y los campos de la contraseña viven en el menú, porque el
  /// guardado es suyo; aquí se montan mientras esta pantalla está abierta.
  final GlobalKey<FormState> form;
  final TextEditingController nuevaContrasena;
  final TextEditingController repetirContrasena;
  final bool Function() cambioModoImagenes;
  final String? Function(String?) validarContrasena;
  final Future<void> Function() onSave;

  @override
  State<AccessSectionScreen> createState() => _AccessSectionScreenState();
}

class _AccessSectionScreenState extends State<AccessSectionScreen> {
  bool guardando = false;

  /// La contraseña solo se pide donde se cambia el modo de acceso.
  bool get _pideContrasena =>
      widget.section == AccessSection.acciones &&
      widget.permissions &&
      widget.cambioModoImagenes();

  Future<void> guardar() async {
    setState(() => guardando = true);
    try {
      await widget.onSave();
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Accesibilidad: ${widget.section.rotulo}',
    subtitle: widget.user.displayName,
    child: Form(
      key: widget.form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccessEditor(
            settings: widget.settings,
            section: widget.section,
            permissions: widget.permissions,
            enabled: widget.enabled && !guardando,
            onChange: () => setState(() {}),
          ),
          if (_pideContrasena) ...[
            const SizedBox(height: 16),
            Notice(
              widget.settings.flag('img_pwd')
                  ? 'Al activar el acceso con imágenes, define una secuencia '
                        'nueva de cuatro imágenes.'
                  : 'Al desactivar el acceso con imágenes, define una '
                        'contraseña nueva de cuatro dígitos.',
            ),
            TextFormField(
              controller: widget.nuevaContrasena,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              obscureText: true,
              validator: widget.validarContrasena,
              decoration: InputDecoration(
                labelText: 'Nueva contraseña del alumno',
                helperText: widget.settings.flag('img_pwd')
                    ? 'Usa cuatro imágenes; puedes repetirlas.'
                    : 'Usa exactamente cuatro dígitos. Puedes repetirlos.',
              ),
            ),
            TextFormField(
              controller: widget.repetirContrasena,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              obscureText: true,
              validator: (value) => value == widget.nuevaContrasena.text
                  ? null
                  : 'Las contraseñas no coinciden.',
              decoration: const InputDecoration(
                labelText: 'Repetir nueva contraseña',
              ),
            ),
          ],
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
}
