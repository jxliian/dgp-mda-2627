// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive para
// tablets, evitar scroll evitable y desplazamientos, coherencia visual,
// reutilización, hardcodeo mínimo, pictogramas ARASAAC compartidos y revisión
// tras cada cambio; preguntar ante ambigüedades y no tocar backend sin petición.
// Criterios de calidad: controles táctiles amplios, texto accesible, diseño
// adaptable a tablets, estados estables y lógica común para cada perfil.
// Cada interruptor lleva el pictograma de ARASAAC de su ajuste, resuelto por
// el proveedor compartido y con su icono de siempre como respaldo. Los
// símbolos de tamaño de letra, tareas y días **no** se sustituyen: no son
// adorno, son la diferencia entre una opción y otra ---enseñan la proporción
// que se está eligiendo---, y un pictograma la escondería.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../services/pictogram_provider.dart';
import '../ui/ui.dart';
import 'color_settings_screen.dart';

/// Las categorías, sus campos y su presentación son comunes a todos los roles.
enum AccessSettingsSection {
  personalization('Personalización', Icons.tune, 'personalizacion', {
    'fontsize',
    'ntasks_visible',
    'ndays_visible',
    'main_col',
    'sec_col',
  }),
  supports('Apoyos', Icons.volunteer_activism_outlined, 'apoyos', {
    'pictograms',
    'contrast',
    'talkback',
    'timebar',
  }),
  actions('Acciones', Icons.rule_folder_outlined, 'acciones', {
    'prof_mod',
    'profile_mod',
    'task_mod',
    'predefined_tasks',
    'img_pwd',
    'mainpage_tasks',
    'npwd_imgs_visible',
  });

  const AccessSettingsSection(
    this.title,
    this.icon,
    this.concept,
    this.fieldNames,
  );
  final String title;
  final IconData icon;
  final String concept;
  final Set<String> fieldNames;
}

/// Editor reutilizable de cada categoría de accesibilidad.
class AccessEditor extends StatefulWidget {
  const AccessEditor({
    super.key,
    required this.settings,
    required this.section,
    this.enabled = true,
    this.onChange,
  });

  final AccessSettings settings;
  final AccessSettingsSection section;
  final bool enabled;
  final VoidCallback? onChange;

  @override
  State<AccessEditor> createState() => _AccessEditorState();
}

