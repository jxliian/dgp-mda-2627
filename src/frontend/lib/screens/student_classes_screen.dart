// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// controles táctiles amplios, diseño responsive para tablets, evitar scroll
// y desplazamientos innecesarios, mantener coherencia, reutilizar componentes
// y usar pictogramas ARASAAC desde el catálogo compartido.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../services/pictogram_provider.dart';
import '../ui/ui.dart';
import 'login_screen.dart';

/// Entrada del alumno: elige su aula y después su foto.
///
/// El directorio de aulas es necesario para el acceso visual del alumnado.
/// Si la carga falla, explica el error en un diálogo y vuelve a la portada.
class StudentClassesScreen extends StatelessWidget {
  const StudentClassesScreen({super.key, this.welcomePageBuilder});

  /// La portada se abre desde el logo de la cabecera en todas las instancias.
  final WidgetBuilder? welcomePageBuilder;

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'AUTOVIDA',
    headerAvatar: const BrandLogo(),
    onHeaderPressed: welcomePageBuilder == null
        ? null
        : () => _irALaPortada(context),
    headerActionLabel: 'AUTOVIDA. Ir a la portada de acceso',
    centerHeader: true,
    session: false,
    showBackButton: false,
    actions: [
      _AccesoPersonalAction(
        destination: const LoginScreen(
          roles: LoginScreen.perfilesDelCentro,
        ),
      ),
    ],
    maxContentWidth: 1300,
    child: LoadPanel<List<Classroom>>(
      load: () => _aulas(context),
      errorBuilder: (context, error) => _ErrorCargaAulas(
        error: error,
        onReturn: welcomePageBuilder == null
            ? () => goHome(context)
            : () => _irALaPortada(context),
      ),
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
            final columnas =
                ((anchoZonaTarjetas + separacionTarjetas) /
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
                alturaCabecera + 36 + 62 * escalaTexto + altoControles + 8;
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
      // antes: preguntarlo aquí daría «no hay directorio» siempre.
      return const [];
    }
  }

  void _irALaPortada(BuildContext context) {
    final builder = welcomePageBuilder;
    if (builder == null) return;
    replaceStackWithPage(context, builder(context));
  }
}

/// Comprueba la conexión al solicitar el acceso de personal/familia desde la
/// selección de aulas, antes de pedir credenciales.
class _AccesoPersonalAction extends StatefulWidget {
  const _AccesoPersonalAction({required this.destination});

  final Widget destination;

  @override
  State<_AccesoPersonalAction> createState() => _AccesoPersonalActionState();
}

class _AccesoPersonalActionState extends State<_AccesoPersonalAction> {
  bool _comprobando = false;

