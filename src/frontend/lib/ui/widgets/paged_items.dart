// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive,
// evitar scroll y desplazamientos, reutilizar componentes y limitar el
// hardcodeo mediante opciones configurables y retrocompatibles.
import 'package:flutter/material.dart';
import '../theme.dart';
import 'navigation_arrow.dart';
import 'notice.dart';

typedef PageEdgeBuilderForRange =
    Widget? Function(
      int page,
      bool leading,
      int start,
      int end,
      ValueChanged<int> goToItem,
    );

/// Lista paginada: muestra pocos elementos a la vez para no saturar.
///
/// Por defecto, las flechas están a izquierda y derecha del contenido, a su
/// misma altura. El hueco se reserva aunque no haya más de una página, de modo
/// que el contenido no se desplaza al aparecer la paginación. Las vistas que
/// necesitan controles inferiores pueden activar [bottomNavigation]. Las
/// flechas llevan texto descriptivo y anuncian el cambio a lectores de pantalla.
class PagedItems<T> extends StatefulWidget {
  /// Ancho reservado para cada flecha lateral, incluido el espacio entre esta
  /// y la cuadrícula.
  static const lateralNavigationSlotWidth = 144.0;
  static const gridSpacing = 18.0;
  static const bottomNavigationSpacing = 12.0;

  const PagedItems({
    super.key,
    required this.items,
    required this.builder,
    this.pageSize = 3,
    this.grid = false,
    this.gridAlignment = WrapAlignment.start,
    this.pageContentAlignment = Alignment.center,
    this.maxColumns = 4,
    this.minCardWidth = Pantalla.anchoDeTarjeta,
    this.fillGridWidth = false,
    this.minGridHeight,
    this.gridItemHeight,
    this.empty = 'No hay elementos para mostrar.',
    this.emptyContent,
    this.focus,
    this.hideNavigationWhenSinglePage = false,
    this.compactPageIndicator = false,
    this.showPageDots = false,
    this.sideNavigationBreakpoint = Pantalla.media,
    this.navigationEnabled = true,
    this.adaptPageSizeToTextScale = true,
    this.bottomNavigation = false,
    this.bottomNavigationAlwaysVisible = false,
    this.bottomNavigationCaptions = false,
    this.bottomNavigationButtonSize = NavigationArrowButton.defaultSize,
    this.bottomPreviousLabel = 'Tareas anteriores',
    this.bottomNextLabel = 'Tareas siguientes',
    this.bottomAction,
    this.bottomActionWidthFactor = .18,
    this.bottomActionMinWidth = 88,
    this.bottomActionMaxWidth = 144,
    this.showPageIndicator = true,
    this.pageIndicatorSpacing = 12,
    this.pageBreakBeforeIndex,
    this.pageBreakBeforeIndices,
    this.pageEdgeBuilder,
    this.pageEdgeBuilderForRange,
    this.pageContentMaxWidth = double.infinity,
  });

  final List<T> items;
  final Widget Function(T item) builder;
  final int pageSize;
  final bool grid;
  final WrapAlignment gridAlignment;

  /// Posición del contenido dentro del espacio de página, configurable por
  /// las vistas que necesiten anclar su cuadrícula a la cabecera.
  final Alignment pageContentAlignment;

  /// Columnas como mucho en modo rejilla. Bajarlo agranda cada tarjeta.
  final int maxColumns;

  /// Ancho mínimo de tarjeta; permite rejillas más densas en pantallas amplias.
  final double minCardWidth;

  /// Mantiene la rejilla anclada al ancho disponible aunque la última fila
  /// tenga menos tarjetas. Evita que cambie su posición entre páginas.
  final bool fillGridWidth;

  /// Altura mínima reservada para la rejilla, útil para mantener las filas
  /// vacías en su sitio al mostrar una página incompleta.
  final double? minGridHeight;

  /// Altura fija de cada elemento. Con ella se reserva la altura completa de
  /// la página aunque la última tenga menos elementos, incluso al cambiar
  /// el número de columnas según el ancho disponible.
  final double? gridItemHeight;
  final String empty;

  /// Presentación personalizada del estado sin elementos. Se conserva el
  /// aviso genérico cuando la pantalla no necesita una composición propia.
  final Widget? emptyContent;

  /// Posición de un elemento al que hay que asomarse: la lista se abre en la
  /// página que lo contiene. Sirve para volver de una tarea terminada a la
  /// siguiente sin obligar a buscarla.
  final int? focus;

