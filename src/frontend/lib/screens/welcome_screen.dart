// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Para pictogramas futuros (ARASAAC), facilitar su integración con recursos compartidos; no llamar la API desde cada pantalla.

import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'login_screen.dart';
import 'student_classes_screen.dart';

/// Portada: dos opciones grandes para iniciar el recorrido de acceso.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  _TipoAcceso? _accesoComprobando;

  Future<void> _abrirAcceso(Widget destino, _TipoAcceso tipo) async {
    if (_accesoComprobando != null) return;
    final repositorio = AppScope.of(context).repository;
    if (repositorio.isDemo) {
      await openPage(context, destino);
      return;
    }

    setState(() => _accesoComprobando = tipo);
    try {
      await repositorio.checkConnection();
      if (!mounted) return;
      await openPage(context, destino);
    } on Object catch (error) {
      if (!mounted) return;
      await showAppErrorDialog(
        context,
        title: 'No se pudo conectar con el servidor',
        message: _mensajeErrorConexion(error),
        actionLabel: 'Entendido',
        actionIcon: Icons.check_outlined,
        onAction: () => Navigator.of(context).pop(),
      );
    } finally {
      if (mounted) setState(() => _accesoComprobando = null);
    }
  }

  String _mensajeErrorConexion(Object error) {
    if (error is ApiException && error.message.trim().isNotEmpty) {
      return error.message;
    }
    return 'No se ha podido comprobar la conexión. Comprueba el servidor e inténtalo de nuevo.';
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'AUTOVIDA',
    headerAvatar: const BrandLogo(),
    centerHeader: true,
    session: false,
    showBackButton: false,
    maxContentWidth: 1500,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1500),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final enDosColumnas =
                constraints.maxWidth >= Pantalla.compacta &&
                !Pantalla.letraGrande(context);
            final anchoTarjeta = enDosColumnas
                ? (constraints.maxWidth - 28) / 2
                : constraints.maxWidth.clamp(0.0, 720.0).toDouble();
            final altoPorAncho = anchoTarjeta.clamp(320.0, 560.0).toDouble();
            final altoPorPantalla = (MediaQuery.sizeOf(context).height * .68)
                .clamp(280.0, 560.0)
                .toDouble();
            final altoTarjeta = altoPorAncho < altoPorPantalla
                ? altoPorAncho
                : altoPorPantalla;
            final alumnado = _OpcionDeAcceso(
              title: 'Alumno',
              // Icono provisional. `_OpcionDeAcceso.illustration` es el punto
              // de sustitución: al integrar ARASAAC, inyectar aquí el widget
              // del pictograma de acceso de alumnado y conservar el mismo
              // contenedor adaptable, navegación y semántica del botón.
              illustration: Icon(Icons.backpack_outlined, size: 220),
              color: Paleta.terracota,
              height: altoTarjeta,
              habilitado: _accesoComprobando == null,
              busy: _accesoComprobando == _TipoAcceso.alumno,
              onTap: () => _abrirAcceso(
                const StudentClassesScreen(),
                _TipoAcceso.alumno,
              ),
            );
            final acompanantes = _OpcionDeAcceso(
              title: 'Personal o Familia',
              // Placeholder para el pictograma ARASAAC de personal/familia.
              // La consulta y caché del futuro proveedor deben quedar fuera de
              // esta tarjeta; el resultado visual se inyecta por `illustration`.
              illustration: Icon(Icons.groups_2_outlined, size: 220),
              color: Paleta.bosque,
              height: altoTarjeta,
              habilitado: _accesoComprobando == null,
              busy: _accesoComprobando == _TipoAcceso.personalFamilia,
              onTap: () => _abrirAcceso(
                const LoginScreen(roles: LoginScreen.perfilesDelCentro),
                _TipoAcceso.personalFamilia,
              ),
            );

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '¿Qué tipo de usuario eres?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 22),
                if (enDosColumnas)
                  Row(
                    children: [
                      Expanded(child: alumnado),
                      const SizedBox(width: 28),
                      Expanded(child: acompanantes),
                    ],
                  )
                else ...[
                  SizedBox(width: anchoTarjeta, child: alumnado),
                  const SizedBox(height: 14),
                  SizedBox(width: anchoTarjeta, child: acompanantes),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

enum _TipoAcceso { alumno, personalFamilia }

/// Tarjeta gráfica que funciona como un único destino grande y accesible.
class _OpcionDeAcceso extends StatelessWidget {
  const _OpcionDeAcceso({
    required this.title,
    required this.illustration,
    required this.color,
    required this.height,
    required this.onTap,
    this.habilitado = true,
    this.busy = false,
  });

  final String title;
  /// Punto de inyección de ilustraciones y futuros pictogramas ARASAAC.
  ///
  /// Los iconos Material pasados por la portada son provisionales. La futura
  /// integración debe entregar aquí un widget ya resuelto por el proveedor de
  /// pictogramas, sin acoplar la consulta remota al layout de esta tarjeta.
  final Widget illustration;
  final Color color;
  final double height;
  final VoidCallback onTap;
  final bool habilitado;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ladoImagen = (height * .78).clamp(164.0, 440.0).toDouble();
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        enabled: habilitado && !busy,
        liveRegion: busy,
        label: busy
            ? '$title. Comprobando la conexión con el servidor'
            : title,
        hint: busy
            ? 'Comprobando la conexión con el servidor'
            : habilitado
            ? 'Abrir esta opción de acceso'
            : 'Espera a que termine la comprobación',
        onTap: habilitado && !busy ? onTap : null,
        excludeSemantics: true,
        child: Opacity(
          opacity: habilitado || busy ? 1 : .55,
          child: InkWell(
            onTap: habilitado && !busy ? onTap : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: ladoImagen,
                          height: ladoImagen,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(
                              Medidas.radioTarjeta,
                            ),
                            border: Border.all(
                              color: color,
                              width: Medidas.trazoGrueso,
                            ),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(ladoImagen * .08),
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: IconTheme(
                                data: IconThemeData(color: color),
                                child: illustration,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
