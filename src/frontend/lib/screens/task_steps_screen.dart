// LLM: prioriza las siguientes pautas: accesibilidad con etiquetas claras y
// controles táctiles amplios, diseño responsive para tablets, evitar scroll
// y desplazamientos innecesarios, mantener coherencia, reutilizar componentes
// y usar pictogramas ARASAAC desde el catálogo compartido.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../models/validation.dart';
import '../services/api_client.dart';
import '../services/content_images.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'pictogram_picker_screen.dart';

class TaskStepsScreen extends StatefulWidget {
  /// Gestión compartida por alumnos, tutores y personal según sus permisos.
  const TaskStepsScreen({super.key, required this.task, this.student})
    : current = null;

  /// La misma pantalla permite elegir un paso sin modificar la tarea.
  const TaskStepsScreen.select({
    super.key,
    required this.task,
    required int this.current,
  }) : student = null;
  final AgendaTask task;
  final AppUser? student;
  final int? current;

  bool get selecting => current != null;

  @override
  State<TaskStepsScreen> createState() => _TaskStepsScreenState();
}

class _TaskStepsScreenState extends State<TaskStepsScreen> {
  int revision = 0;
  bool changed = false;
  bool busy = false;
  String? notice;
  String? error;

  Future<void> openEditor(AgendaTask task, [TaskStep? editing]) async {
    if (busy) return;
    setState(() => busy = true);
    final step = await openPage<TaskStep>(
      context,
      _StepEditorScreen(task: task, step: editing),
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      // También se consulta al cancelar: una respuesta perdida pudo guardar el alta.
      revision++;
      if (step != null) {
        changed = true;
        error = null;
        notice = editing == null ? 'Paso guardado.' : 'Paso actualizado.';
      }
    });
  }

  Future<void> remove(AgendaTask task, TaskStep step) async {
    if (busy) return;
    setState(() => busy = true);
    final confirmed = await confirmDelete(
      context,
      'Eliminar paso',
      'Se eliminará «${step.description}». Los demás pasos conservarán su orden.',
    );
    if (!mounted) return;
    if (!confirmed) {
      setState(() => busy = false);
      return;
    }
    await mutate(
      () => AppScope.of(context).repository.deleteTaskStep(task, step.id),
      'Paso eliminado.',
    );
  }

  Future<void> move(AgendaTask task, int from, int to) async {
    if (busy) return;
    final ids = task.steps.map((s) => s.id).toList();
    ids.insert(to, ids.removeAt(from));
    setState(() => busy = true);
    await mutate(() async {
      final repo = AppScope.of(context).repository;
      if (repo.canReorderTaskSteps(task)) {
        await repo.reorderTaskSteps(task, ids);
      } else {
        await repo.updateTaskStep(task, task.steps[from].id, index: to);
      }
    }, 'Orden de los pasos actualizado.');
  }

  Future<void> mutate(Future<void> Function() action, String success) async {
    try {
      await action();
      if (mounted) {
        setState(() {
          changed = true;
          notice = success;
          error = null;
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          notice = null;
        });
      }
    } finally {
      // Una lectura segura reconcilia también conflictos o respuestas perdidas;
      // no se repite ninguna escritura al reintentar la carga.
      if (mounted) {
        setState(() {
          busy = false;
          revision++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !busy,
    child: PageShell(
      title: 'Pasos de la tarea',
      subtitle: widget.task.title,
      child: widget.selecting ? _stepList(widget.task) : _management(),
    ),
  );

  Widget _management() {
    final repo = AppScope.of(context).repository;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (notice != null) Notice(notice!),
        if (error != null) Notice(error!, error: true),
        LoadPanel<AgendaTask>(
          key: ValueKey(revision),
          load: () => repo.taskWithSteps(
            widget.task,
            student: widget.student?.username,
          ),
          builder: _stepList,
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      revision++;
                      notice = null;
                    }),
              icon: const Icon(Icons.refresh),
              label: const Text('Actualizar pasos'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => Navigator.pop(context, changed),
              child: const Text('Cerrar pasos'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stepList(AgendaTask task) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (!widget.selecting && task.steps.isEmpty)
        const Notice('Esta tarea todavía no tiene pasos.'),
      for (var i = 0; i < task.steps.length; i++)
        widget.selecting ? _selectionCard(task, i) : _stepCard(task, i),
      if (!widget.selecting) ...[
        const SizedBox(height: 20),
        if (AppScope.of(context).repository.canCreateTaskSteps(task))
          FilledButton.icon(
            onPressed: busy ? null : () => openEditor(task),
            icon: const Icon(Icons.add),
            label: const Text('Añadir paso'),
          ),
      ],
    ],
  );

  Widget _selectionCard(AgendaTask task, int i) {
    final paso = task.steps[i];
    return ActionTile(
      title: 'Paso ${i + 1}: ${paso.title}',
      subtitle: paso.description.isEmpty
          ? 'Sin explicación añadida'
          : paso.description,
      icon: paso.finished
          ? Icons.check_circle_outline
          : Icons.radio_button_unchecked,
      // El dibujo del paso, cuando lo tiene: en una lista de pasos es lo
      // primero que se reconoce, antes que el texto.
      leading: paso.pictogramId == null && paso.imageUrl == null
          ? null
          : ContentPicture(
              imageUrl: paso.imageUrl,
              alt: paso.imageAlt,
              pictogramId: paso.pictogramId,
              icon: Icons.image_outlined,
              size: 90,
            ),
      edge: paso.finished ? Paleta.bosque : Paleta.terracota,
      badges: [
        if (i == widget.current)
          const StatusBadge(
            'Estás aquí',
            tone: BadgeTone.attention,
            icon: Icons.place_outlined,
          ),
        if (paso.finished)
          const StatusBadge(
            'Hecho',
            tone: BadgeTone.done,
            icon: Icons.check_circle_outline,
          ),
      ],
      onTap: () => Navigator.pop(context, i),
    );
  }

  Widget _stepCard(AgendaTask task, int position) {
    final repo = AppScope.of(context).repository;
    final step = task.steps[position];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Paso ${position + 1}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 10),
            if (step.pictogramId == null && step.imageUrl == null)
              Text(step.description)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ContentPicture(
                    imageUrl: step.imageUrl,
                    alt: step.imageAlt,
                    pictogramId: step.pictogramId,
                    icon: Icons.image_outlined,
                    size: 78,
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Text(step.description)),
                ],
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                step.finished ? 'Completado' : 'Pendiente',
                tone: step.finished ? BadgeTone.done : BadgeTone.neutral,
              ),
            ),
            if (repo.canEditTaskSteps(task) ||
                repo.canDeleteTaskSteps(task) ||
                repo.canReorderTaskSteps(task))
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (repo.canReorderTaskSteps(task) ||
                      repo.canEditTaskSteps(task)) ...[
                    IconButton(
                      tooltip: 'Subir paso ${position + 1}',
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: busy || position == 0
                          ? null
                          : () => move(task, position, position - 1),
                    ),
                    IconButton(
                      tooltip: 'Bajar paso ${position + 1}',
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: busy || position == task.steps.length - 1
                          ? null
                          : () => move(task, position, position + 1),
                    ),
                  ],
                  if (repo.canEditTaskSteps(task))
                    TextButton.icon(
                      onPressed: busy ? null : () => openEditor(task, step),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar paso'),
                    ),
                  if (repo.canDeleteTaskSteps(task))
                    TextButton.icon(
                      onPressed: busy ? null : () => remove(task, step),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Eliminar paso'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _StepEditorScreen extends StatefulWidget {
  const _StepEditorScreen({required this.task, this.step});
  final AgendaTask task;
  final TaskStep? step;
  @override
  State<_StepEditorScreen> createState() => _StepEditorScreenState();
}

class _StepEditorScreenState extends State<_StepEditorScreen> {
  final form = GlobalKey<FormState>();
  final description = TextEditingController();
  final position = TextEditingController();

  @override
  void initState() {
    super.initState();
    description.text = widget.step?.description ?? '';
    position.text = '${(widget.step?.index ?? 0) + 1}';
    pictograma = widget.step?.pictogramId;
    guardado = widget.step;
  }

  bool busy = false;
  String? error;

  /// Pictograma de ARASAAC del paso, si se le pone uno.
  int? pictograma;

  /// El paso tal y como está guardado: al principio el que se abrió, y
  /// después el que devuelve el servidor, con su imagen al día.
  TaskStep? guardado;

  /// Imagen elegida cuando el paso todavía no existe. No hay a qué paso
  /// subirla, así que espera a que el alta la confirme.
  (Uint8List, String)? imagenPendiente;

  /// Sube la imagen del paso, o la recuerda si el paso aún no existe.
  Future<void> ponerImagen(Uint8List bytes, String filename) async {
    final paso = guardado;
    if (paso == null) {
      setState(() => imagenPendiente = (bytes, filename));
      return;
    }
    final nuevo = await AppScope.of(
      context,
    ).repository.setTaskStepImage(widget.task, paso.id, bytes, filename);
    // La dirección no cambia al reemplazarla: hay que olvidar la copia
    // guardada para que el resto de pantallas no enseñe la anterior.
    _olvidarLaCache(paso.imageUrl);
    if (mounted) setState(() => guardado = nuevo);
  }

  Future<void> quitarImagen() async {
    final paso = guardado;
    if (paso == null) {
      setState(() => imagenPendiente = null);
      return;
    }
    final nuevo = await AppScope.of(
      context,
    ).repository.removeTaskStepImage(widget.task, paso.id);
    _olvidarLaCache(paso.imageUrl);
    if (mounted) setState(() => guardado = nuevo);
  }

  void _olvidarLaCache(String? url) {
    if (url != null) ContentImages.compartido.olvidarUna(url);
  }

  @override
  void dispose() {
    description.dispose();
    position.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final repo = AppScope.of(context).repository;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final existing = widget.step;
      final TaskStep created;
      if (existing == null) {
        created = await repo.createTaskStep(
          widget.task,
          description.text,
          pictogramId: pictograma,
        );
      } else {
        final text = description.text.trim();
        final index = int.parse(position.text) - 1;
        final cambiaElDibujo = pictograma != existing.pictogramId;
        if (text == existing.description &&
            index == existing.index &&
            !cambiaElDibujo) {
          setState(
            () => error = 'Modifica la descripción, la posición o el dibujo.',
          );
          return;
        }
        created = await repo.updateTaskStep(
          widget.task,
          existing.id,
          description: text == existing.description ? null : text,
          index: index == existing.index ? null : index,
          pictogramId: cambiaElDibujo ? pictograma : null,
          clearPictogram: cambiaElDibujo && pictograma == null,
        );
      }
      // La imagen necesita un paso con número: la elegida durante el alta
      // espera hasta aquí.
      final pendiente = imagenPendiente;
      final conImagen = pendiente == null
          ? created
          : await repo.setTaskStepImage(
              widget.task,
              created.id,
              pendiente.$1,
              pendiente.$2,
            );
      if (!mounted) return;
      setState(() => busy = false);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.pop(context, conImagen);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          final ambiguous =
              e is ApiException &&
              e is! FeatureUnavailable &&
              e.status == null &&
              e.code == null;
          error = ambiguous && widget.step == null
              ? '$e El paso podría haberse guardado. No se ha reintentado automáticamente; volver a enviarlo podría duplicarlo.'
              : e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> elegirPictograma() async {
    final elegido = await openPage<int>(
      context,
      PictogramPickerScreen(initialSearch: description.text),
    );
    if (elegido != null && mounted) setState(() => pictograma = elegido);
  }

  /// Dibujo del paso: se ve el que hay y se cambia o se quita desde aquí.
  /// El dibujo es el botón, igual que en el editor de tareas.
  Widget _pictograma() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PictogramField(
        pictogramId: pictograma,
        icon: Icons.image_outlined,
        enabled: !busy,
        size: 78,
        onPick: elegirPictograma,
        onClear: () => setState(() => pictograma = null),
      ),
      const SizedBox(width: 12),
      ContentImageField(
        imageUrl: guardado?.imageUrl,
        alt: guardado?.imageAlt,
        icon: Icons.add_photo_alternate_outlined,
        enabled: !busy,
        size: 78,
        onPick: ponerImagen,
        onClear: quitarImagen,
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _apoyoDelPaso,
            // El rótulo explica los dos apoyos; en pantallas estrechas se
            // corta antes que empujar a los botones.
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ],
  );

  /// Lo que acompaña a los dos botones de apoyo visual, según lo que ya
  /// tenga el paso.
  String get _apoyoDelPaso {
    final conFoto = guardado?.imageUrl != null || imagenPendiente != null;
    if (conFoto && pictograma != null) {
      return 'Este paso lleva foto y dibujo de ARASAAC. Se le enseña la foto.';
    }
    if (conFoto) return 'Este paso lleva una foto.';
    if (pictograma != null) return 'Este paso lleva un dibujo de ARASAAC.';
    return 'Puedes ponerle un dibujo de ARASAAC o una foto a este paso.';
  }

  @override
  Widget build(BuildContext context) => PopScope<TaskStep>(
    canPop: !busy,
    child: PageShell(
      title: widget.step == null ? 'Añadir paso' : 'Editar paso',
      subtitle: widget.task.title,
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.step == null
                  ? 'Describe una sola acción. El paso se añadirá al final y quedará pendiente.'
                  : 'Puedes cambiar la descripción y la posición. El estado del paso se conserva.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: description,
              validator: stepDescriptionError,
              enabled: !busy,
              minLines: 3,
              maxLines: 7,
              decoration: const InputDecoration(
                labelText: 'Descripción del paso *',
              ),
            ),
            if (widget.step != null) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: position,
                enabled: !busy,
                keyboardType: TextInputType.number,
                validator: positiveInteger,
                decoration: const InputDecoration(
                  labelText: 'Posición del paso *',
                  helperText: 'La primera posición es 1.',
                ),
              ),
            ],
            const SizedBox(height: 16),
            _pictograma(),
            if (error != null) Notice(error!, error: true),
            FormActions(
              busy: busy,
              onSave: save,
              label: widget.step == null ? 'Guardar paso' : 'Guardar cambios',
            ),
          ],
        ),
      ),
    ),
  );
}