  /// Evita reservar espacio para flechas cuando el conjunto ocupa una página.
  final bool hideNavigationWhenSinglePage;

  /// Muestra «página - páginas», manteniendo el anuncio accesible
  /// «Página X de Y».
  final bool compactPageIndicator;

  /// Añade una fila visual de indicadores cuadrados debajo del contador.
  final bool showPageDots;

  /// Punto de corte opcional para colocar las flechas a los lados. Las vistas
  /// densas pueden bajarlo cuando sus tarjetas pequeñas dejan espacio útil.
  final double sideNavigationBreakpoint;

  /// Permite bloquear las flechas durante operaciones temporales de la vista.
  final bool navigationEnabled;

  /// Reduce los elementos por página al ampliar el texto. Las rejillas de
  /// imágenes sin rótulos pueden conservar su composición fija.
  final bool adaptPageSizeToTextScale;

  /// Pone las flechas bajo el contenido y deja que una acción opcional ocupe
  /// el centro. Se usa, por ejemplo, en la agenda visual del alumno.
  final bool bottomNavigation;
  final bool bottomNavigationAlwaysVisible;

  /// Muestra «Anterior» y «Siguiente» bajo las flechas de la navegación inferior.
  final bool bottomNavigationCaptions;

  /// Tamaño de las flechas inferiores. Permite reducirlas en vistas bajas sin
  /// afectar a las flechas laterales ni a las demás pantallas paginadas.
  final double bottomNavigationButtonSize;

  /// Etiquetas accesibles configurables para la navegación inferior. Algunas
  /// pantallas paginan pasos u otros elementos, no tareas.
  final String bottomPreviousLabel;
  final String bottomNextLabel;

  final Widget? bottomAction;

  /// Ancho central adaptable cuando la acción contiene varios controles.
  final double bottomActionWidthFactor;
  final double bottomActionMinWidth;
  final double bottomActionMaxWidth;
  final bool showPageIndicator;

  /// Separación sobre el contador, ajustable cuando hay acciones inferiores
  /// altas para que la paginación no quede pegada a los botones.
  final double pageIndicatorSpacing;

  /// Fuerza una frontera de página antes de este índice, manteniendo el tamaño
  /// máximo de página. Sirve para separar etapas temporales de la agenda.
  final int? pageBreakBeforeIndex;

  /// Varios puntos de corte para separar más de una frontera temporal.
  final List<int>? pageBreakBeforeIndices;

  /// Indicador opcional en el borde de la página: `leading` representa la
  /// izquierda y `false` la derecha.
  final Widget? Function(int page, bool leading)? pageEdgeBuilder;

  /// Variante que informa el rango de elementos visibles para indicadores
  /// cuya posición depende de la etapa temporal de la página. El callback
  /// permite saltar a la página que contiene un elemento concreto.
  final PageEdgeBuilderForRange? pageEdgeBuilderForRange;

  /// Limita solo la cuadrícula central; los indicadores superpuestos pueden
  /// seguir anclados al ancho completo de la pantalla.
  final double pageContentMaxWidth;

  @override
  State<PagedItems<T>> createState() => _PagedItemsState<T>();
}

class _PagedItemsState<T> extends State<PagedItems<T>> {
  static const _separacionFilas = 8.0;

  int page = 0;
  int? _focoAtendido;

  /// Con la letra agrandada cada elemento ocupa proporcionalmente más, así
  /// que caben menos por página. Se reparte en más páginas en vez de obligar
  /// a desplazar: las flechas ya están donde el alumno las conoce.
  int get _porPagina {
    final base = widget.pageSize < 1 ? 1 : widget.pageSize;
    final escala = Pantalla.escalaDeTexto(context);
    if (!widget.adaptPageSizeToTextScale || escala <= 1.2) return base;
    return (base / escala).ceil().clamp(1, base);
  }

  List<(int, int)> get _rangosDePagina {
    if (widget.items.isEmpty) return const [(0, 0)];
    final rangos = <(int, int)>[];
    var inicio = 0;
    final cortes = <int>{
      if (widget.pageBreakBeforeIndex != null) widget.pageBreakBeforeIndex!,
      ...?widget.pageBreakBeforeIndices,
    }.toList()..sort();
    while (inicio < widget.items.length) {
      var fin = (inicio + _porPagina).clamp(0, widget.items.length).toInt();
      for (final corte in cortes) {
        if (corte > inicio && corte < fin) {
          fin = corte;
          break;
        }
      }
      rangos.add((inicio, fin));
      inicio = fin;
    }
    return rangos;
  }

