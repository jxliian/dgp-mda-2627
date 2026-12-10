import 'dart:async';
import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/student_login_settings.dart';
import '../models/validation.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';

/// Primero el conjunto disponible, después la secuencia y su confirmación.
/// Devuelve un borrador; el llamador guarda cantidad y contraseña juntas.
class StudentPasswordChangeScreen extends StatefulWidget {
  const StudentPasswordChangeScreen({
    super.key,
    required this.student,
    required this.imageMode,
    this.initialSymbolCount,
  });

  final AppUser student;
  final bool imageMode;
  final int? initialSymbolCount;

  @override
  State<StudentPasswordChangeScreen> createState() =>
      _StudentPasswordChangeScreenState();
}

class _StudentPasswordChangeScreenState
    extends State<StudentPasswordChangeScreen> {
  // Nota de Pablo Hernández para futuros LLM o programadores:
  // El backend deriva stud_pwd_len de la secuencia enviada (de 1 a 4).
  // La cantidad de símbolos disponibles es otro ajuste: no es la longitud.
  // Un selector explícito de longitud puede añadirse sin mezclar ambos valores.
  final password = TextEditingController();
  final quantity = TextEditingController();
  final quantityForm = GlobalKey<FormState>();
  bool quantityChosen = false;
  late int symbolCount;
  String? firstPassword;
  bool mostrandoErrorConfirmacion = false;

  bool get confirming => firstPassword != null;
  int get limit => firstPassword?.length ?? maxContrasenaAlumno;
  bool get canContinue =>
      !mostrandoErrorConfirmacion &&
      studentPasswordSymbolsError(password.text, symbolCount) == null &&
      (!confirming || password.text.length == limit);

  @override
  void initState() {
    super.initState();
    symbolCount =
        widget.initialSymbolCount ??
        widget.student.access.number('npwd_imgs_visible');
    quantity.text = '$symbolCount';
  }

  @override
  void dispose() {
    password.dispose();
    quantity.dispose();
    super.dispose();
  }

  void _chooseQuantity() {
    if (!quantityForm.currentState!.validate()) return;
    setState(() {
      symbolCount = int.parse(quantity.text);
      quantityChosen = true;
      firstPassword = null;
      password.clear();
    });
  }

  void _changeQuantity() => setState(() {
    quantityChosen = false;
    firstPassword = null;
    password.clear();
  });

  Future<List<PasswordLoginImage>> _passwordImages() async {
    final images = await AppScope.of(context).repository.passwordImages();
    if (List.generate(
      symbolCount,
      (id) => id,
    ).any((id) => !images.any((image) => image.id == id))) {
      throw const FormatException(
        'Faltan pictogramas de este conjunto. Elige otra cantidad o pide '
        'al administrador que revise el catálogo.',
      );
    }
    return images;
  }

  void _continuar() {
    if (!canContinue) return;
    if (!confirming) {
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
    Navigator.of(context).pop(
      StudentPasswordDraft(password: password.text, symbolCount: symbolCount),
    );
  }

  Future<void> _mostrarErrorConfirmacion() async {
    await showAppErrorDialog(
      context,
      title: 'Las contraseñas no coinciden',
      message: 'Pulsa «Volver» para crear y confirmar la contraseña de nuevo.',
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
  Widget build(BuildContext context) => PageShell(
    title: quantityChosen ? 'Nueva contraseña' : 'Símbolos del acceso',
    subtitle: widget.student.displayName,
    headerAvatar: UserAvatar(user: widget.student, size: 64),
    centerHeader: true,
    maxContentWidth: widget.imageMode ? 1500 : 1000,
    child: AppScope.of(context).user?.role != UserRole.admin
        ? const Notice(
            'Solo administración puede cambiar la contraseña de un alumno.',
          )
        : !quantityChosen
        ? _quantityForm()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: mostrandoErrorConfirmacion
                      ? null
                      : _changeQuantity,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Cambiar cantidad'),
                ),
              ),
              if (widget.imageMode)
                LoadPanel<List<PasswordLoginImage>>(
                  load: _passwordImages,
                  builder: _panel,
                )
              else
                _panel(const []),
            ],
          ),
  );

  Widget _quantityForm() => Form(
    key: quantityForm,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.imageMode
              ? '¿Cuántos pictogramas tendrá disponibles?'
              : '¿Cuántos números tendrá disponibles?',
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const ValueKey('password-image-count'),
          controller: quantity,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          validator: passwordImageCountError,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onFieldSubmitted: (_) => _chooseQuantity(),
          decoration: const InputDecoration(
            labelText: 'Cantidad de símbolos del acceso',
            helperText: 'Entre 1 y 10. La contraseña solo usará esos símbolos.',
            helperMaxLines: 3,
            errorMaxLines: 3,
          ),
        ),
        FormActions(
          busy: false,
          onSave: _chooseQuantity,
          label: 'Elegir contraseña',
        ),
      ],
    ),
  );

  Widget _panel(List<PasswordLoginImage> images) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            confirming
                ? 'Confirma la nueva contraseña'
                : 'Crea la nueva contraseña',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            confirming
                ? 'Repite la misma secuencia.'
                : 'Elige entre 1 y 4 símbolos de los disponibles. Puedes repetirlos.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          if (widget.imageMode)
            SizedBox(
              height: (MediaQuery.sizeOf(context).height - 350).clamp(
                240.0,
                600.0,
              ),
              child: StudentImagePasswordPad(
                password: password,
                images: images,
                visibleCount: symbolCount,
                minLength: confirming ? limit : minContrasenaAlumno,
                maxLength: limit,
                habilitado: !mostrandoErrorConfirmacion,
                puedeEnviar: canContinue,
                enviando: false,
                actionLabel: confirming ? 'Confirmar contraseña' : 'Continuar',
                actionIcon: confirming ? Icons.check : Icons.arrow_forward,
                onSubmit: _continuar,
                onChange: () => setState(() {}),
              ),
            )
          else
            StudentNumericPasswordPad(
              password: password,
              visibleCount: symbolCount,
              minLength: confirming ? limit : minContrasenaAlumno,
              maxLength: limit,
              habilitado: !mostrandoErrorConfirmacion,
              puedeEnviar: canContinue,
              enviando: false,
              actionLabel: confirming ? 'Confirmar contraseña' : 'Continuar',
              actionIcon: confirming ? Icons.check : Icons.arrow_forward,
              onSubmit: _continuar,
              onChange: () => setState(() {}),
            ),
        ],
      ),
    ),
  );
}
