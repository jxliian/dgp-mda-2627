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
import '../state/app_state.dart';
import '../ui/ui.dart';
import 'class_tasks_screen.dart';
import 'student_grid.dart';

/// Alumnos de un aula y gestión de sus matrículas (SCRUM-327 y SCRUM-328).
class ClassStudentsScreen extends StatefulWidget {
  const ClassStudentsScreen({super.key, required this.className});

  final String className;

  @override
  State<ClassStudentsScreen> createState() => _ClassStudentsScreenState();
}

class _ClassStudentsScreenState extends State<ClassStudentsScreen> {
  int revision = 0;
  bool gestionando = false;
  bool ocupado = false;
  String? aviso;
  String? error;

  Future<Classroom> _cargarAula() async {
    final state = AppScope.of(context);
    final aula = await state.repository.classDetail(widget.className);
    final usuario = state.user;
    if (usuario == null || usuario.role == UserRole.student) return aula;

    // El endpoint del aula devuelve identidad y avatar, pero no ajustes de
    // accesibilidad. Se enriquecen desde el listado autorizado de alumnos para
    // que la agenda individual aplique task_mod correctamente.
    try {
      final alumnosConAjustes = switch (usuario.role) {
        UserRole.admin => await state.repository.users(),
        UserRole.staff || UserRole.parent => await state.repository
            .linkedStudents(usuario, includeAccessibility: true),
        UserRole.student => const <AppUser>[],
      };
      final porUsuario = <String, AppUser>{
        for (final alumno in alumnosConAjustes)
          if (alumno.role == UserRole.student) alumno.username: alumno,
      };
      return Classroom(
        name: aula.name,
        students: [
          for (final alumno in aula.students)
            if (porUsuario[alumno.username] case final AppUser completo)
              completo
            else
              alumno,
        ],
        staff: aula.staff,
        staffComplete: aula.staffComplete,
        breakTime: aula.breakTime,
        studentCount: aula.studentCount,
      );
    } on Object {
      // Si falla este complemento, se conserva la vista del aula; sus datos
      // principales siguen disponibles desde classDetail.
      return aula;
    }
  }

  Future<void> _retirarAlumno(String username) async {
    setState(() {
      ocupado = true;
      error = null;
      aviso = null;
    });
    try {
      await AppScope.of(
        context,
      ).repository.enroll(widget.className, username, remove: true);
      if (mounted) {
        setState(() {
          revision++;
          aviso = 'Alumno retirado del aula.';
        });
        AppScope.of(context).classroomsChanged();
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> retirar(AppUser alumno) async {
    final confirmado = await confirmDelete(
      context,
      'Retirar alumno del aula',
      'Se retirará a ${alumno.displayName} y las tareas de esta aula. '
          'Su cuenta y sus tareas personales se conservan.',
    );
    if (!confirmado || !mounted) return;
    await _retirarAlumno(alumno.username);
  }

  @override
  Widget build(BuildContext context) => PageShell(
    title: widget.className,
    subtitle: 'Alumnos del aula',
    child: LoadPanel<Classroom>(
      key: ValueKey(revision),
      load: _cargarAula,
      builder: (aula) => Column(
        children: [
          _accionesDelAula(aula),
          const SizedBox(height: 20),
          Text(
            'Total: ${aula.studentCount} alumnos',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          StudentGrid(
            students: aula.students,
            empty: 'Todavía no hay alumnos en esta aula.',
          ),
          if (gestionando) _gestionDeMatriculas(aula),
          if (error != null) Notice(error!, error: true),
          if (aviso != null) Notice(aviso!),
        ],
      ),
    ),
  );

  /// Navegación del aula: va arriba, antes del contenido.
  Widget _accionesDelAula(Classroom aula) => Wrap(
    spacing: 20,
    runSpacing: 12,
    alignment: WrapAlignment.center,
    children: [
      FilledButton.icon(
        onPressed: () => openPage(context, ClassTasksScreen(classroom: aula)),
        icon: const Icon(Icons.groups_outlined),
        label: const Text('Tareas de toda el aula'),
      ),
      if (AppScope.of(context).repository.canEnrollStudents)
        OutlinedButton.icon(
          onPressed: () {
            setState(() => gestionando = !gestionando);
          },
          icon: const Icon(Icons.manage_accounts_outlined),
          label: Text(
            gestionando ? 'Cerrar matrículas' : 'Gestionar matrículas',
          ),
        ),
    ],
  );

  Widget _gestionDeMatriculas(Classroom aula) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionTitle(
        'Matrículas del aula',
        hint: 'Consulta o retira alumnos ya matriculados en esta clase.',
      ),
      const SizedBox(height: 20),
      const SectionTitle('Alumnos matriculados'),
      for (final alumno in aula.students)
        ListTile(
          title: Text(alumno.displayName),
          subtitle: Text(alumno.username),
          trailing: IconAction(
            icon: Icons.person_remove_outlined,
            label: 'Retirar a ${alumno.displayName} del aula',
            onPressed: ocupado ? null : () => retirar(alumno),
          ),
        ),
    ],
  );
}