class _AccessEditorState extends State<AccessEditor> {
  static const _tamanosDeLetra = [
    Opcion(16, 'Normal'),
    Opcion(20, 'Grande'),
    Opcion(26, 'Muy grande'),
    Opcion(32, 'Enorme'),
  ];
  static const _tareasPorPagina = [
    Opcion(1, 'Una'),
    Opcion(2, 'Dos'),
    Opcion(3, 'Tres'),
    Opcion(AccessSettings.maxTasksPerAgendaPage, 'Cuatro'),
  ];
  static const _diasVisibles = [
    Opcion(0, 'Hoy'),
    Opcion(3, 'Tres días'),
    Opcion(5, 'Lun. a vie.'),
    Opcion(7, 'Semana'),
  ];
  static const _apoyos = {
    'pictograms': ('Apoyos visuales', Icons.image_outlined),
    'contrast': ('Alto contraste', Icons.contrast),
    'talkback': ('Botones para escuchar', Icons.volume_up_outlined),
    'timebar': ('Tiempo en números', Icons.timer_outlined),
  };
  static const _permisos = {
    'prof_mod': ('Personalización avanzada', Icons.tune),
    'profile_mod': (
      'Puede cambiar sus ajustes',
      Icons.manage_accounts_outlined,
    ),
    'task_mod': (
      'Puede crear y modificar tareas',
      Icons.add_task,
    ),
    'predefined_tasks': (
      'Bloquear tareas y pasos del banco',
      Icons.collections_bookmark_outlined,
    ),
    'img_pwd': ('Acceso con contraseña de imágenes', Icons.key_outlined),
    'mainpage_tasks': ('Pantalla principal: tareas', Icons.checklist_outlined),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.enabled ||
          widget.section != AccessSettingsSection.actions ||
          !widget.settings.flag('task_mod') ||
          !widget.settings.flag('predefined_tasks')) {
        return;
      }
      setState(() {
        widget.settings.values['stud_access_predefined_tasks'] = false;
        widget.settings.knownKeys.add('stud_access_predefined_tasks');
      });
      widget.onChange?.call();
    });
  }

  void _guardar(String clave, Object valor) {
    widget.settings.values['stud_access_$clave'] = valor;
    widget.settings.knownKeys.add('stud_access_$clave');
    if (clave == 'task_mod' && valor == true) {
      widget.settings.values['stud_access_predefined_tasks'] = false;
      widget.settings.knownKeys.add('stud_access_predefined_tasks');
    }
    widget.onChange?.call();
  }

  Future<void> _abrirColores() async {
    // Edición transaccional: cancelar o volver atrás descarta los colores.
    final resultado = await openPage<AccessSettings>(
      context,
      ColorSettingsScreen(
        settings: widget.settings.copy(),
        enabled: widget.enabled,
      ),
    );
    if (!mounted || resultado == null) return;
    for (final clave in ['main_col', 'sec_col']) {
      final field = 'stud_access_$clave';
      if (resultado.knownKeys.contains(field)) {
        widget.settings.values[field] = resultado.values[field];
        widget.settings.knownKeys.add(field);
      }
    }
    widget.onChange?.call();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => switch (widget.section) {
    AccessSettingsSection.personalization => _personalizacion(),
    AccessSettingsSection.supports => _interruptores(_apoyos),
    AccessSettingsSection.actions => _interruptores(_permisos),
  };

  Widget _personalizacion() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final grupos = [
            _opciones(
              clave: 'fontsize',
              etiqueta: 'Tamaño de letra',
              opciones: _tamanosDeLetra,
              simbolo: SimboloDeLetra.new,
            ),
            _opciones(
              clave: 'ntasks_visible',
              etiqueta: 'Tareas a la vez',
              opciones: _tareasPorPagina,
              simbolo: SimboloDeTareas.new,
              vertical: false,
              anchoOpcion: 112,
            ),
            _opciones(
              clave: 'ndays_visible',
              etiqueta: 'Días que puede ver',
              opciones: _diasVisibles,
              simbolo: SimboloDeDias.new,
            ),
          ];
          if (constraints.maxWidth < Pantalla.media) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final grupo in grupos) ...[
                  grupo,
                  const SizedBox(height: 12),
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < grupos.length; index++) ...[
                if (index > 0) const SizedBox(width: 24),
                Expanded(child: grupos[index]),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: 20),
      _botonDeColores(),
    ],
  );

  Widget _interruptores(Map<String, (String, IconData)> opciones) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final dosColumnas = constraints.maxWidth >= Pantalla.media;
          final ancho = dosColumnas
              ? (constraints.maxWidth - 24) / 2
              : constraints.maxWidth;
          return Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final entrada in opciones.entries)
                SizedBox(
                  width: ancho,
                  child: _interruptor(entrada.key, entrada.value),
                ),
            ],
          );
        },
      );

  Widget _opciones({
    required String clave,
    required String etiqueta,
    required List<Opcion<int>> opciones,
    required Widget Function(int) simbolo,
    bool vertical = true,
    double anchoOpcion = 148,
  }) {
    final actual = widget.settings.number(clave);
    final valorElegido = opciones.any((opcion) => opcion.value == actual)
        ? actual
        // El backend puede conservar el valor 5 de perfiles anteriores. La
        // interfaz lo representa con el máximo de columnas legibles (4).
        : clave == 'ntasks_visible' &&
              actual > AccessSettings.maxTasksPerAgendaPage
        ? AccessSettings.maxTasksPerAgendaPage
        : opciones.first.value;
    return OptionPicker<int>(
      label: etiqueta,
      enabled: widget.enabled,
      vertical: vertical,
      optionWidth: anchoOpcion,
      value: !widget.settings.knownKeys.contains('stud_access_$clave')
          ? null
          : valorElegido,
      onChanged: (valor) => setState(() => _guardar(clave, valor)),
      options: [
        for (final opcion in opciones)
          Opcion(opcion.value, opcion.label, leading: simbolo(opcion.value)),
      ],
    );
  }

  Widget _botonDeColores() => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton.icon(
        onPressed: widget.enabled ? _abrirColores : null,
        icon: const Icon(Icons.palette_outlined),
        label: const Text('Colores'),
      ),
      for (final clave in ['main_col', 'sec_col'])
        if (widget.settings.knownKeys.contains('stud_access_$clave'))
          MuestraDeColor(widget.settings.color(clave)),
    ],
  );

  /// Pictograma del ajuste, con su icono detrás por si no llega.
  Widget _simboloDelAjuste(String clave, IconData icono) {
    final id = Pictograms.delInterfaz(clave);
    final respaldo = Icon(icono, size: 28);
    if (id == null) return respaldo;
    return SizedBox.square(
      dimension: 34,
      child: Image(
        image: Pictograms.compartido.imagen(id),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => respaldo,
        loadingBuilder: (context, child, progreso) =>
            progreso == null ? child : respaldo,
      ),
    );
  }

  Widget _interruptor(String clave, (String, IconData) definicion) {
    final (etiqueta, icono) = definicion;
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      secondary: _simboloDelAjuste(clave, icono),
      visualDensity: VisualDensity.compact,
      title: Text(etiqueta),
      subtitle: widget.settings.knownKeys.contains('stud_access_$clave')
          ? null
          : const Text('Propuesta sin guardar'),
      value: widget.settings.flag(clave),
      onChanged:
          widget.enabled &&
                  !(clave == 'predefined_tasks' &&
                      widget.settings.flag('task_mod'))
          ? (valor) => setState(() => _guardar(clave, valor))
          : null,
    );
  }
}
