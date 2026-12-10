import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../../models/validation.dart';
import '../theme.dart';
import 'navigation_arrow.dart';

/// Teclado gráfico: cada selección añade al PIN el ID devuelto por el backend.
/// Este catálogo es propio del acceso y no es ARASAAC. Mantener sus bytes e
/// identificadores vinculados al contrato de autenticación; los pictogramas de
/// contenido/navegación deben resolverse por separado.
class StudentImagePasswordPad extends StatefulWidget {
  const StudentImagePasswordPad({
    super.key,
    required this.password,
    required this.images,
    required this.habilitado,
    required this.puedeEnviar,
    required this.enviando,
    required this.onSubmit,
    required this.onChange,
    this.imagesPerPage = 0,
    this.autoSubmitOnComplete = false,
    this.minLength,
    this.maxLength = maxContrasenaAlumno,
    this.fallo = false,
    this.recuperado = false,
    this.actionLabel = 'Iniciar sesión',
    this.busyLabel = 'Entrando…',
    this.actionIcon = Icons.login,
  }) : assert((minLength ?? maxLength) >= minLongitudContrasenaAlumno),
       assert(maxLength <= maxContrasenaAlumno),
       assert((minLength ?? maxLength) <= maxLength);

  final TextEditingController password;
  final List<PasswordLoginImage> images;

  /// Cero muestra todas. La paginación conserva todos los IDs disponibles.
  final int imagesPerPage;
  /// Login puede enviar al completar el PIN; otros formularios conservan
  /// el botón explícito para confirmar o pasar al siguiente paso.
  final bool autoSubmitOnComplete;
  final int? minLength;
  final int maxLength;
  final bool habilitado;
  final bool puedeEnviar;
  final bool enviando;
  final bool fallo;
  final bool recuperado;
  final VoidCallback onSubmit;
  final VoidCallback onChange;
  final String actionLabel;
  final String busyLabel;
  final IconData actionIcon;

  @override
  State<StudentImagePasswordPad> createState() =>
      _StudentImagePasswordPadState();
}

class _StudentImagePasswordPadState extends State<StudentImagePasswordPad> {
  int _page = 0;

