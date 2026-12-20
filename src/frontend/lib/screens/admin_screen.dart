// Pautas de calidad: prioriza las siguientes pautas: accesibilidad, diseño responsive para
// tablets, evitar scroll evitable, mantener posiciones estables, reutilizar
// recursos y usar pictogramas ARASAAC desde el catálogo compartido.
// Criterios de calidad para esta pantalla:
// - Adaptar la distribución a tablets y al tamaño disponible, evitando scroll innecesario.
// - Cuidar accesibilidad: contraste, texto legible, semántica y controles táctiles amplios.
// - Mantener posiciones y patrones visuales consistentes entre pantallas.
// - Reutilizar componentes y flujos; evitar lógica duplicada y valores hardcodeados.
// - Usar los pictogramas ARASAAC necesarios desde el proveedor compartido, sin llamadas directas a la API desde cada pantalla.

import 'package:flutter/material.dart';
import '../models/domain.dart';
import '../services/repository.dart';
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'class_editor_screen.dart';
import 'login_screen.dart';
import 'user_editor_screen.dart';

/// Inicio de administración: gestión de cuentas y de aulas del centro.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool mostrandoAulas = false;
  String busqueda = '';
  UserRole? rolFiltrado;

  /// Aula por la que se filtra la lista de cuentas, y sus miembros.
  String? aulaFiltrada;
  Set<String>? miembrosDelAula;
  int revision = 0;
  bool ocupado = false;
  String? aviso;
  String? error;

  /// Al elegir un aula se piden sus miembros una sola vez y se filtra en local.
  Future<void> filtrarPorAula(String? aula) async {
    setState(() {
      aulaFiltrada = aula;
      miembrosDelAula = null;
      error = null;
    });
    if (aula == null) return;
    try {
      final detalle = await AppScope.of(context).repository.classDetail(aula);
      if (mounted) {
        setState(
          () => miembrosDelAula = {
            for (final alumno in detalle.students) alumno.username,
            for (final persona in detalle.staff) persona.username,
          },
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  void _recargar(String? mensaje) => setState(() {
    revision++;
    aviso = mensaje;
  });

  Future<void> editarUsuario([AppUser? usuario]) async {
    final guardado = await openPage<bool>(
      context,
      UserEditorScreen(user: usuario),
    );
    if (mounted) _recargar(guardado == true ? 'Usuario guardado.' : null);
  }

  Future<void> editarAula([Classroom? aula]) async {
    final guardada = await openPage<bool>(
      context,
      ClassEditorScreen(classroom: aula),
    );
    if (mounted) _recargar(guardada == true ? 'Aula guardada.' : null);
  }

  Future<void> eliminarUsuario(AppUser usuario) => _eliminar(
    titulo: 'Eliminar usuario',
    mensaje:
        '¿Quieres eliminar a «${usuario.displayName}»? '
        'Se eliminará su cuenta y sus asociaciones.',
    accion: (repositorio) => repositorio.deleteUser(usuario),
  );

  Future<void> eliminarAula(Classroom aula) => _eliminar(
    titulo: 'Eliminar aula',
    mensaje:
        '¿Quieres eliminar «${aula.name}»? Se retirarán sus matrículas y '
        'tareas grupales. Las cuentas se conservan.',
    accion: (repositorio) => repositorio.deleteClass(aula.name),
  );

  Future<void> _eliminar({
    required String titulo,
    required String mensaje,
    required Future<void> Function(AutovidaRepository repositorio) accion,
  }) async {
    if (!await confirmDelete(context, titulo, mensaje) || !mounted) return;
    setState(() {
      ocupado = true;
      error = null;
      aviso = null;
    });
    try {
      await accion(AppScope.of(context).repository);
      if (mounted) AppScope.of(context).classroomsChanged();
      if (mounted) _recargar('Eliminado correctamente.');
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageShell(
      showBackButton: false,
      title: 'Gestión de usuarios y aulas',
      subtitle: 'Bienvenido: ${state.user!.displayName}',
      child: Column(
        children: [
          _selectorDeVista(),
          const SizedBox(height: 20),
          _buscador(),
          if (!mostrandoAulas) _filtroDeAula(),
          if (!mostrandoAulas) _filtroDeRoles(),
          const SizedBox(height: 24),
          if (error != null) Notice(error!, error: true),
          if (aviso != null) Notice(aviso!),
          if (mostrandoAulas) _listaDeAulas(state) else _listaDeUsuarios(state),
          ScreenActions(
            topPadding: 24,
            primary: FilledButton.icon(
              onPressed: ocupado
                  ? null
                  : () => mostrandoAulas ? editarAula() : editarUsuario(),
              icon: const Icon(Icons.add),
              label: Text(mostrandoAulas ? 'Crear aula' : 'Crear usuario'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectorDeVista() => Wrap(
    spacing: 12,
    runSpacing: 12,
    alignment: WrapAlignment.center,
    children: [
      ChoiceChip(
        label: const Text('Usuarios'),
        selected: !mostrandoAulas,
        onSelected: (_) => setState(() => mostrandoAulas = false),
      ),
      ChoiceChip(
        label: const Text('Aulas'),
        selected: mostrandoAulas,
        onSelected: (_) => setState(() => mostrandoAulas = true),
      ),
    ],
  );

  Widget _buscador() => TextField(
    decoration: InputDecoration(
      labelText: mostrandoAulas ? 'Buscar aula' : 'Buscar por nombre o usuario',
      prefixIcon: const Icon(Icons.search),
    ),
    onChanged: (valor) => setState(() => busqueda = valor.toLowerCase()),
  );

  /// Desplegable de aulas: enseña solo las cuentas de esa clase.
  Widget _filtroDeAula() => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: LoadPanel<List<Classroom>>(
      key: ValueKey('aulas-filtro/${AppScope.of(context).classroomVersion}'),
      load: AppScope.of(context).repository.classes,
      builder: (aulas) => DropdownButtonFormField<String?>(
        initialValue: aulaFiltrada,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Filtrar por aula',
          prefixIcon: Icon(Icons.school_outlined),
        ),
        items: [
          const DropdownMenuItem<String?>(child: Text('Todas las aulas')),
          for (final aula in aulas)
            DropdownMenuItem<String?>(value: aula.name, child: Text(aula.name)),
        ],
        onChanged: ocupado ? null : filtrarPorAula,
      ),
    ),
  );

  Widget _filtroDeRoles() => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        ChoiceChip(
          label: const Text('Todos los roles'),
          selected: rolFiltrado == null,
          onSelected: (_) => setState(() => rolFiltrado = null),
        ),
        for (final rol in UserRole.values)
          ChoiceChip(
            label: Text(rol.plural),
            selected: rolFiltrado == rol,
            onSelected: (_) => setState(() => rolFiltrado = rol),
          ),
      ],
    ),
  );

  Widget _listaDeAulas(AppState state) => LoadPanel<List<Classroom>>(
    key: ValueKey('aulas/$revision/${state.classroomVersion}'),
    load: state.repository.classes,
    builder: (aulas) => PagedItems<Classroom>(
      items: aulas
          .where((aula) => aula.name.toLowerCase().contains(busqueda))
          .toList(),
      empty: 'No hay aulas que coincidan con la búsqueda.',
      builder: _fichaDeAula,
    ),
  );

  Widget _listaDeUsuarios(AppState state) => LoadPanel<List<AppUser>>(
    key: ValueKey('usuarios/$revision'),
    load: state.repository.users,
    builder: (usuarios) => PagedItems<AppUser>(
      items: usuarios.where(_coincide).toList(),
      empty: aulaFiltrada == null
          ? 'No hay usuarios que coincidan con la búsqueda.'
          : 'No hay cuentas de $aulaFiltrada que coincidan con la búsqueda.',
      builder: _fichaDeUsuario,
    ),
  );

  bool _coincide(AppUser usuario) {
    final porRol = rolFiltrado == null || rolFiltrado == usuario.role;
    final porAula =
        aulaFiltrada == null ||
        (miembrosDelAula?.contains(usuario.username) ?? false);
    final texto = '${usuario.username} ${usuario.displayName}'.toLowerCase();
    return porRol && porAula && texto.contains(busqueda);
  }

  Widget _fichaDeAula(Classroom aula) => ActionTile(
    title: aula.name,
    subtitle: 'Toca para editar el aula',
    icon: Icons.school_outlined,
    showEdge: false,
    badges: [
      const StatusBadge(
        'Aula',
        tone: BadgeTone.main,
        icon: Icons.groups_outlined,
      ),
      StatusBadge('${aula.studentCount} alumnos', icon: Icons.person_outline),
      if (aula.staffComplete)
        StatusBadge(
          '${aula.staff.length} del personal',
          icon: Icons.supervisor_account_outlined,
        ),
    ],
    onTap: ocupado ? null : () => editarAula(aula),
    trailing: IconAction(
      icon: Icons.delete_outline,
      label: 'Eliminar el aula ${aula.name}',
      onPressed: ocupado ? null : () => eliminarAula(aula),
    ),
  );

  Widget _fichaDeUsuario(AppUser usuario) {
    final esAlumno = usuario.role == UserRole.student;
    return ActionTile(
      title: usuario.displayName,
      subtitle: usuario.username,
      icon: roleIcon(usuario.role),
      showEdge: false,
      edge: esAlumno ? Paleta.terracota : Paleta.bosque,
      badges: [
        StatusBadge(
          usuario.role.label,
          tone: esAlumno ? BadgeTone.warm : BadgeTone.main,
          icon: roleIcon(usuario.role),
        ),
      ],
      leading: UserAvatar(user: usuario),
      onTap: ocupado ? null : () => editarUsuario(usuario),
      trailing: IconAction(
        icon: Icons.delete_outline,
        label: 'Eliminar a ${usuario.displayName}',
        onPressed: ocupado ? null : () => eliminarUsuario(usuario),
      ),
    );
  }
}
