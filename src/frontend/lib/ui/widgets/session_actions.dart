import 'package:flutter/material.dart';
import '../../screens/settings_screen.dart';
import '../../state/app_state.dart';
import '../routes.dart';
import '../theme.dart';
import 'bar_action.dart';
import 'icon_action.dart';
import 'user_avatar.dart';

/// Acciones de la sesión iniciada: inicio y salir.
///
/// Viven en la barra superior, junto a las acciones de cada pantalla, para que
/// no haya una segunda barra abajo repitiendo la navegación.
class SessionActions extends StatefulWidget {
  const SessionActions({
    super.key,
    this.compact = false,
    this.enabled = true,
  });

  /// En pantalla estrecha las acciones se quedan en iconos con nombre
  /// accesible: con la letra muy ampliada, los botones con texto ocupaban
  /// demasiado alto.
  final bool compact;
  final bool enabled;

  @override
  State<SessionActions> createState() => _SessionActionsState();
}

class _SessionActionsState extends State<SessionActions> {
  bool saliendo = false;

  Future<void> cerrarSesion() async {
    setState(() => saliendo = true);
    try {
      await AppScope.of(context).logout();
    } on Object catch (e) {
      if (mounted) {
        setState(() => saliendo = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se ha podido salir: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AppScope.of(context).user == null) return const SizedBox.shrink();
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: widget.compact ? _iconos(context) : _botones(context),
    );
  }

  List<Widget> _iconos(BuildContext context) => [
    IconAction(
      icon: Icons.home_outlined,
      concept: 'inicio',
      label: 'Inicio',
      onPressed: widget.enabled ? () => goHome(context) : null,
    ),
    IconAction(
      icon: Icons.logout,
      concept: 'salir',
      label: 'Salir',
      onPressed: !widget.enabled || saliendo ? null : cerrarSesion,
    ),
  ];

  List<Widget> _botones(BuildContext context) => [
    BarAction(
      icon: Icons.home_outlined,
      concept: 'inicio',
      label: 'Inicio',
      onPressed: widget.enabled ? () => goHome(context) : null,
    ),
    BarAction(
      icon: Icons.logout,
      concept: 'salir',
      label: saliendo ? 'Saliendo…' : 'Salir',
      onPressed: !widget.enabled || saliendo ? null : cerrarSesion,
    ),
  ];
}

/// Foto del usuario conectado en la barra superior; cuando tiene permiso,
/// funciona como botón para abrir sus ajustes.
class SessionAvatar extends StatelessWidget {
  const SessionAvatar({
    super.key,
    this.size = _tamanoPredeterminado,
    this.openSettings = true,
  });

  static const _tamanoPredeterminado =
      Medidas.alturaBotonMenor - Medidas.trazoGrueso * 2;

  final double size;
  final bool openSettings;

  /// La marca de guardado: aparece pegada a la foto y se va sola.
  Widget _conTick(BuildContext context, Widget avatar, String? mensaje) {
    if (mensaje == null) return avatar;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -6,
          bottom: -6,
          child: Semantics(
            liveRegion: true,
            label: mensaje,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: scheme.surface,
                shape: BoxShape.circle,
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Paleta.bosque,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, size: 16, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    final avatar = _conTick(
      context,
      UserAvatar(user: user, size: size),
      state.confirmation,
    );
    if (!state.canEditOwnSettings || !openSettings) return avatar;
    final radio = BorderRadius.circular(Medidas.radioTarjeta);
    return Tooltip(
      message: 'Ajustes',
      child: Semantics(
        button: true,
        label: 'Ajustes',
        child: Stack(
          children: [
            ExcludeSemantics(child: avatar),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => openPage(context, const SettingsScreen()),
                  borderRadius: radio,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
