import 'package:flutter/material.dart';

import '../services/arasaac.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';

/// Catálogo de pictogramas de ARASAAC para elegir uno.
///
/// Devuelve el número del pictograma elegido, o `null` si se sale sin elegir.
/// Quitar el que ya hay no se hace aquí: se hace desde donde se ve, que es
/// donde se entiende qué se está quitando.
class PictogramPickerScreen extends StatefulWidget {
  const PictogramPickerScreen({super.key, this.initialSearch = ''});

  /// Palabra de partida: el título de la tarea o la descripción del paso, que
  /// es casi siempre lo que se quiere dibujar.
  final String initialSearch;

  @override
  State<PictogramPickerScreen> createState() => _PictogramPickerScreenState();
}

class _PictogramPickerScreenState extends State<PictogramPickerScreen> {
  late final TextEditingController busqueda = TextEditingController(
    text: widget.initialSearch.trim(),
  );
  List<Pictogram>? resultados;
  bool buscando = false;
  String? error;
  String ultimaBusqueda = '';

  @override
  void initState() {
    super.initState();
    if (busqueda.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => buscar());
    }
  }

  @override
  void dispose() {
    busqueda.dispose();
    super.dispose();
  }

  Future<void> buscar() async {
    final texto = busqueda.text.trim();
    if (texto.isEmpty || buscando) return;
    setState(() {
      buscando = true;
      error = null;
      ultimaBusqueda = texto;
    });
    try {
      final encontrados = await AppScope.of(context).catalog.search(texto);
      if (mounted) setState(() => resultados = encontrados);
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => buscando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Buscar un pictograma',
    subtitle: 'Los dibujos son de ARASAAC. Escribe una palabra y elige uno.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: busqueda,
                enabled: !buscando,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => buscar(),
                decoration: const InputDecoration(
                  labelText: 'Palabra que buscar',
                  hintText: 'Por ejemplo: lavarse las manos',
                ),
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.icon(
              onPressed: buscando ? null : buscar,
              icon: const Icon(Icons.search),
              label: const Text('Buscar'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, Medidas.alturaBoton),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (error != null) Notice(error!, error: true),
        _resultados(),
      ],
    ),
  );

  Widget _resultados() {
    if (buscando) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (resultados == null) {
      return const Notice(
        'Escribe una palabra y pulsa «Buscar» para ver pictogramas.',
      );
    }
    if (resultados!.isEmpty) {
      return Notice('No hay pictogramas para «$ultimaBusqueda».');
    }
    return GridView.builder(
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: .86,
      ),
      itemCount: resultados!.length,
      itemBuilder: (context, i) => _ficha(resultados![i]),
    );
  }

  Widget _ficha(Pictogram pictograma) => Semantics(
    button: true,
    label: 'Elegir el pictograma de ${pictograma.label}',
    excludeSemantics: true,
    child: OutlinedButton(
      onPressed: () => Navigator.pop(context, pictograma.id),
      style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(10)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ContentPicture(
            pictogramId: pictograma.id,
            icon: Icons.image_outlined,
            size: 104,
          ),
          const SizedBox(height: 8),
          Text(
            pictograma.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15),
          ),
        ],
      ),
    ),
  );
}
