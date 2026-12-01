import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'login_screen.dart';

/// Entrada del alumno: elige su aula y después su foto.
///
/// El directorio de aulas es necesario para el acceso visual del alumnado.
/// Si la carga falla, explica el error en un diálogo y vuelve a la portada.
/// Y si el servidor no ofrece directorio, no deja al alumno en un callejón:
/// le explica por qué y le ofrece entrar escribiendo su usuario.
class StudentClassesScreen extends StatelessWidget {
  const StudentClassesScreen({super.key});

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'AUTOVIDA',
    headerAvatar: const BrandLogo(),
    centerHeader: true,
    session: false,
    maxContentWidth: 1300,
    child: LoadPanel<List<Classroom>>(
      load: () => _aulas(context),
      errorBuilder: (context, error) => _ErrorCargaAulas(error: error),
      builder: (aulas) {
        if (aulas.isEmpty) return const _EntrarConUsuario();
        return LayoutBuilder(
          builder: (context, constraints) {
            final anchoPantalla = MediaQuery.sizeOf(context).width;
            final anchoZonaTarjetas = constraints.maxWidth >= Pantalla.media
                ? constraints.maxWidth -
                    2 * PagedItems.lateralNavigationSlotWidth
                : constraints.maxWidth;
            const separacionTarjetas = 18.0;
            final columnas = ((anchoZonaTarjetas + separacionTarjetas) /
                    (180 + separacionTarjetas))
                .floor()
                .clamp(1, 3)
                .toInt();
            final anchoTarjeta =
                (anchoZonaTarjetas - (columnas - 1) * separacionTarjetas) /
                columnas;
            final escalaTexto = Pantalla.escalaDeTexto(context);
            final alturaCabecera = anchoPantalla >= Pantalla.media
                ? 100.0
                : 150.0;
            final altoControles = constraints.maxWidth >= Pantalla.media
                ? 88.0
                : 156.0;
            final espacioFijo =
                alturaCabecera +
                36 +
                62 * escalaTexto +
                altoControles +
                8;
            final altoMaximoTarjeta =
                ((MediaQuery.sizeOf(context).height - espacioFijo) / 2)
                    .clamp(160.0, 280.0)
                    .toDouble();
            final altoTarjeta = (anchoTarjeta * .9)
                .clamp(160.0, altoMaximoTarjeta)
                .toDouble();
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '¿A qué aula perteneces?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 24),
                PagedItems<Classroom>(
                  items: _ordenarAulas(aulas),
                  grid: true,
                  pageSize: columnas * 2,
                  maxColumns: columnas,
                  minCardWidth: 180,
                  fillGridWidth: true,
                  minGridHeight: altoTarjeta * 2 + 8,
                  empty: 'Todavía no hay aulas disponibles.',
                  hideNavigationWhenSinglePage: true,
                  compactPageIndicator: true,
                  showPageDots: true,
                  builder: (aula) => _FichaDeAula(
                    aula: aula,
                    height: altoTarjeta,
                    onTap: () => openPage(
                      context,
                      StudentSelectionScreen(classroom: aula),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );

  /// La carga conserva sus errores para que LoadPanel muestre el diálogo
  /// de fallo en vez de confundirlos con un directorio vacío.
  Future<List<Classroom>> _aulas(BuildContext context) async {
    try {
      return await AppScope.of(context).repository.directory();
    } on FeatureUnavailable {
      // Un servidor sin directorio no es un error que explicar con un diálogo:
      // es una función que no ofrece, y para eso está la entrada escribiendo
      // el usuario. No se consulta `canBrowseDirectory` porque las capacidades
      // del servidor no se conocen hasta iniciar sesión, y esta pantalla va
      // antes: preguntarlo aquí daba «no hay directorio» siempre.
      return const [];
    }
  }
}

/// Las aulas con número inicial aparecen primero y en orden numérico; el resto
/// sigue un orden alfabético natural (por ejemplo, «Taller 2» antes de
/// «Taller 10»).
List<Classroom> _ordenarAulas(List<Classroom> aulas) {
  final ordenadas = [...aulas];
  final inicial = RegExp(r'^\s*(\d+)');
  final partes = RegExp(r'\d+|\D+');
  ordenadas.sort((a, b) {
    final nombreA = a.name.trim();
    final nombreB = b.name.trim();
    final numeroA = inicial.firstMatch(nombreA)?.group(1);
    final numeroB = inicial.firstMatch(nombreB)?.group(1);
    if (numeroA != null && numeroB == null) return -1;
    if (numeroA == null && numeroB != null) return 1;
    if (numeroA != null && numeroB != null) {
      final comparacionNumerica = int.parse(
        numeroA,
      ).compareTo(int.parse(numeroB));
      if (comparacionNumerica != 0) return comparacionNumerica;
    }

    final fragmentosA = partes.allMatches(nombreA.toLowerCase()).toList();
    final fragmentosB = partes.allMatches(nombreB.toLowerCase()).toList();
    for (var i = 0; i < fragmentosA.length && i < fragmentosB.length; i++) {
      final textoA = fragmentosA[i].group(0)!;
      final textoB = fragmentosB[i].group(0)!;
      final soloNumerosA = RegExp(r'^\d+$').hasMatch(textoA);
      final soloNumerosB = RegExp(r'^\d+$').hasMatch(textoB);
      final comparacion = soloNumerosA && soloNumerosB
          ? int.parse(textoA).compareTo(int.parse(textoB))
          : textoA.compareTo(textoB);
      if (comparacion != 0) return comparacion;
    }
    final porLongitud = fragmentosA.length.compareTo(fragmentosB.length);
    return porLongitud != 0 ? porLongitud : nombreA.compareTo(nombreB);
  });
  return ordenadas;
}

/// Tarjeta de aula con un área visual amplia, preparada para sustituir el icono
/// por un pictograma de ARASAAC cuando esa fuente esté disponible.
class _FichaDeAula extends StatelessWidget {
  const _FichaDeAula({
    required this.aula,
    required this.height,
    required this.onTap,
  });

  final Classroom aula;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: aula.name,
      hint: 'Seleccionar esta aula',
      onTap: onTap,
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          Medidas.radioControl,
                        ),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Icon(
                            Icons.school_outlined,
                            size: height * .64,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    aula.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rejilla de fotos de un aula: el alumno se reconoce y pasa a su contraseña.
class StudentSelectionScreen extends StatelessWidget {
  const StudentSelectionScreen({super.key, required this.classroom});

  final Classroom classroom;

  @override
  Widget build(BuildContext context) {
    // Las fotos son grandes a propósito: el alumno se reconoce en ellas. En
    // una tablet apaisada no caben dos filas, así que en pantalla baja se
    // enseña una fila por página y se pasa con las flechas, en vez de dejar
    // media foto cortada abajo.
    final alto = MediaQuery.of(context).size.height;
    return PageShell(
    title: classroom.name,
    subtitle: 'Busca tu foto',
    child: PagedItems<AppUser>(
      items: classroom.students,
      grid: true,
      pageSize: alto < Pantalla.altoHolgado ? 3 : 6,
      maxColumns: 3,
      empty: 'No hay alumnos en esta aula.',
      builder: (alumno) => ActionTile(
        title: alumno.displayName,
        icon: Icons.person_outline,
        vertical: true,
        edge: Paleta.terracota,
        leading: UserAvatar(user: alumno, size: 200),
        onTap: () => openPage(context, LoginScreen(student: alumno)),
      ),
    ),
  );
  }
}

/// Presenta los fallos de carga en un diálogo modal accesible.
class _ErrorCargaAulas extends StatefulWidget {
  const _ErrorCargaAulas({required this.error});

  final Object error;

  @override
  State<_ErrorCargaAulas> createState() => _ErrorCargaAulasState();
}

class _ErrorCargaAulasState extends State<_ErrorCargaAulas> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DialogoErrorAulas(
          message: _mensajeError(widget.error),
          onReturnHome: () => goHome(context),
        ),
      );
    });
  }

  String _mensajeError(Object error) => error is ApiException
      ? error.message
      : 'Ha ocurrido un error inesperado al cargar las aulas. Comprueba la conexión e inténtalo de nuevo.';

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _DialogoErrorAulas extends StatelessWidget {
  const _DialogoErrorAulas({
    required this.message,
    required this.onReturnHome,
  });

  final String message;
  final VoidCallback onReturnHome;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: MediaQuery.sizeOf(context).height * .88,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.error_outline,
                  size: 76,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  'No se pudieron cargar las aulas',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                liveRegion: true,
                label: 'Error al cargar las aulas. $message',
                excludeSemantics: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  autofocus: true,
                  onPressed: onReturnHome,
                  icon: const Icon(Icons.home_outlined, size: 30),
                  label: const Text(
                    'Volver al inicio',
                    textAlign: TextAlign.center,
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(76),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 18,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Alternativa cuando el servidor no tiene directorio de aulas: sin esto, el
/// alumno de un servidor así no podría iniciar sesión de ninguna manera.
class _EntrarConUsuario extends StatelessWidget {
  const _EntrarConUsuario();

  static const _sinDirectorio =
      'Este servidor no muestra las fotos de las aulas. Puedes entrar '
      'escribiendo tu usuario y tu contraseña.';

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Notice(_sinDirectorio),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () =>
            openPage(context, const LoginScreen(roles: [UserRole.student])),
        icon: const Icon(Icons.keyboard_outlined),
        label: const Text('Entrar con mi usuario'),
      ),
    ],
  );
}
