import 'dart:async';
import 'package:flutter/material.dart';
import '../../state/app_state.dart';

/// Mantiene los avisos activos también al abrir pasos, ajustes u otro día.
class TaskReminderHost extends StatefulWidget {
  const TaskReminderHost({super.key, required this.state, required this.child});
  final AppState state;
  final Widget child;
  @override
  State<TaskReminderHost> createState() => _TaskReminderHostState();
}

class _TaskReminderHostState extends State<TaskReminderHost>
    with WidgetsBindingObserver {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleMicrotask(widget.state.checkTaskReminders);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      widget.state.checkTaskReminders();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.state.checkTaskReminders();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