  Future<void> _abrir() async {
    if (_comprobando) return;
    setState(() => _comprobando = true);
    try {
      if (!await ensureBackendConnection(context) || !mounted) return;
      await openPage(context, widget.destination);
    } finally {
      if (mounted) setState(() => _comprobando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccessRouteButton(
    accessibleLabel: 'Acceso de personal o familia',
    concept: 'personal_familia',
    icon: Icons.groups_2_outlined,
    enabled: !_comprobando,
    busy: _comprobando,
    onPressed: _abrir,
  );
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

/// Tarjeta de aula con un área visual amplia y un punto de sustitución ARASAAC.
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
                          // Icono provisional común. Sustituir solo el widget
                          // devuelto por `_pictogramaAulaProvisional` al integrar
                          // ARASAAC;
                          // mantener el área disponible y `BoxFit.contain` para
                          // que pictogramas de proporciones distintas encajen.
                          child: _pictogramaAulaProvisional(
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

/// Pictograma de aula, compartido por la tarjeta y su cabecera.
///
/// El modelo `Classroom` no trae pictograma propio, así que todas las aulas
/// enseñan el mismo dibujo de ARASAAC: lo que distingue a una de otra es su
/// nombre, debajo. La imagen la da el proveedor compartido ---una sola por
/// toda la pantalla, no una por tarjeta--- y si no llega queda el icono de
/// siempre.
Widget _pictogramaAulaProvisional({
  required double size,
  required Color color,
}) {
  final id = Pictograms.delInterfaz('aula');
  final respaldo = Icon(Icons.school_outlined, size: size, color: color);
  if (id == null) return respaldo;
  return SizedBox.square(
    dimension: size,
    child: Image(
      image: Pictograms.compartido.imagen(id),
      fit: BoxFit.contain,
      errorBuilder: (context, error, stack) => respaldo,
      loadingBuilder: (context, child, progreso) =>
          progreso == null ? child : respaldo,
    ),
  );
}

Widget _iconoAulaCabecera(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final tamano = MediaQuery.sizeOf(context).width >= Pantalla.media
      ? 88.0
      : 68.0;
  return Container(
    width: tamano,
    height: tamano,
    decoration: BoxDecoration(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
      border: Border.all(color: scheme.outlineVariant, width: Medidas.trazo),
    ),
    alignment: Alignment.center,
    child: ExcludeSemantics(
      child: _pictogramaAulaProvisional(
        size: tamano * .68,
        color: scheme.onPrimaryContainer,
      ),
    ),
  );
}

/// Rejilla de fotos de un aula: el alumno se reconoce y pasa a su contraseña.
class StudentSelectionScreen extends StatelessWidget {
  const StudentSelectionScreen({super.key, required this.classroom});

  final Classroom classroom;

  static const _altoTarjetaMaximo = 300.0;
  static const _altoTarjetaMinimoParaDosFilas = 220.0;
  static const _reservaVerticalPantalla = 290.0;
  static const _margenInferiorTarjeta = 12.0;

  @override
  Widget build(BuildContext context) {
    // En tablets se muestran dos filas cuando caben con holgura. La altura de
    // las tarjetas y sus fotos se adapta para aprovechar mejor el espacio sin
    // forzar scroll; con letra ampliada se prioriza una sola fila.
    final dimensiones = MediaQuery.sizeOf(context);
    final escalaTexto = Pantalla.escalaDeTexto(context);
    final anchoContenido =
        (dimensiones.width -
                (dimensiones.width < Pantalla.compacta ? 36.0 : 96.0))
            .clamp(0.0, 1300.0)
            .toDouble();
    final flechasDebajo = anchoContenido < Pantalla.media;
    final reservaVertical =
        _reservaVerticalPantalla + (flechasDebajo ? 72.0 : 0.0);
    final altoDisponiblePorTarjeta =
        (dimensiones.height -
            reservaVertical -
            2 * _margenInferiorTarjeta -
            8) /
        2;
    final filas =
        !flechasDebajo &&
            escalaTexto <= 1.2 &&
            altoDisponiblePorTarjeta >= _altoTarjetaMinimoParaDosFilas
        ? 2
        : 1;
    final altoTarjeta = filas == 2
        ? altoDisponiblePorTarjeta
              .clamp(_altoTarjetaMinimoParaDosFilas, _altoTarjetaMaximo)
              .toDouble()
        : _altoTarjetaMaximo;
    final tamanoFoto = (altoTarjeta - 100).clamp(120.0, 200.0).toDouble();
    return PageShell(
      title: classroom.name,
      headerAvatar: _iconoAulaCabecera(context),
      centerHeader: true,
      maxContentWidth: 1300,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const separacion = 18.0;
          final anchoRejilla = constraints.maxWidth >= Pantalla.media
              ? constraints.maxWidth - 2 * PagedItems.lateralNavigationSlotWidth
              : constraints.maxWidth;
          final columnas =
              ((anchoRejilla + separacion) /
                      (Pantalla.anchoDeTarjeta + separacion))
                  .floor()
                  .clamp(1, 3)
                  .toInt();
          final elementosPorPagina = escalaTexto <= 1.2
              ? columnas * filas
              : ((columnas * filas) / escalaTexto)
                    .ceil()
                    .clamp(1, columnas * filas)
                    .toInt();
          final filasVisibles = (elementosPorPagina / columnas).ceil();
          return Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Encuéntrate',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 16),
              PagedItems<AppUser>(
                items: classroom.students,
                grid: true,
                pageSize: columnas * filas,
                maxColumns: columnas,
                minCardWidth: Pantalla.anchoDeTarjeta,
                fillGridWidth: true,
                minGridHeight:
                    (altoTarjeta + _margenInferiorTarjeta) * filasVisibles +
                    (filasVisibles - 1) * 8,
                empty: 'No hay alumnos en esta aula.',
                hideNavigationWhenSinglePage: true,
                compactPageIndicator: true,
                showPageDots: true,
                builder: (alumno) => ActionTile(
                  title: alumno.displayName,
                  icon: Icons.person_outline,
                  vertical: true,
                  showEdge: false,
                  height: altoTarjeta,
                  leading: UserAvatar(user: alumno, size: tamanoFoto),
                  onTap: () => openPage(context, LoginScreen(student: alumno)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Presenta los fallos de carga en un diálogo modal accesible.
class _ErrorCargaAulas extends StatefulWidget {
  const _ErrorCargaAulas({required this.error, required this.onReturn});

  final Object error;
  final VoidCallback onReturn;

  @override
  State<_ErrorCargaAulas> createState() => _ErrorCargaAulasState();
}

class _ErrorCargaAulasState extends State<_ErrorCargaAulas> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showAppErrorDialog(
        context,
        title: 'No se pudieron cargar las aulas',
        message: _mensajeError(widget.error),
        actionLabel: 'Volver al inicio',
        onAction: widget.onReturn,
      );
    });
  }

  String _mensajeError(Object error) => error is ApiException
      ? error.message
      : 'Ha ocurrido un error inesperado al cargar las aulas. Comprueba la conexión e inténtalo de nuevo.';

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Salida para un servidor que no tiene directorio de aulas.
///
/// Sin esto, el alumno de un servidor así se queda en «no hay aulas» y no
/// puede iniciar sesión de ninguna manera. Se ha perdido ya tres veces en
/// rediseños de esta pantalla; `limited_server_test` existe para cazarlo.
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