  int get _paginas => _rangosDePagina.length;
  bool get _hayVariasPaginas => _paginas > 1;

  void _irAElemento(int indice) {
    if (indice < 0 || indice >= widget.items.length) return;
    final paginaDestino = _rangosDePagina.indexWhere(
      (rango) => indice >= rango.$1 && indice < rango.$2,
    );
    if (paginaDestino < 0 || paginaDestino == page) return;
    setState(() => page = paginaDestino);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty && !widget.bottomNavigation) {
      return widget.emptyContent ?? Notice(widget.empty);
    }
    // Cuántos caben depende de la escala del texto, que solo se sabe aquí.
    final foco = widget.focus;
    if (foco != null && foco != _focoAtendido && foco < widget.items.length) {
      _focoAtendido = foco;
      page = _rangosDePagina.indexWhere(
        (rango) => foco >= rango.$1 && foco < rango.$2,
      );
    }
    if (page >= _paginas) page = _paginas - 1;
    final rangoActual = _rangosDePagina[page];
    final visibles = widget.items
        .skip(rangoActual.$1)
        .take(rangoActual.$2 - rangoActual.$1)
        .toList();
    final contenido = visibles.isEmpty
        ? widget.emptyContent ?? Notice(widget.empty)
        : widget.grid
        ? _rejilla(visibles)
        : _columna(visibles);
    return LayoutBuilder(
      builder: (context, restricciones) {
        // En tablet las flechas van siempre a los lados. En un móvil no caben
        // sin estrangular la lista, así que van siempre debajo: dentro de un
        // mismo dispositivo nunca cambian de sitio.
        final aLosLados =
            restricciones.maxWidth >= widget.sideNavigationBreakpoint;
        final reservarFlechas =
            !widget.hideNavigationWhenSinglePage || _hayVariasPaginas;
        final navegacionInferiorVisible =
            widget.bottomNavigation &&
            (widget.bottomNavigationAlwaysVisible || reservarFlechas);
        final usaIndicadoresDeBorde =
            widget.pageBreakBeforeIndex != null ||
            widget.pageBreakBeforeIndices?.isNotEmpty == true ||
            widget.pageEdgeBuilder != null ||
            widget.pageEdgeBuilderForRange != null;
        Widget? construirIndicador(bool leading) =>
            widget.pageEdgeBuilderForRange?.call(
              page,
              leading,
              rangoActual.$1,
              rangoActual.$2,
              _irAElemento,
            ) ??
            widget.pageEdgeBuilder?.call(page, leading);
        final bordeIzquierdo = usaIndicadoresDeBorde
            ? construirIndicador(true)
            : null;
        final bordeDerecho = usaIndicadoresDeBorde
            ? construirIndicador(false)
            : null;
        final contenidoEnPagina = !usaIndicadoresDeBorde
            ? Align(
                alignment: widget.pageContentAlignment,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: widget.pageContentMaxWidth,
                  ),
                  child: contenido,
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: widget.pageContentMaxWidth,
                      ),
                      child: contenido,
                    ),
                  ),
                  if (bordeIzquierdo != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: bordeIzquierdo,
                    ),
                  if (bordeDerecho != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: bordeDerecho,
                    ),
                ],
              );
        return Column(
          children: [
            if (widget.bottomNavigation)
              Expanded(child: contenidoEnPagina)
            else if (aLosLados && reservarFlechas)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _hueco(anterior: true),
                  Expanded(child: contenido),
                  _hueco(anterior: false),
                ],
              )
            else
              contenido,
            if (widget.bottomNavigation && navegacionInferiorVisible) ...[
              const SizedBox(height: PagedItems.bottomNavigationSpacing),
              _navegacionInferior(restricciones.maxWidth),
            ],
            if (_hayVariasPaginas && widget.showPageIndicator) ...[
              SizedBox(height: widget.pageIndicatorSpacing),
              if (!aLosLados && !widget.bottomNavigation)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_flecha(anterior: true), _flecha(anterior: false)],
                ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                label: 'Página ${page + 1} de $_paginas',
                excludeSemantics: true,
                child: Text(
                  widget.compactPageIndicator
                      ? '${page + 1} - $_paginas'
                      : 'Página ${page + 1} de $_paginas',
                  textAlign: TextAlign.center,
                  style: widget.compactPageIndicator
                      ? Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        )
                      : const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.showPageDots) ...[
                const SizedBox(height: 8),
                ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < _paginas; index++) ...[
                        if (index > 0) const SizedBox(width: 8),
                        _indicadorPagina(context, index == page),
                      ],
                    ],
                  ),
                ),
              ],
            ],
            if (_hayVariasPaginas &&
                widget.bottomNavigation &&
                !widget.showPageIndicator)
              Semantics(
                container: true,
                liveRegion: true,
                label: 'Página ${page + 1} de $_paginas',
                excludeSemantics: true,
                child: const SizedBox.shrink(),
              ),
          ],
        );
      },
    );
  }

  Widget _navegacionInferior(double anchoDisponible) {
    final accion = widget.bottomAction;
    if (accion == null) {
      return Row(
        children: [
          Expanded(child: _flechaInferior(anterior: true)),
          const SizedBox(width: 14),
          Expanded(child: _flechaInferior(anterior: false)),
        ],
      );
    }
    final anchoAccion = (anchoDisponible * widget.bottomActionWidthFactor)
        .clamp(widget.bottomActionMinWidth, widget.bottomActionMaxWidth)
        .toDouble();
    return Row(
      children: [
        Expanded(child: _flechaInferior(anterior: true)),
        const SizedBox(width: 14),
        SizedBox(
          width: anchoAccion,
          child: Center(child: accion),
        ),
        const SizedBox(width: 14),
        Expanded(child: _flechaInferior(anterior: false)),
      ],
    );
  }

  Widget _flechaInferior({required bool anterior}) {
    final puede =
        widget.navigationEnabled && (anterior ? page > 0 : page < _paginas - 1);
    return NavigationArrowButton(
      previous: anterior,
      label: anterior ? widget.bottomPreviousLabel : widget.bottomNextLabel,
      size: widget.bottomNavigationButtonSize,
      iconSize: widget.bottomNavigationButtonSize * .5,
      onPressed: puede
          ? () => setState(() => anterior ? page-- : page++)
          : null,
      captionBelow: widget.bottomNavigationCaptions
          ? anterior
                ? 'Anterior'
                : 'Siguiente'
          : null,
      expanded: true,
    );
  }

  Widget _indicadorPagina(BuildContext context, bool seleccionado) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: seleccionado ? scheme.primary : scheme.surface,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(
          color: seleccionado ? scheme.primary : scheme.outline,
          width: 2,
        ),
      ),
    );
  }

  /// El hueco existe siempre; la flecha solo cuando hay más de una página.
  Widget _hueco({required bool anterior}) => SizedBox(
    width: PagedItems.lateralNavigationSlotWidth,
    child: _hayVariasPaginas
        ? Align(
            alignment: anterior ? Alignment.centerLeft : Alignment.centerRight,
            child: _flecha(anterior: anterior),
          )
        : null,
  );

  Widget _flecha({required bool anterior}) {
    final puede =
        widget.navigationEnabled && (anterior ? page > 0 : page < _paginas - 1);
    return NavigationArrowButton(
      previous: anterior,
      label: anterior ? 'Página anterior' : 'Página siguiente',
      onPressed: puede
          ? () => setState(() => anterior ? page-- : page++)
          : null,
    );
  }

  Widget _columna(List<T> visibles) =>
      Column(children: visibles.map(widget.builder).toList());

  Widget _rejilla(List<T> visibles) => LayoutBuilder(
    builder: (context, restricciones) {
      final cabenPorAncho =
          ((restricciones.maxWidth + PagedItems.gridSpacing) /
                  (widget.minCardWidth + PagedItems.gridSpacing))
              .floor();
      final columnas = cabenPorAncho.clamp(1, widget.maxColumns);
      final ancho =
          (restricciones.maxWidth - (columnas - 1) * PagedItems.gridSpacing) /
          columnas;
      final rejilla = Wrap(
        alignment: widget.gridAlignment,
        runAlignment: WrapAlignment.start,
        spacing: PagedItems.gridSpacing,
        runSpacing: _separacionFilas,
        children: visibles
            .map((item) => SizedBox(width: ancho, child: widget.builder(item)))
            .toList(),
      );
      final filasReservadas = (_porPagina / columnas).ceil();
      final alturaCalculada = widget.gridItemHeight == null
          ? null
          : filasReservadas * widget.gridItemHeight! +
                (filasReservadas - 1) * _separacionFilas;
      final alturaReservada = alturaCalculada ?? widget.minGridHeight;
      final rejillaConAltura = alturaReservada == null
          ? rejilla
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: alturaReservada),
              child: rejilla,
            );
      return widget.fillGridWidth
          ? SizedBox(width: restricciones.maxWidth, child: rejillaConAltura)
          : rejillaConAltura;
    },
  );
}
