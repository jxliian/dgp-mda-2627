// Pautas de calidad: prioriza accesibilidad, diseño responsive, coherencia, reutilización,
// recursos ARASAAC compartidos y revisión de funcionamiento tras cada cambio.
import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../../screens/predefined_catalog_screen.dart';
import '../../screens/settings_screen.dart';
import '../../state/app_state.dart';
import '../routes.dart';
import '../theme.dart';
import 'icon_action.dart';
import 'user_avatar.dart';

/// Acciones de la sesión iniciada: inicio y salir.
///
/// Viven en la barra superior, junto a las acciones de cada pantalla, para que
/// no haya una segunda barra abajo repitiendo la navegación.
class SessionActions extends StatefulWidget {
  const SessionActions({
    super.key,
    this.enabled = true,
    this.extraActions = const [],
  });
  final bool enabled;
  final List<Widget> extraActions;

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
    final children = [...widget.extraActions, ..._iconos(context)];
    if (children.length <= 5) {
      return Wrap(
        spacing: 6,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
    }
    final porFila = (children.length / 2).ceil();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var inicio = 0; inicio < children.length; inicio += porFila)
          Padding(
            padding: EdgeInsets.only(top: inicio == 0 ? 0 : 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children.skip(inicio).take(porFila).toList(),
            ),
          ),
      ],
    );
  }

  static const _tamanoDelDibujo = Medidas.dibujoDeBarra;

  List<Widget> _iconos(BuildContext context) => [
    ..._bancosDeAdultos(context),
    IconAction(
      icon: Icons.home_outlined,
      concept: 'inicio',
      label: 'Inicio',
      iconSize: _tamanoDelDibujo,
      onPressed: widget.enabled ? () => goHome(context) : null,
    ),
    IconAction(
      icon: Icons.logout,
      concept: 'salir',
      label: 'Salir',
      iconSize: _tamanoDelDibujo,
      onPressed: !widget.enabled || saliendo ? null : cerrarSesion,
    ),
  ];

  List<Widget> _bancosDeAdultos(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    if (user == null ||
        (user.role != UserRole.parent && user.role != UserRole.staff)) {
      return const [];
    }
    final repository = state.repository;
    return [
      if (repository.canReadPredefinedTasks)
        IconAction(
          icon: Icons.collections_bookmark_outlined,
          concept: 'banco_tareas',
          label: 'Banco de tareas',
          iconSize: _tamanoDelDibujo,
          onPressed: !widget.enabled
              ? null
              : () => openPage<void>(
                  context,
                  PredefinedCatalogScreen<PredefinedTaskTemplate>(
                    title: 'Banco de tareas',
                    loadItems: repository.predefinedTasks,
                    emptyMessage: 'Todavía no hay tareas en el banco.',
                    selectable: false,
                    allowClassAssignment: user.role == UserRole.staff,
                  ),
                ),
        ),
      if (repository.canReadPredefinedSteps)
        IconAction(
          icon: Icons.format_list_numbered,
          concept: 'banco_pasos',
          label: 'Banco de pasos',
          iconSize: _tamanoDelDibujo,
          onPressed: !widget.enabled
              ? null
              : () => openPage<void>(
                  context,
                  PredefinedCatalogScreen<PredefinedStepTemplate>(
                    title: 'Banco de pasos',
                    loadItems: repository.predefinedSteps,
                    emptyMessage: 'Todavía no hay pasos en el banco.',
                    selectable: false,
                  ),
                ),
        ),
    ];
  }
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
