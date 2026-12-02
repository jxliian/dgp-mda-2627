import 'package:flutter/material.dart';
import '../theme.dart';
import 'navigation_arrow.dart';
import 'notice.dart';

/// Lista paginada: muestra pocos elementos a la vez para no saturar.
///
/// Las flechas están **siempre en el mismo sitio**: a izquierda y derecha del
/// contenido, a su misma altura. El hueco de las flechas se reserva aunque no
/// haya más de una página, de modo que el contenido no se desplaza al cambiar
/// de pantalla ni al aparecer la paginación. Las flechas llevan texto
/// descriptivo y el cambio de página se anuncia a los lectores de pantalla.
class PagedItems<T> extends StatefulWidget {
  /// Ancho reservado para cada flecha lateral, incluido el espacio entre esta
  /// y la cuadrícula.
  static const lateralNavigationSlotWidth = 144.0;

  const PagedItems({
    super.key,
    required this.items,
    required this.builder,
    this.pageSize = 3,
    this.grid = false,
    this.maxColumns = 4,
    this.minCardWidth = Pantalla.anchoDeTarjeta,
    this.fillGridWidth = false,
    this.minGridHeight,
    this.gridItemHeight,
    this.empty = 'No hay elementos para mostrar.',
    this.focus,
    this.hideNavigationWhenSinglePage = false,
    this.compactPageIndicator = false,
    this.showPageDots = false,
    this.sideNavigationBreakpoint = Pantalla.media,
    this.navigationEnabled = true,
    this.adaptPageSizeToTextScale = true,
  });

  final List<T> items;
  final Widget Function(T item) builder;
  final int pageSize;
  final bool grid;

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

  @override
  State<PagedItems<T>> createState() => _PagedItemsState<T>();
}

class _PagedItemsState<T> extends State<PagedItems<T>> {
  static const _separacionTarjetas = 18.0;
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

  int get _paginas => (widget.items.length / _porPagina).ceil();
  bool get _hayVariasPaginas => _paginas > 1;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return Notice(widget.empty);
    // Cuántos caben depende de la escala del texto, que solo se sabe aquí.
    final foco = widget.focus;
    if (foco != null && foco != _focoAtendido && foco < widget.items.length) {
      _focoAtendido = foco;
      page = foco ~/ _porPagina;
    }
    if (page >= _paginas) page = _paginas - 1;
    final visibles = widget.items
        .skip(page * _porPagina)
        .take(_porPagina)
        .toList();
    final contenido = widget.grid ? _rejilla(visibles) : _columna(visibles);
    return LayoutBuilder(
      builder: (context, restricciones) {
        // En tablet las flechas van siempre a los lados. En un móvil no caben
        // sin estrangular la lista, así que van siempre debajo: dentro de un
        // mismo dispositivo nunca cambian de sitio.
        final aLosLados =
            restricciones.maxWidth >= widget.sideNavigationBreakpoint;
        final reservarFlechas =
            !widget.hideNavigationWhenSinglePage || _hayVariasPaginas;
        return Column(
          children: [
            if (aLosLados && reservarFlechas)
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
            if (_hayVariasPaginas) ...[
              const SizedBox(height: 12),
              if (!aLosLados)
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
          ],
        );
      },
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
        widget.navigationEnabled &&
        (anterior ? page > 0 : page < _paginas - 1);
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
      final cabenPorAncho = ((restricciones.maxWidth + _separacionTarjetas) /
              (widget.minCardWidth + _separacionTarjetas))
          .floor();
      final columnas = cabenPorAncho.clamp(1, widget.maxColumns);
      final ancho =
          (restricciones.maxWidth - (columnas - 1) * _separacionTarjetas) /
          columnas;
      final rejilla = Wrap(
        alignment: WrapAlignment.start,
        runAlignment: WrapAlignment.start,
        spacing: _separacionTarjetas,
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
