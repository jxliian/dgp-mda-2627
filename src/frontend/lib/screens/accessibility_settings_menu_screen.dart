// Criterios de calidad: navegación estable, botones grandes para tablets,
// foco y etiquetas accesibles, distribución responsive y reutilización de
// pantallas. Los iconos son placeholders y están preparados para sustituirse
// por pictogramas de un proveedor compartido de ARASAAC.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'access_editor.dart';
import 'access_settings_screen.dart';

/// Menú común de accesibilidad para el alumnado y quien administra su cuenta.
class AccessibilitySettingsMenuScreen extends StatefulWidget {
  const AccessibilitySettingsMenuScreen({
    super.key,
    required this.user,
    this.managePermissions = false,
    this.enabled = true,
  });

  final AppUser user;
  final bool managePermissions;
  final bool enabled;

  @override
  State<AccessibilitySettingsMenuScreen> createState() =>
      _AccessibilitySettingsMenuScreenState();
}

class _AccessibilitySettingsMenuScreenState
    extends State<AccessibilitySettingsMenuScreen> {
  late AccessSettings ajustes;

  bool get _esAdministrador =>
      AppScope.of(context).user?.role == UserRole.admin &&
      widget.managePermissions;

  @override
  void initState() {
    super.initState();
    ajustes = widget.user.access.copy();
  }

  Future<void> _abrirCategoria(AccessSettingsSection section) async {
    final actualizados = await openPage<AccessSettings>(
      context,
      AccessSettingsScreen(
        user: widget.user,
        settings: ajustes.copy(),
        section: section,
        permissions: _esAdministrador,
        enabled: widget.enabled,
      ),
    );
    if (!mounted || actualizados == null) return;
    setState(() => ajustes = actualizados.copy());
  }

  @override
  Widget build(BuildContext context) => PopScope<AccessSettings>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.of(context).pop(ajustes.copy());
    },
    child: PageShell(
      title: 'Accesibilidad',
      subtitle: widget.user.displayName,
      centerHeader: true,
      headerAvatar: UserAvatar(
        user: widget.user,
        size: Medidas.avatarCabeceraAlumno,
      ),
      child: _menu(),
    ),
  );

  Widget _menu() => LayoutBuilder(
    builder: (context, constraints) {
      final categorias = <_CategoriaAccesibilidad>[
        _CategoriaAccesibilidad(
          titulo: 'Personalización',
          icono: Icons.tune,
          alPulsar: () =>
              _abrirCategoria(AccessSettingsSection.personalization),
        ),
        _CategoriaAccesibilidad(
          titulo: 'Apoyos',
          icono: Icons.volunteer_activism_outlined,
          alPulsar: () => _abrirCategoria(AccessSettingsSection.supports),
        ),
        if (_esAdministrador)
          _CategoriaAccesibilidad(
            titulo: 'Acciones',
            icono: Icons.rule_folder_outlined,
            alPulsar: () => _abrirCategoria(AccessSettingsSection.actions),
          ),
      ];
      final columnas = categorias.length == 3 && constraints.maxWidth >= 700
          ? 3
          : constraints.maxWidth >= 580
          ? 2
          : 1;
      final espacio = columnas == 1 ? 12.0 : 20.0;
      final ancho =
          (constraints.maxWidth - espacio * (columnas - 1)) / columnas;
      final altura = (ancho * .82).clamp(210.0, 390.0).toDouble();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.enabled) ...[
            const Notice(
              'Estos ajustes están protegidos. Pide ayuda al administrador.',
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: espacio,
            runSpacing: espacio,
            alignment: WrapAlignment.center,
            children: [
              for (final categoria in categorias)
                SizedBox(
                  width: ancho,
                  child: ActionTile(
                    title: categoria.titulo,
                    icon: categoria.icono,
                    leading: _pictograma(context, categoria.icono, ancho),
                    vertical: true,
                    showEdge: false,
                    height: altura,
                    onTap: widget.enabled ? categoria.alPulsar : null,
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );

  /// La caja mantiene su tamaño y encaje aunque se sustituya el icono por un
  /// pictograma ARASAAC resuelto desde el proveedor común de la aplicación.
  Widget _pictograma(BuildContext context, IconData icono, double ancho) {
    final scheme = Theme.of(context).colorScheme;
    final lado = (ancho * .56).clamp(100.0, 220.0).toDouble();
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
          border: Border.all(
            color: scheme.outlineVariant,
            width: Medidas.trazo,
          ),
        ),
        child: Icon(icono, size: lado * .72, color: scheme.onPrimaryContainer),
      ),
    );
  }
}

class _CategoriaAccesibilidad {
  const _CategoriaAccesibilidad({
    required this.titulo,
    required this.icono,
    required this.alPulsar,
  });

  final String titulo;
  final IconData icono;
  final VoidCallback alPulsar;
}
