import 'package:flutter/material.dart';
import '../ui/ui.dart';
import 'login_screen.dart';
import 'student_classes_screen.dart';

/// Portada: dos opciones grandes para iniciar el recorrido de acceso.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'AUTOVIDA',
    headerAvatar: const BrandLogo(),
    centerHeader: true,
    session: false,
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
              illustration: Icon(Icons.backpack_outlined, size: 220),
              color: Paleta.terracota,
              height: altoTarjeta,
              onTap: () => openPage(context, const StudentClassesScreen()),
            );
            final acompanantes = _OpcionDeAcceso(
              title: 'Personal o Familia',
              illustration: Icon(Icons.groups_2_outlined, size: 220),
              color: Paleta.bosque,
              height: altoTarjeta,
              onTap: () => openPage(
                context,
                const LoginScreen(roles: LoginScreen.perfilesDelCentro),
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

/// Tarjeta gráfica que funciona como un único destino grande y accesible.
class _OpcionDeAcceso extends StatelessWidget {
  const _OpcionDeAcceso({
    required this.title,
    required this.illustration,
    required this.color,
    required this.height,
    required this.onTap,
  });

  final String title;
  /// Pictograma o imagen que llena el área visual de la tarjeta.
  final Widget illustration;
  final Color color;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ladoImagen = (height * .78).clamp(164.0, 440.0).toDouble();
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label: title,
        hint: 'Abrir esta opción de acceso',
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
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
    );
  }
}
