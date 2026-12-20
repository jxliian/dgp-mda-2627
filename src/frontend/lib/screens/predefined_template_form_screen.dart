// LLM: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// objetivos táctiles adecuados, diseño responsive para tablets, evitar scroll
// evitable, coherencia visual, reducir desplazamientos, reutilizar recursos,
// usar ARASAAC mediante el proveedor compartido, revisar funcionamiento tras
// cada cambio, preguntar ante ambigüedades y no tocar backend sin petición.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../models/validation.dart';
import '../services/api_client.dart';
import '../services/profile_photos.dart';
import '../services/pictogram_provider.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import '../ui/widgets/quarter_hour_picker.dart';
import 'pictogram_picker_screen.dart';

/// Formulario común para crear una plantilla de tarea o de paso.
/// Las acciones permanecen fijas en el pie; la segunda pantalla ajusta el
/// selector visual al alto disponible para no necesitar scroll.
class PredefinedTemplateFormScreen extends StatefulWidget {
  const PredefinedTemplateFormScreen({
    super.key,
    required this.task,
    this.template,
  });

  final bool task;
  final PredefinedCatalogItem? template;

  @override
  State<PredefinedTemplateFormScreen> createState() =>
      _PredefinedTemplateFormScreenState();
}

enum _ApoyoVisual { ninguno, pictograma, imagen }

