import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/task_reminder.dart';
import '../../services/task_notifications.dart';
import '../../state/app_state.dart';

/// Presentación única para todas las rutas: sistema o, si no es posible, popup.
class TaskReminderHost extends StatefulWidget {
  const TaskReminderHost({
    super.key,
    required this.state,
    required this.child,
    this.notifications,
  });

  final AppState state;
  final Widget child;
  final TaskNotificationService? notifications;

  @override
  State<TaskReminderHost> createState() => _TaskReminderHostState();
}

class _TaskReminderHostState extends State<TaskReminderHost>
    with WidgetsBindingObserver {
  late final TaskNotificationService notifications;
  late final String owner;
  Timer? timer;
  DialogRoute<void>? dialog;
  TaskReminder? current;
  bool presenting = false;
  bool queued = false;
  bool wasEnabled = false;
  Object? session;

  bool get enabled =>
      widget.state.student &&
      widget.state.access.knownKeys.contains('stud_access_notifications') &&
      widget.state.access.flag('notifications');
  Object get currentSession => (
    widget.state.sessionVersion,
    widget.state.user?.username,
    identityHashCode(widget.state.repository),
  );

  @override
  void initState() {
    super.initState();
    owner = 'session-${identityHashCode(this)}';
    notifications = widget.notifications ?? createTaskNotificationService();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(schedulePresentation);
    scheduleMicrotask(widget.state.checkTaskReminders);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      widget.state.checkTaskReminders();
    });
    schedulePresentation();
  }

  @override
  void didUpdateWidget(TaskReminderHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(schedulePresentation);
      widget.state.addListener(schedulePresentation);
    }
    schedulePresentation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.state.checkTaskReminders();
      schedulePresentation();
    }
  }

  void schedulePresentation() {
    if (!mounted || queued) return;
    queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      queued = false;
      if (mounted) unawaited(presentNext());
    });
    // También se procesa si el cambio no provoca por sí mismo un nuevo frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void closePopup() {
    final route = dialog;
    dialog = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;
      if (route.isActive && navigator != null && navigator.mounted) {
        navigator.removeRoute(route);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> clearSystem() async {
    try {
      await notifications.clear(owner);
    } on Object {
      // El sistema puede dejar de estar disponible; la sesión sigue operativa.
    }
  }

  Future<void> presentNext() async {
    final account = currentSession;
    if (session != null && session != account) {
      closePopup();
      unawaited(clearSystem());
    }
    session = account;
    if (!enabled) {
      closePopup();
      if (wasEnabled) unawaited(clearSystem());
      wasEnabled = false;
      return;
    }
    wasEnabled = true;
    final reminders = widget.state.taskReminders;
    if (dialog != null && !reminders.any((item) => item.key == current?.key)) {
      closePopup();
    }
    if (presenting || reminders.isEmpty) return;
    final reminder = reminders.first;
    final state = widget.state;
    bool active() =>
        mounted &&
        identical(state, widget.state) &&
        currentSession == account &&
        enabled &&
        state.taskReminders.any((item) => item.key == reminder.key);
    presenting = true;
    current = reminder;
    try {
      var delivered = false;
      try {
        delivered = await notifications.show(reminder, owner: owner);
      } on Object {
        // El popup conserva el aviso si falla el adaptador de la plataforma.
      }
      if (!mounted || !active()) return;
      if (!delivered) {
        final navigator = Navigator.of(context, rootNavigator: true);
        final dialogContext = navigator.overlay?.context;
        if (dialogContext == null || !dialogContext.mounted) return;
        final route = DialogRoute<void>(
          context: dialogContext,
          builder: (_) => TaskReminderDialog(reminder: reminder),
        );
        dialog = route;
        await navigator.push(route);
        if (identical(dialog, route)) dialog = null;
      }
      if (active()) state.dismissTaskReminder(reminder);
    } finally {
      presenting = false;
      current = null;
      if (mounted) schedulePresentation();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.state.removeListener(schedulePresentation);
    WidgetsBinding.instance.removeObserver(this);
    closePopup();
    unawaited(clearSystem());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class TaskReminderDialog extends StatelessWidget {
  const TaskReminderDialog({super.key, required this.reminder});
  final TaskReminder reminder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour =
        '${reminder.startsAt.hour.toString().padLeft(2, '0')}:'
        '${reminder.startsAt.minute.toString().padLeft(2, '0')}';
    return AlertDialog(
      scrollable: true,
      icon: Icon(
        Icons.notifications_active_rounded,
        size: 64,
        color: theme.colorScheme.primary,
      ),
      title: const Text('Tu tarea empieza pronto', textAlign: TextAlign.center),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              reminder.task.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            Text('A las $hour', textAlign: TextAlign.center),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ),
      ],
    );
  }
}
