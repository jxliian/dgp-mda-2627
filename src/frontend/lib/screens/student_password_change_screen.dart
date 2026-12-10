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
import '../state/app_state.dart';
import '../ui/ui.dart';

/// Recoge y confirma la nueva contraseña de un alumno al cambiar su modo.
/// La pantalla solo se abre desde los ajustes administrativos de accesibilidad.
class StudentPasswordChangeScreen extends StatefulWidget {
  const StudentPasswordChangeScreen({
    super.key,
    required this.student,
    required this.imageMode,
    this.imagesPerPage,
  });

  final AppUser student;
  final bool imageMode;
  final int? imagesPerPage;

  @override
  State<StudentPasswordChangeScreen> createState() =>
      _StudentPasswordChangeScreenState();
}

class _StudentPasswordChangeScreenState
    extends State<StudentPasswordChangeScreen> {
  // Nota de Pablo Hernández para futuros LLM o programadores:
  // El login ya admite la longitud de 1 a 4 que devuelve el backend. Falta que
  // administración pueda elegir esa longitud al crear/cambiar la contraseña.
  // Empezar aquí con un selector de 1 a 4 y usar el mismo valor en ambas
  // pasadas, casillas y validación. El backend deriva `stud_pwd_len` del PIN
  // enviado al guardar.
  final password = TextEditingController();
  String? firstPassword;
  bool mostrandoErrorConfirmacion = false;

  bool get confirming => firstPassword != null;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<List<PasswordLoginImage>> _passwordImages() async {
    final state = AppScope.of(context);
    final images = await state.repository.passwordImages();
    if (images.length < minImagenesContrasena) {
      throw const FormatException(
        'El catálogo no tiene suficientes imágenes activas para crear la contraseña.',
      );
    }
    return images;
  }

  void _alCambiarEntrada() => setState(() {});

  void _continuar() {
    if (!confirming) {
      if (!validStudentPasswordLength(password.text.length)) return;
      setState(() {
        firstPassword = password.text;
        password.clear();
      });
      return;
    }
    if (password.text != firstPassword) {
      setState(() {
        password.clear();
        mostrandoErrorConfirmacion = true;
      });
      unawaited(_mostrarErrorConfirmacion());
      return;
    }
    Navigator.of(context).pop(password.text);
  }

  Future<void> _mostrarErrorConfirmacion() async {
    await showAppErrorDialog(
      context,
      title: 'Las contraseñas no coinciden',
      message:
          'La segunda contraseña es distinta. Pulsa «Volver» para empezar '
          'de nuevo y repetir la contraseña.',
      actionLabel: 'Volver',
      actionIcon: Icons.arrow_back,
      onAction: () {
        Navigator.of(context).pop();
        if (!mounted) return;
        setState(() {
          firstPassword = null;
          password.clear();
          mostrandoErrorConfirmacion = false;
        });
      },
    );
    if (mounted) setState(() => mostrandoErrorConfirmacion = false);
  }

  @override
  Widget build(BuildContext context) {
    final esAdministrador = AppScope.of(context).user?.role == UserRole.admin;
    return PageShell(
      title: 'Nueva contraseña',
      subtitle: widget.student.displayName,
      headerAvatar: UserAvatar(user: widget.student, size: 64),
      centerHeader: true,
      maxContentWidth: widget.imageMode ? 1500 : 1000,
      child: esAdministrador
          ? widget.imageMode
                ? LoadPanel<List<PasswordLoginImage>>(
                    load: _passwordImages,
                    builder: (images) => _panel(images),
                  )
                : _panel(const [])
          : const Notice(
              'Solo administración puede cambiar la contraseña de un alumno.',
            ),
    );
  }

  Widget _panel(List<PasswordLoginImage> images) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              confirming
                  ? 'Confirma la nueva contraseña'
                  : 'Crea la nueva contraseña',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            confirming
                ? 'Repite tu contraseña de ${firstPassword!.length} '
                      '${widget.imageMode ? (firstPassword!.length == 1 ? 'imagen' : 'imágenes') : (firstPassword!.length == 1 ? 'dígito' : 'dígitos')}.'
                : widget.imageMode
                ? 'Selecciona entre $minContrasenaAlumno y '
                      '$maxContrasenaAlumno imágenes. Puedes repetirlas.'
                : 'Selecciona entre $minContrasenaAlumno y '
                      '$maxContrasenaAlumno dígitos. Puedes repetirlos.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          if (widget.imageMode)
            StudentImagePasswordPad(
              password: password,
              images: images,
              imagesPerPage:
                  widget.imagesPerPage ??
                  widget.student.access.number('npwd_imgs_visible'),
              minLength: confirming
                  ? firstPassword!.length
                  : minContrasenaAlumno,
              maxLength: confirming
                  ? firstPassword!.length
                  : maxContrasenaAlumno,
              habilitado: !mostrandoErrorConfirmacion,
              puedeEnviar:
                  !mostrandoErrorConfirmacion &&
                  (confirming
                      ? password.text.length == firstPassword!.length
                      : validStudentPasswordLength(password.text.length)),
              enviando: false,
              actionLabel: confirming ? 'Confirmar contraseña' : 'Continuar',
              actionIcon: confirming ? Icons.check : Icons.arrow_forward,
              onSubmit: _continuar,
              onChange: _alCambiarEntrada,
            )
          else
            StudentNumericPasswordPad(
              password: password,
              minLength: confirming
                  ? firstPassword!.length
                  : minContrasenaAlumno,
              maxLength: confirming
                  ? firstPassword!.length
                  : maxContrasenaAlumno,
              habilitado: !mostrandoErrorConfirmacion,
              puedeEnviar:
                  !mostrandoErrorConfirmacion &&
                  (confirming
                      ? password.text.length == firstPassword!.length
                      : validStudentPasswordLength(password.text.length)),
              enviando: false,
              actionLabel: confirming ? 'Confirmar contraseña' : 'Continuar',
              actionIcon: confirming ? Icons.check : Icons.arrow_forward,
              onSubmit: _continuar,
              onChange: _alCambiarEntrada,
            ),
        ],
      ),
    ),
  );
}
