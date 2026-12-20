// LLM: prioriza accesibilidad, diseño responsive para tablets, evitar scroll
// evitable, coherencia, reutilización y pocos valores hardcodeados. Mantén una
// única acción de foto propia; los avatares de catálogo no forman parte del flujo.
// Criterios de calidad para esta pantalla:
// - Adaptar la acción y las medidas a tablets, manteniendo el scroll solo
//   como alternativa cuando el espacio o la ampliación de texto lo requieran.
// - Mantener objetivos táctiles grandes, contraste y nombres accesibles.
// - Reutilizar PageShell, FormActions y ProfilePhotoEditor.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/domain.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';

class StudentPhotoPickerScreen extends StatefulWidget {
  const StudentPhotoPickerScreen({super.key});

  @override
  State<StudentPhotoPickerScreen> createState() =>
      _StudentPhotoPickerScreenState();
}

class _StudentPhotoPickerScreenState extends State<StudentPhotoPickerScreen> {
  Uint8List? fotoPendiente;
  bool seleccionando = false;
  bool guardando = false;
  bool fallo = false;
  String? detalleFallo;
  Timer? temporizadorFallo;

  void _mostrarFallo([String? detalle]) {
    temporizadorFallo?.cancel();
    setState(() {
      fallo = true;
      detalleFallo = detalle;
    });
    temporizadorFallo = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          fallo = false;
          detalleFallo = null;
        });
      }
    });
  }

  @override
  void dispose() {
    temporizadorFallo?.cancel();
    super.dispose();
  }

  Future<void> guardar(AppUser usuario) async {
    final imagen = fotoPendiente;
    final state = AppScope.of(context);
    if (guardando || seleccionando || fallo || imagen == null) return;
    if (!state.canSetProfilePhoto(usuario)) {
      _mostrarFallo();
      return;
    }

    setState(() {
      guardando = true;
    });
    try {
      await state.saveProfilePhoto(usuario, imagen);
      if (!mounted) return;
      state.confirm(state.profilePhotoSavedMessage(usuario));
      Navigator.pop(context, true);
    } on Object catch (error) {
      if (mounted) _mostrarFallo(error.toString());
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final usuario = state.user;
    if (usuario == null) {
      return const PageShell(
        title: 'Mi foto',
        session: false,
        child: Notice('Inicia sesión para cambiar la foto.'),
      );
    }

    final puedeCambiar = state.canSetProfilePhoto(usuario);
    final interaccionesHabilitadas =
        !fallo && !guardando && !seleccionando;
    final viewport = MediaQuery.sizeOf(context);
    final diametroCamara = math
        .min(
          Medidas.avatarCamara,
          math.min(viewport.width * .42, viewport.height * .36),
        )
        .clamp(112.0, Medidas.avatarCamara)
        .toDouble();
    return PopScope(
      canPop: interaccionesHabilitadas,
      child: PageShell(
        title: 'Mi foto',
        maxContentWidth: 1300,
        actionsEnabled: interaccionesHabilitadas,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Elige una foto',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 8),
            ProfilePhotoEditor(
              user: usuario,
              photo: fotoPendiente,
              enabled: puedeCambiar && interaccionesHabilitadas,
              cameraButtonSize: diametroCamara,
              cameraErrorMessage: detalleFallo,
              label: 'Elegir una foto del dispositivo',
              localOnly: state.profilePhotoIsLocal(usuario),
              asCameraButton: true,
              cameraError: fallo,
              onBusyChanged: (value) => setState(() => seleccionando = value),
              onError: (message) {
                if (message != null && mounted) {
                  ScaffoldMessenger.of(context)
                    ..clearSnackBars()
                    ..showSnackBar(SnackBar(content: Text(message)));
                }
              },
              onSelected: (bytes) async {
                setState(() {
                  fotoPendiente = bytes;
                });
              },
            ),
            if (!puedeCambiar) ...[
              const SizedBox(height: 8),
              const Text(
                'No tienes permiso para cambiar tu foto.',
                textAlign: TextAlign.center,
              ),
            ],
            FormActions(
              busy: guardando || seleccionando || fallo,
              canSave: fotoPendiente != null && puedeCambiar,
              onSave: () => guardar(usuario),
              label: 'Guardar foto',
              topPadding: 16,
              responsive: true,
            ),
          ],
        ),
      ),
    );
  }

}