class _PredefinedTemplateFormScreenState
    extends State<PredefinedTemplateFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _duracion = TextEditingController(text: '15');
  final _categoria = TextEditingController();
  final _descripcionImagen = TextEditingController();

  int pagina = 0;
  int? pictogramaId;
  Uint8List? imagen;
  _ApoyoVisual apoyo = _ApoyoVisual.ninguno;
  TimeOfDay horaInicio = const TimeOfDay(hour: 17, minute: 0);
  String? _existingImageUrl;
  String? _imageFilename;
  bool guardando = false;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    if (template == null) return;
    _titulo.text = template.title;
    _categoria.text = template.category ?? '';
    pictogramaId = template.pictogramId;
    _existingImageUrl = template.imageUrl;
    _descripcionImagen.text = template.imageAlt ?? '';
    if (template.imageUrl != null) {
      apoyo = _ApoyoVisual.imagen;
    } else if (template.pictogramId != null) {
      apoyo = _ApoyoVisual.pictograma;
    }
    if (template is PredefinedTaskTemplate) {
      _duracion.text = template.duration.toString();
      final parts = template.startHour?.split(':') ?? const [];
      if (parts.length >= 2) {
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        if (hour != null && minute != null && hour >= 0 && hour < 24) {
          horaInicio = TimeOfDay(hour: hour, minute: minute);
        }
      }
    }
  }

  @override
  void dispose() {
    _titulo.dispose();
    _duracion.dispose();
    _categoria.dispose();
    _descripcionImagen.dispose();
    super.dispose();
  }

  String get _tituloPantalla =>
      widget.template != null
          ? (widget.task ? 'Editar tarea del banco' : 'Editar paso del banco')
          : (widget.task
                ? 'Crear tarea para el banco'
                : 'Crear paso para el banco');

  String get _horaInicioTexto =>
      '${horaInicio.hour.toString().padLeft(2, '0')}:${horaInicio.minute.toString().padLeft(2, '0')}';

  Future<void> _elegirHoraInicio() async {
    final elegida = await showQuarterHourPicker(
      context,
      initialTime: horaInicio,
    );
    if (!mounted || elegida == null) return;
    setState(() => horaInicio = elegida);
  }

  bool get _puedeGuardar =>
      !guardando &&
      (switch (apoyo) {
        _ApoyoVisual.ninguno => true,
        _ApoyoVisual.pictograma => pictogramaId != null,
        _ApoyoVisual.imagen => imagen != null || _existingImageUrl != null,
      });

  Future<void> _elegirPictograma() async {
    final id = await openPage<int>(
      context,
      PictogramPickerScreen(initialSearch: _titulo.text.trim()),
    );
    if (!mounted || id == null) return;
    setState(() {
      pictogramaId = id;
      apoyo = _ApoyoVisual.pictograma;
    });
  }

  Future<void> _elegirImagen() async {
    try {
      final archivo = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Imágenes PNG, JPEG o WebP',
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
          ),
        ],
      );
      if (archivo == null) return;
      final bytes = await prepareProfilePhoto(await archivo.readAsBytes());
      if (!mounted) return;
      setState(() {
        imagen = bytes;
        _imageFilename = archivo.name;
        _existingImageUrl = null;
        apoyo = _ApoyoVisual.imagen;
      });
    } on Object catch (error) {
      if (!mounted) return;
      AppScope.of(context).confirm(
        error is FormatException
            ? error.message
            : 'No se pudo abrir la imagen.',
      );
    }
  }

  void _continuar() {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => pagina = 1);
  }

  Future<void> _guardar() async {
    if (!_puedeGuardar) return;
    setState(() => guardando = true);
    try {
      final repositorio = AppScope.of(context).repository;
      final template = widget.template;
      final pictogramaElegido = apoyo == _ApoyoVisual.pictograma
          ? pictogramaId
          : null;
      final imagenElegida = apoyo == _ApoyoVisual.imagen;
      final alt = imagenElegida
          ? (_descripcionImagen.text.trim().isEmpty
                ? _titulo.text.trim()
                : _descripcionImagen.text.trim())
          : null;
      late final int id;
      if (template != null) {
        id = await _actualizarPlantilla(
          repositorio,
          template,
          pictogramId: pictogramaElegido,
          useImage: imagenElegida,
          imageAltText: alt,
        );
      } else if (widget.task) {
        id = await repositorio.createPredefinedTask(
          title: _titulo.text.trim(),
          duration: int.parse(_duracion.text.trim()),
          startHour: _horaInicioTexto,
          category: _categoria.text,
          pictogramId: pictogramaElegido,
          image: imagenElegida ? imagen : null,
          imageAltText: alt,
        );
      } else {
        id = await repositorio.createPredefinedStep(
          description: _titulo.text.trim(),
          category: _categoria.text,
          pictogramId: pictogramaElegido,
          image: imagenElegida ? imagen : null,
          imageAltText: alt,
        );
      }
      if (mounted) Navigator.of(context).pop(id);
    } on Object catch (error) {
      if (!mounted) return;
      AppScope.of(context).confirm(
        error is ApiException
            ? error.message
            : 'No se pudo guardar la plantilla.',
      );
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  Future<int> _actualizarPlantilla(
    AutovidaRepository repositorio,
    PredefinedCatalogItem template, {
    required int? pictogramId,
    required bool useImage,
    required String? imageAltText,
  }) async {
    if (template is PredefinedTaskTemplate) {
      await repositorio.updatePredefinedTask(
        previous: template,
        title: _titulo.text.trim(),
        duration: int.parse(_duracion.text.trim()),
        startHour: _horaInicioTexto,
        category: _categoria.text,
        pictogramId: pictogramId,
        useImage: useImage,
        image: useImage ? imagen : null,
        imageAltText: imageAltText,
        imageFilename: _imageFilename,
      );
    } else if (template is PredefinedStepTemplate) {
      await repositorio.updatePredefinedStep(
        previous: template,
        description: _titulo.text.trim(),
        category: _categoria.text,
        pictogramId: pictogramId,
        useImage: useImage,
        image: useImage ? imagen : null,
        imageAltText: imageAltText,
        imageFilename: _imageFilename,
      );
    }
    return template.id;
  }

  Widget _campo({
    required String label,
    required TextEditingController controller,
    required String hint,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLength = 100,
    ValueChanged<String>? onChanged,
    required double factorEspaciado,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleMedium),
      SizedBox(
        height: (8 * factorEspaciado).clamp(4.0, 8.0).toDouble(),
      ),
      Semantics(
        label: label,
        textField: true,
        child: TextFormField(
          controller: controller,
          maxLength: maxLength,
          keyboardType: keyboardType,
          validator: validator,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            isDense: factorEspaciado < .8,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: (18 * factorEspaciado)
                  .clamp(10.0, 18.0)
                  .toDouble(),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _contenidoDatos({required double factorEspaciado}) => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _campo(
          label: widget.task ? 'Nombre de la tarea' : 'Nombre del paso',
          controller: _titulo,
          hint: widget.task
              ? 'Escribe el nombre de la tarea'
              : 'Escribe el nombre del paso',
          validator: requiredText,
          onChanged: (_) => setState(() {}),
          factorEspaciado: factorEspaciado,
        ),
        SizedBox(
          height: (22 * factorEspaciado).clamp(8.0, 22.0).toDouble(),
        ),
        if (widget.task) ...[
          _campo(
            label: 'Duración',
            controller: _duracion,
            hint: 'Minutos',
            keyboardType: TextInputType.number,
            validator: (value) {
              final minutos = int.tryParse(value?.trim() ?? '');
              return minutos == null || minutos < 1
                  ? 'Indica una duración de al menos un minuto.'
                  : null;
            },
            factorEspaciado: factorEspaciado,
          ),
          SizedBox(
            height: (22 * factorEspaciado).clamp(8.0, 22.0).toDouble(),
          ),
          Text('Hora de inicio', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: 'Hora de inicio: $_horaInicioTexto. Cambiar hora',
            onTap: _elegirHoraInicio,
            child: OutlinedButton.icon(
              onPressed: _elegirHoraInicio,
              icon: const Icon(Icons.schedule_outlined),
              label: Text(_horaInicioTexto),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, Medidas.alturaBoton),
                alignment: Alignment.centerLeft,
              ),
            ),
          ),
          SizedBox(
            height: (22 * factorEspaciado).clamp(8.0, 22.0).toDouble(),
          ),
        ],
        _campo(
          label: 'Categoría (opcional)',
          controller: _categoria,
          hint: 'Escribe una categoría',
          factorEspaciado: factorEspaciado,
        ),
      ],
    ),
  );

  Widget _selectorApoyo() => LayoutBuilder(
    builder: (context, constraints) {
      void elegir(_ApoyoVisual valor) => setState(() => apoyo = valor);
      if (constraints.maxWidth < 430) {
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (valor, texto, icono) in const [
              (_ApoyoVisual.ninguno, 'Ninguno', Icons.block_outlined),
              (_ApoyoVisual.pictograma, 'Pictograma', Icons.category_outlined),
              (_ApoyoVisual.imagen, 'Imagen', Icons.image_outlined),
            ])
              ChoiceChip(
                selected: apoyo == valor,
                onSelected: (_) => elegir(valor),
                avatar: Icon(icono, size: 20),
                label: Text(texto),
              ),
          ],
        );
      }
      return SegmentedButton<_ApoyoVisual>(
        segments: const [
          ButtonSegment(
            value: _ApoyoVisual.ninguno,
            label: Text('Ninguno'),
            icon: Icon(Icons.block_outlined),
          ),
          ButtonSegment(
            value: _ApoyoVisual.pictograma,
            label: Text('Pictograma'),
            icon: Icon(Icons.category_outlined),
          ),
          ButtonSegment(
            value: _ApoyoVisual.imagen,
            label: Text('Imagen'),
            icon: Icon(Icons.image_outlined),
          ),
        ],
        selected: {apoyo},
        onSelectionChanged: (seleccion) {
          if (seleccion.isNotEmpty) elegir(seleccion.single);
        },
      );
    },
  );

  Widget _cuadradoVisual({
    required double lado,
    required bool esPictograma,
  }) {
    final selector = esPictograma ? _elegirPictograma : _elegirImagen;
    return Semantics(
      button: true,
      label: esPictograma
          ? pictogramaId == null
                ? 'Elegir pictograma'
                : 'Cambiar pictograma'
          : imagen == null
          ? 'Elegir imagen'
          : 'Cambiar imagen',
      onTap: selector,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: lado,
        child: OutlinedButton(
          onPressed: selector,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.all(10),
            minimumSize: const Size(
              Medidas.alturaBotonMenor,
              Medidas.alturaBotonMenor,
            ),
            backgroundColor: Theme.of(context).colorScheme.surface,
            side: BorderSide(
              color: Theme.of(context).colorScheme.outline,
              width: 2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Medidas.radioControl),
            ),
          ),
          child: ContentPicture(
            bytes: esPictograma ? null : imagen,
            imageUrl: esPictograma || imagen != null ? null : _existingImageUrl,
            alt: _descripcionImagen.text.trim().isEmpty
                ? _titulo.text.trim()
                : _descripcionImagen.text.trim(),
            pictogramId: esPictograma ? pictogramaId : null,
            icon: esPictograma
                ? (widget.task ? Icons.task_alt_outlined : Icons.checklist_outlined)
                : Icons.add_photo_alternate_outlined,
            size: (lado - 24).clamp(40.0, 216.0).toDouble(),
          ),
        ),
      ),
    );
  }

  Widget _contenidoVisual() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Elige cómo mostrar ${widget.task ? 'la tarea' : 'el paso'}.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Center(child: _selectorApoyo()),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (apoyo == _ApoyoVisual.ninguno) {
                return Center(
                  child: Text(
                    'La plantilla se mostrará sin imagen ni pictograma.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                );
              }
              final esPictograma = apoyo == _ApoyoVisual.pictograma;
              final enFila = !esPictograma && constraints.maxWidth >= 520;
              final maxLadoAltura = (enFila || esPictograma
                      ? constraints.maxHeight - 8
                      : constraints.maxHeight * .45)
                  .clamp(64.0, 240.0)
                  .toDouble();
              final lado = math.min(
                maxLadoAltura,
                (constraints.maxWidth * (enFila ? .38 : .78))
                    .clamp(64.0, 240.0)
                    .toDouble(),
              ).toDouble();
              final cuadro = _cuadradoVisual(
                lado: lado,
                esPictograma: esPictograma,
              );
              if (esPictograma) return Center(child: cuadro);

              final descripcion = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Descripción de la imagen (opcional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Descripción de la imagen (opcional)',
                    textField: true,
                    child: TextField(
                      controller: _descripcionImagen,
                      maxLength: 255,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'Describe la imagen',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              );
              return Center(
                child: enFila
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          cuadro,
                          const SizedBox(width: 24),
                          SizedBox(
                            width: math.min(360.0, constraints.maxWidth - lado - 24)
                                .toDouble(),
                            child: descripcion,
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          cuadro,
                          const SizedBox(height: 12),
                          SizedBox(width: constraints.maxWidth, child: descripcion),
                        ],
                      ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _pie(BuildContext context, BoxConstraints constraints) {
    final ancho = constraints.maxWidth;
    if (pagina == 0) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: guardando ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
              label: const Text('Cancelar'),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: FilledButton.icon(
              onPressed: guardando ? null : _continuar,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Continuar'),
            ),
          ),
        ],
      );
    }
    final children = <Widget>[
      Expanded(
        child: OutlinedButton.icon(
          onPressed: guardando ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
          label: const Text('Cancelar'),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: guardando ? null : () => setState(() => pagina = 0),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Anterior'),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: FilledButton.icon(
          onPressed: _puedeGuardar ? _guardar : null,
          icon: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: SizedBox.square(
              dimension: 36,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Image(
                  image: Pictograms.compartido.imagen(5514),
                  errorBuilder: (context, error, stack) => Icon(
                    Icons.save_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
          label: Text(guardando ? 'Guardando…' : 'Guardar'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, Medidas.alturaBoton),
          ),
        ),
      ),
    ];
    // Los tres botones de la segunda pantalla caben a partir de una tableta;
    // en una pantalla estrecha se reparten en dos filas fijas, sin tapar campos.
    if (pagina == 1 && ancho < 620) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [children[0], children[1], children[2]]),
          const SizedBox(height: 10),
          Row(children: [children[4]]),
        ],
      );
    }
    return Row(children: children);
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: _tituloPantalla,
    fitContentToViewport: true,
    maxContentWidth: 1120,
    child: LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(
            child: pagina == 0
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                    child: _contenidoDatos(
                      factorEspaciado: (constraints.maxHeight / 760)
                          .clamp(.45, 1.0)
                          .toDouble(),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: _contenidoVisual(),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: _pie(context, constraints),
          ),
        ],
      ),
    ),
  );
}
