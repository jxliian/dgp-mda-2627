import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../../services/profile_photos.dart';
import '../theme.dart';
import 'action_tile.dart';
import 'notice.dart';
import 'user_avatar.dart';

/// Selector común para cuentas nuevas, administración y ajustes propios.
class ProfilePhotoEditor extends StatefulWidget {
  const ProfilePhotoEditor({
    super.key,
    required this.user,
    required this.onSelected,
    this.photo,
    this.enabled = true,
    this.label = 'Cambiar la foto',
    this.onBusyChanged,
    this.onError,
    this.localOnly = true,
    this.asTile = false,
    this.vertical = false,
    this.height,
    this.edge = Paleta.terracota,
    this.showTileSubtitle = true,
    this.showTileEdge = true,
    this.tileImageSize,
    this.asCameraButton = false,
    this.cameraError = false,
    this.cameraErrorMessage,
    this.cameraButtonSize = Medidas.avatarCamara,
  });

  final AppUser user;
  final Uint8List? photo;
  final bool enabled;
  final String label;
  final Future<void> Function(Uint8List) onSelected;
  final ValueChanged<bool>? onBusyChanged;
  final ValueChanged<String?>? onError;
  final bool localOnly;

  /// En los ajustes del alumnado se muestra como ficha grande pulsable
  /// simétrica al resto de opciones, en lugar de botón suelto.
  final bool asTile;
  final bool vertical;
  final double? height;
  final Color edge;
  final bool showTileSubtitle;
  final bool showTileEdge;
  final double? tileImageSize;

  /// Presenta solo el selector circular de archivo para reutilizar la misma
  /// validación y carga desde la pantalla dedicada a elegir foto.
  final bool asCameraButton;

  /// Muestra la X roja de error manteniendo la foto de perfil como fondo.
  final bool cameraError;
  final String? cameraErrorMessage;

  /// Tamaño adaptable de la cámara en la pantalla de selección de foto.
  final double cameraButtonSize;

  @override
  State<ProfilePhotoEditor> createState() => _ProfilePhotoEditorState();
}

class _ProfilePhotoEditorState extends State<ProfilePhotoEditor> {
  bool busy = false;
  String? error;

  Future<void> select() async {
    if (busy || !widget.enabled) return;
    var etapa = 'seleccionar el archivo';
    setState(() {
      busy = true;
      error = null;
    });
    widget.onError?.call(null);
    widget.onBusyChanged?.call(true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Imágenes PNG, JPEG o WebP',
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
            mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      etapa = 'leer el archivo';
      if (await file.length() > 5 * 1024 * 1024) {
        throw const FormatException('Elige una imagen de hasta 5 MB.');
      }
      final contenido = await file.readAsBytes();
      etapa = 'procesar la imagen';
      final bytes = await prepareProfilePhoto(contenido);
      if (!mounted) return;
      await widget.onSelected(bytes);
    } on Object catch (exception) {
      if (mounted) {
        final message = exception is FormatException
            ? exception.message.toString()
            : 'No se ha podido $etapa: ${exception.toString()}';
        if (widget.onError != null) {
          widget.onError!(message);
        } else {
          setState(() => error = message);
        }
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  String get _dondeSeGuarda => widget.localOnly
      ? 'Solo en esta demostración.'
      : 'Se guarda en el servidor.';

  @override
  Widget build(BuildContext context) {
    if (widget.asCameraButton) return _botonCamara(context);
    if (widget.asTile) {
      final apretado = Pantalla.letraGrande(context);
      final tamanoFoto = widget.vertical
          ? (apretado ? 80.0 : 148.0)
          : (apretado ? 84.0 : 104.0);
      final activo = widget.enabled && !busy;
      final ficha = Semantics(
        button: true,
        enabled: activo,
        child: ActionTile(
          title: busy ? 'Guardando foto…' : widget.label,
          subtitle: widget.showTileSubtitle ? _dondeSeGuarda : null,
          icon: Icons.add_a_photo_outlined,
          leading: UserAvatar(
            user: widget.user,
            size: widget.tileImageSize ?? tamanoFoto,
            preview: widget.photo,
          ),
          vertical: widget.vertical,
          height: widget.height,
          edge: widget.edge,
          showEdge: widget.showTileEdge,
          onTap: activo ? select : null,
        ),
      );
      if (error == null) return ficha;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [ficha, Notice(error!, error: true)],
      );
    }
    return Center(
      child: Column(
        children: [
          UserAvatar(user: widget.user, size: 130, preview: widget.photo),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: widget.enabled && !busy ? select : null,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(busy ? 'Guardando foto…' : widget.label),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              // Dónde se guarda, en cuatro palabras: el párrafo largo que
              // había aquí ocupaba media columna para decir lo mismo.
              _dondeSeGuarda,
              textAlign: TextAlign.center,
            ),
          ),
          if (error != null) Notice(error!, error: true),
        ],
      ),
    );
  }

  Widget _botonCamara(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activo = widget.enabled && !busy;
    final etiqueta = widget.cameraError
        ? widget.cameraErrorMessage ??
              'No se ha podido cambiar la foto. Revisa el formato y la conexión.'
        : busy
        ? 'Preparando foto'
        : widget.photo == null
        ? widget.label
        : 'Cambiar la foto seleccionada';
    final lado = widget.cameraButtonSize;
    final fotoDeFondo = Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: UserAvatar(
            user: widget.user,
            size: lado,
            preview: widget.photo,
          ),
        ),
        Positioned.fill(
          child: ColoredBox(
            color: widget.cameraError
                ? scheme.error.withValues(alpha: .64)
                : scheme.scrim.withValues(alpha: .58),
          ),
        ),
        Center(
          child: busy
              ? CircularProgressIndicator(
                  color: scheme.onPrimary,
                  strokeWidth: 4,
                  semanticsLabel: 'Preparando foto',
                )
              : Icon(
                  widget.cameraError
                      ? Icons.close_rounded
                      : Icons.photo_camera_outlined,
                  size: lado * (widget.cameraError ? .56 : .46),
                  color: widget.cameraError ? scheme.onError : scheme.onPrimary,
                ),
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: etiqueta,
          child: Semantics(
            button: true,
            enabled: activo,
            label: etiqueta,
            liveRegion: widget.cameraError,
            child: Material(
              color: Colors.transparent,
              shape: CircleBorder(
                side: BorderSide(
                  color: widget.cameraError ? scheme.error : scheme.outline,
                  width: Medidas.trazoGrueso,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: activo ? select : null,
                child: SizedBox.square(dimension: lado, child: fotoDeFondo),
              ),
            ),
          ),
        ),
        if (widget.photo != null) ...[
          const SizedBox(height: 8),
          Text(
            'Foto lista para guardar',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
        if (error != null) Notice(error!, error: true),
      ],
    );
  }
}
