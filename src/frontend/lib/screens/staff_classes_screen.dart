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
import 'class_students_screen.dart';
import 'staff_students_screen.dart';

/// Inicio del personal del centro: sus aulas y el acceso a sus alumnos.
class StaffClassesScreen extends StatefulWidget {
  const StaffClassesScreen({super.key});

  @override
  State<StaffClassesScreen> createState() => _StaffClassesScreenState();
}

class _StaffClassesScreenState extends State<StaffClassesScreen> {
  String busqueda = '';
  int revision = 0;

  List<Classroom> _filtrar(List<Classroom> aulas) => aulas
      .where((aula) => aula.name.toLowerCase().contains(busqueda))
      .toList();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageShell(
      showBackButton: false,
      title: 'Mis aulas',
      subtitle: 'Personal del centro · ${state.user!.displayName}',
      child: Column(
        children: [
          FilledButton.icon(
            onPressed: () => openPage(context, const StaffStudentsScreen()),
            icon: const Icon(Icons.groups_2_outlined),
            label: const Text('Ver todos mis alumnos'),
          ),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar un aula',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (valor) =>
                setState(() => busqueda = valor.toLowerCase()),
          ),
          const SizedBox(height: 16),
          LoadPanel<List<Classroom>>(
            key: ValueKey('$revision/${state.classroomVersion}'),
            load: state.repository.classes,
            builder: (aulas) => PagedItems<Classroom>(
              pageSize: 2,
              items: _filtrar(aulas),
              empty: 'No hay aulas asignadas que coincidan con la búsqueda.',
              builder: _ficha,
            ),
          ),
        ],
      ),
    );
  }

  Widget _ficha(Classroom aula) => ActionTile(
    title: aula.name,
    subtitle: 'Alumnos y tareas del aula',
    icon: Icons.school_outlined,
    showEdge: false,
    badges: [
      const StatusBadge(
        'Aula',
        tone: BadgeTone.main,
        icon: Icons.groups_outlined,
      ),
      StatusBadge('${aula.studentCount} alumnos', icon: Icons.person_outline),
    ],
    onTap: () async {
      await openPage(context, ClassStudentsScreen(className: aula.name));
      if (mounted) setState(() => revision++);
    },
  );
}