  @override
  void didUpdateWidget(StudentImagePasswordPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagesPerPage != widget.imagesPerPage ||
        (!oldWidget.fallo && widget.fallo)) {
      _page = 0;
    }
  }

  int get _minLength => widget.minLength ?? widget.maxLength;

  bool get _completa => widget.password.text.length >= widget.maxLength;

  void _escribir(int id) {
    if (_completa) return;
    widget.password.text += '$id';
    widget.onChange();
    if (widget.autoSubmitOnComplete && _completa) widget.onSubmit();
  }

  void _borrar() {
    if (widget.password.text.isNotEmpty) {
      widget.password.text = widget.password.text.substring(
        0,
        widget.password.text.length - 1,
      );
      widget.onChange();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      // En formularios que no ocupan el viewport se conserva un tamaño cómodo.
      final height = constraints.hasBoundedHeight
          ? constraints.maxHeight
          : math.min(620.0, width * .8 + 160);
      final pageSize = widget.imagesPerPage > 0
          ? widget.imagesPerPage
          : math.max(1, widget.images.length);
      final pages = math.max(1, (widget.images.length / pageSize).ceil());
      final currentPage = _page.clamp(0, pages - 1);
      final offset = currentPage * pageSize;
      final visibleImages = widget.images.skip(offset).take(pageSize).toList();
      final paginated = pages > 1;
      final gap = (height * .02).clamp(4.0, 12.0);
      final markerHeight = (height * .16).clamp(28.0, 94.0);
      final actionsHeight = (height * .17).clamp(48.0, 84.0);
      final arrowSize = (width * .12).clamp(64.0, 104.0);
      final gridWidth = paginated ? width - 2 * (arrowSize + gap) : width;
      final gridHeight = math.max(
        0.0,
        height - markerHeight - actionsHeight - gap * 2,
      );
      var columns = 1;
      var side = 0.0;
      for (
        var candidate = 1;
        candidate <= math.min(10, visibleImages.length);
        candidate++
      ) {
        final rows = (visibleImages.length / candidate).ceil();
        final available = math.min(
          (gridWidth - gap * (candidate - 1)) / candidate,
          (gridHeight - gap * (rows - 1)) / rows,
        );
        if (available > side) {
          side = available;
          columns = candidate;
        }
      }
      side = side.clamp(0.0, 194.0);
      // Deja margen al redondeo de píxeles para no enviar la última tecla
      // de una fila a otra y exceder la altura calculada.
      final cellWidth = (gridWidth - gap * (columns - 1)) / columns - .01;
      final slotSide = math.min(
        markerHeight,
        (width - gap * (widget.maxLength - 1)) / widget.maxLength,
      );
      return SizedBox(
        height: height,
        child: Column(
          children: [
            SizedBox(height: markerHeight, child: _marcador(slotSide, gap)),
            SizedBox(height: gap),
            Expanded(
              child: Row(
                children: [
                  if (paginated) ...[
                    _arrow(currentPage, pages, arrowSize, previous: true),
                    SizedBox(width: gap),
                  ],
                  Expanded(
                    child: Center(
                      child: Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        alignment: WrapAlignment.center,
                        children: [
                          for (var i = 0; i < visibleImages.length; i++)
                            SizedBox(
                              width: cellWidth,
                              height: side,
                              child: _tecla(visibleImages[i], offset + i),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (paginated) ...[
                    SizedBox(width: gap),
                    _arrow(currentPage, pages, arrowSize, previous: false),
                  ],
                ],
              ),
            ),
            SizedBox(height: gap),
            SizedBox(height: actionsHeight, child: _acciones(width, gap)),
          ],
        ),
      );
    },
  );

  Widget _arrow(int page, int pages, double size, {required bool previous}) =>
      SizedBox.square(
        dimension: size,
        child: NavigationArrowButton(
          previous: previous,
          label: previous ? 'Pictogramas anteriores' : 'Más pictogramas',
          size: size,
          iconSize: size * .75,
          onPressed:
              widget.habilitado &&
                  !widget.fallo &&
                  (previous ? page > 0 : page < pages - 1)
              ? () => setState(() => _page = page + (previous ? -1 : 1))
              : null,
        ),
      );

  Widget _acciones(
    double width,
    double gap,
  ) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: width < 320 ? 1.1 : 1.2,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed:
                widget.habilitado &&
                    !widget.fallo &&
                    widget.password.text.isNotEmpty
                ? _borrar
                : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: _rotulo('Borrar', Icons.backspace_outlined, width),
          ),
        ),
        if (!widget.autoSubmitOnComplete) ...[
          SizedBox(width: gap),
          Expanded(
            child: FilledButton(
              onPressed: widget.puedeEnviar && !widget.fallo
                  ? widget.onSubmit
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: widget.fallo
                    ? Paleta.terracotaTinta
                    : widget.recuperado
                    ? Paleta.bosque
                    : null,
                disabledBackgroundColor: widget.fallo
                    ? Paleta.terracotaTinta
                    : widget.recuperado
                    ? Paleta.bosque
                    : null,
                foregroundColor: widget.fallo || widget.recuperado
                    ? Colors.white
                    : null,
                disabledForegroundColor: widget.fallo || widget.recuperado
                    ? Colors.white
                    : null,
              ),
              child: _rotulo(
                widget.enviando ? widget.busyLabel : widget.actionLabel,
                widget.actionIcon,
                width,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _rotulo(String label, IconData icon, double width) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (width >= 420) ...[Icon(icon, size: 24), const SizedBox(width: 8)],
      Flexible(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: width < 420 ? 16 : 22,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );

  Widget _marcador(double side, double gap) => Semantics(
    liveRegion: true,
    label: widget.fallo
        ? 'Contraseña incorrecta. La secuencia se ha borrado.'
        : '${widget.password.text.length} imágenes seleccionadas; máximo ${widget.maxLength}',
    excludeSemantics: true,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < widget.maxLength; i++) ...[
          if (i > 0) SizedBox(width: gap),
          _casilla(i, side),
        ],
      ],
    ),
  );

  Widget _casilla(int index, double side) {
    final id = index < widget.password.text.length
        ? int.parse(widget.password.text[index])
        : null;
    final seleccionada = widget.images
        .where((image) => image.id == id)
        .firstOrNull;
    final casilla = Container(
      width: side,
      height: side,
      padding: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: seleccionada == null ? Paleta.blanco : Paleta.bosqueSuave,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: widget.fallo
          ? FittedBox(
              child: const Icon(
                Icons.close,
                size: 64,
                color: Paleta.terracotaTinta,
              ),
            )
          : seleccionada == null
          ? null
          : ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                seleccionada.bytes,
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
    );
    return index >= _minLength && seleccionada == null && !widget.fallo
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }

  Widget _tecla(PasswordLoginImage image, int index) => Semantics(
    label: 'Seleccionar imagen ${index + 1}',
    button: true,
    excludeSemantics: true,
    child: OutlinedButton(
      key: ValueKey('password-image-${image.id}'),
      onPressed: widget.habilitado && !widget.fallo && !_completa
          ? () => _escribir(image.id)
          : null,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.all(4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Image.memory(
        image.bytes,
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
      ),
    ),
  );
}

/// Teclado numérico para alumnos que usan una contraseña de cifras.
/// Las cifras se muestran en las casillas para que no queden censuradas.
class StudentNumericPasswordPad extends StatelessWidget {
  const StudentNumericPasswordPad({
    super.key,
    required this.password,
    required this.habilitado,
    required this.puedeEnviar,
    required this.enviando,
    required this.onSubmit,
    required this.onChange,
    this.autoSubmitOnComplete = false,
    this.minLength,
    this.maxLength = maxContrasenaAlumno,
    this.fallo = false,
    this.recuperado = false,
    this.actionLabel = 'Iniciar sesión',
    this.busyLabel = 'Entrando…',
    this.actionIcon = Icons.login,
  }) : assert((minLength ?? maxLength) >= minLongitudContrasenaAlumno),
       assert(maxLength <= maxContrasenaAlumno),
       assert((minLength ?? maxLength) <= maxLength);

  final TextEditingController password;
  final bool habilitado;
  final bool puedeEnviar;
  final bool enviando;
  /// Actívalo solo en el login; los formularios de cambio siguen confirmando.
  final bool autoSubmitOnComplete;
  final bool fallo;
  final bool recuperado;
  final VoidCallback onSubmit;
  final VoidCallback onChange;
  final int? minLength;
  final int maxLength;
  final String actionLabel;
  final String busyLabel;
  final IconData actionIcon;

  static const _minAnchoTecla = 88.0;
  static const _separacion = 10.0;

  int get _minLength => minLength ?? maxLength;

  bool get _completa => password.text.length >= maxLength;

  void _escribir(int digito) {
    if (_completa) return;
    password.text += '$digito';
    onChange();
    if (autoSubmitOnComplete && _completa) onSubmit();
  }

  void _borrar() {
    if (password.text.isNotEmpty) {
      password.text = password.text.substring(0, password.text.length - 1);
      onChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          label: fallo
              ? 'Contraseña incorrecta. La secuencia se ha borrado.'
              : '${password.text.length} de $maxLength '
                    'dígitos introducidos',
          excludeSemantics: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [for (var i = 0; i < maxLength; i++) _casilla(i, bajo)],
          ),
        ),
        SizedBox(height: bajo ? 8 : 12),
        LayoutBuilder(
          builder: (context, restricciones) {
            final columnas =
                ((restricciones.maxWidth + _separacion) /
                        (_minAnchoTecla + _separacion))
                    .floor()
                    .clamp(2, 5);
            final ancho =
                (restricciones.maxWidth - _separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var digit = 0; digit <= 9; digit++)
                  SizedBox(
                    width: ancho,
                    child: Semantics(
                      label: 'Dígito $digit',
                      button: true,
                      excludeSemantics: true,
                      child: OutlinedButton(
                        onPressed: habilitado && !fallo && !_completa
                            ? () => _escribir(digit)
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            vertical: bajo ? 14 : 22,
                          ),
                          minimumSize: Size(0, bajo ? 158 : 194),
                          textStyle: TextStyle(
                            fontSize: bajo ? 28 : 34,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text('$digit'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: bajo ? 10 : 16),
        Row(
          children: [
            Expanded(child: _botonBorrar(bajo)),
            if (!autoSubmitOnComplete) ...[
              const SizedBox(width: 16),
              Expanded(
                child: FilledButton.icon(
                  onPressed: puedeEnviar && !fallo ? onSubmit : null,
                  icon: Icon(actionIcon),
                  label: Text(
                    enviando ? busyLabel : actionLabel,
                    style: TextStyle(
                      fontSize: bajo ? 22 : 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: Size(0, bajo ? 84 : 104),
                    backgroundColor: fallo
                        ? Paleta.terracotaTinta
                        : recuperado
                        ? Paleta.bosque
                        : null,
                    disabledBackgroundColor: fallo
                        ? Paleta.terracotaTinta
                        : recuperado
                        ? Paleta.bosque
                        : null,
                    foregroundColor: fallo || recuperado ? Colors.white : null,
                    disabledForegroundColor: fallo || recuperado
                        ? Colors.white
                        : null,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _botonBorrar(bool bajo) => OutlinedButton.icon(
    onPressed: habilitado && !fallo && password.text.isNotEmpty ? _borrar : null,
    style: OutlinedButton.styleFrom(
      minimumSize: Size(0, bajo ? 84 : 104),
      textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
    ),
    icon: Icon(Icons.backspace_outlined, size: bajo ? 30 : 36),
    label: const Text('Borrar'),
  );

  Widget _casilla(int index, bool bajo) {
    final tieneDigito = index < password.text.length;
    final casilla = Container(
      width: bajo ? 92 : 108,
      height: bajo ? 94 : 110,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tieneDigito ? Paleta.bosqueSuave : Paleta.blanco,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: fallo
          ? const Icon(Icons.close, size: 64, color: Paleta.terracotaTinta)
          : tieneDigito
          ? Text(
              password.text[index],
              style: TextStyle(
                color: Paleta.bosque,
                fontSize: bajo ? 42 : 48,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
    return index >= _minLength && !tieneDigito && !fallo
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }
}
