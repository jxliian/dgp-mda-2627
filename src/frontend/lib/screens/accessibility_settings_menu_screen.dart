// Criterios de calidad: navegación estable, botones grandes para tablets,
// foco y etiquetas accesibles, distribución responsive y reutilización de
// pantallas. Los iconos son placeholders y están preparados para sustituirse
// por pictogramas de un proveedor compartido de ARASAAC.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../services/pictogram_provider.dart';
import '../state/app_state.dart';
import '../services/api_client.dart';
import '../ui/ui.dart';
import 'access_editor.dart';
import 'access_settings_screen.dart';

/// Menú de accesibilidad compartido por alumno, administración, personal y familia.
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
      child: _contenidoAutorizado(),
    ),
  );

  Widget _contenidoAutorizado() {
    final state = AppScope.of(context);
    final actor = state.user;
    if (actor?.role == UserRole.admin ||
        (actor?.role == UserRole.student &&
            actor?.username == widget.user.username &&
            state.canEditOwnSettings)) {
      return _menu();
    }
    if (actor?.role != UserRole.parent && actor?.role != UserRole.staff) {
      return const Notice('No tienes permiso para modificar estos ajustes.');
    }
    return LoadPanel<AppUser>(
      load: () async {
        final students = await state.repository.linkedStudents(
          actor!,
          includeAccessibility: true,
        );
        final student = students
            .where((s) => s.username == widget.user.username)
            .firstOrNull;
        if (student == null) {
          throw const ApiException('No tienes acceso a este alumno.');
        }
        ajustes = student.access.copy();
        return student;
      },
      builder: (_) => _menu(),
    );
  }

  Widget _menu() => LayoutBuilder(
    builder: (context, constraints) {
      final categorias = AccessSettingsSection.values
          .where(
            (section) =>
                section != AccessSettingsSection.actions || _esAdministrador,
          )
          .toList();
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
                    title: categoria.title,
                    icon: categoria.icon,
                    leading: _pictograma(
                      context,
                      categoria.icon,
                      ancho,
                      concepto: categoria.concept,
                    ),
                    vertical: true,
                    showEdge: false,
                    height: altura,
                    onTap: widget.enabled
                        ? () => _abrirCategoria(categoria)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );

  /// La caja mantiene su tamaño y su encaje; dentro va el pictograma de
  /// ARASAAC que el proveedor común resuelve para ese concepto, y si no llega
  /// queda el icono.
  Widget _pictograma(
    BuildContext context,
    IconData icono,
    double ancho, {
    String? concepto,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final lado = (ancho * .56).clamp(100.0, 220.0).toDouble();
    final id = concepto == null ? null : Pictograms.delInterfaz(concepto);
    final respaldo = Icon(
      icono,
      size: lado * .72,
      color: scheme.onPrimaryContainer,
    );
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        alignment: Alignment.center,
        padding: EdgeInsets.all(id == null ? 0 : lado * .1),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
          border: Border.all(
            color: scheme.outlineVariant,
            width: Medidas.trazo,
          ),
        ),
        child: id == null
            ? respaldo
            : Image(
                image: Pictograms.compartido.imagen(id),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => respaldo,
                loadingBuilder: (context, child, progreso) =>
                    progreso == null ? child : respaldo,
              ),
      ),
    );
  }
}
