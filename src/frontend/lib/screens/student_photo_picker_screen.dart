// Criterios de calidad para esta pantalla:
// - Adaptar la cuadrícula y las acciones a tablets, manteniendo el scroll solo
//   como alternativa cuando el espacio o la ampliación de texto lo requieran.
// - Mantener objetivos táctiles grandes, contraste y nombres accesibles.
// - Reutilizar PageShell, PagedItems, FormActions y ProfilePhotoEditor.
// - Los avatares de catálogo se conectarán en el futuro a una fuente compartida.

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
    final escalaTexto = Pantalla.escalaDeTexto(context);
    // Se mantienen seis elementos por página: tres columnas y dos filas como
    // máximo. El paginador reduce esa cantidad si se amplía mucho el texto.
    final elementosPorPagina = Medidas.marcadoresPorPagina;
    final filasPorPagina = (elementosPorPagina / 3).ceil();
    final reservaCabecera = viewport.width >= Pantalla.media ? 150.0 : 190.0;
    final anchoContenido = math.min(viewport.width, 1300.0) -
        (viewport.width < Pantalla.compacta ? 36.0 : 96.0);
    final anchoRejilla = math.max(
      0.0,
      anchoContenido -
          (anchoContenido >= Pantalla.compacta
              ? PagedItems.lateralNavigationSlotWidth * 2
              : 0),
    );
    final diametroPorAncho =
        ((anchoRejilla - 36) / 3).clamp(48.0, Medidas.avatarMarcador);
    // Reserva espacio para título, cámara, rótulo, paginación y acciones.
    // Así los círculos se reducen antes de que la pantalla necesite scroll.
    final diametroPorAlto =
        ((viewport.height - reservaCabecera - 36 - 205 * escalaTexto) /
                (filasPorPagina + 1.15))
            .clamp(48.0, Medidas.avatarMarcador);
    final diametro = math.min(diametroPorAncho, diametroPorAlto).toDouble();
    final diametroCamara = math
        .min(Medidas.avatarCamara, diametro * 1.15)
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
            const SizedBox(height: 8),
            if (!puedeCambiar)
              const Text(
                'No tienes permiso para cambiar tu foto.',
                textAlign: TextAlign.center,
              )
            else
              Semantics(
                header: true,
                child: Text(
                  'Avatares por defecto',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            const SizedBox(height: 8),
            PagedItems<int>(
              items: _avataresProvisionales,
              builder: (indice) => _avatarProvisional(indice, diametro),
              pageSize: elementosPorPagina,
              adaptPageSizeToTextScale: false,
              grid: true,
              maxColumns: 3,
              minCardWidth: diametro,
              fillGridWidth: true,
              gridItemHeight: diametro,
              hideNavigationWhenSinglePage: true,
              compactPageIndicator: true,
              showPageDots: true,
              sideNavigationBreakpoint: Pantalla.compacta,
              navigationEnabled: interaccionesHabilitadas,
            ),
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

  Widget _avatarProvisional(int _, double diametro) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ExcludeSemantics(
        child: Container(
          width: diametro,
          height: diametro,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            shape: BoxShape.circle,
            border: Border.all(color: scheme.outline, width: Medidas.trazo),
          ),
          child: Icon(
            Icons.person_outline,
            size: diametro * .58,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  // ========================================================================
  // PLACEHOLDERS TEMPORALES: estos 24 círculos repetidos NO son avatares
  // seleccionables ni representan recursos reales. Sustituirlos por el
  // catálogo de avatares que proporcione la aplicación (desde un proveedor
  // compartido) y activar selección/guardado cuando exista ese contrato.
  // No son pictogramas ARASAAC: los avatares de identidad necesitan un
  // catálogo/contrato propio, separado del futuro proveedor de pictogramas.
  // ========================================================================
  static final List<int> _avataresProvisionales = List<int>.unmodifiable(
    List<int>.generate(24, (index) => index),
  );
}
