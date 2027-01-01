import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../tasks/repeat.dart';
import '../tasks/task.dart';
import '../tasks/tasks_controller.dart';
import 'back.dart';
import 'neon.dart';
import 'schedule_picker.dart';
import 'task_actions.dart';

/// Edits a task. For a repeating one, it asks which days to change.
Future<void> editTask(BuildContext context, WidgetRef ref, Task task) async {
  final book = ref.read(tasksProvider).value;
  final all = task.isRepeat ? book?.ruleOf(task) : null;
  // A finished day can be left over from a repeat that was stopped.
  final rule = all != null && all.covers(task.day) ? all : null;
  final result = await showDialog<_EditResult>(
    context: context,
    builder: (_) => _EditDialog(
      task,
      rule,
      daysDone: rule == null ? 0 : book!.daysDone(rule),
    ),
  );
  if (result == null || !context.mounted) return;
  final (day, until) = result.schedule;
  final controller = ref.read(tasksProvider.notifier);
  final (:drop, :later, :title, :difficulty, schedule: _) = result;

  if (drop) {
    if (!later) return dropTask(context, ref, task);
    return _stop(context, controller, task);
  }
  await saveChange(
    context,
    switch (until) {
      _ when later => controller.editLater(
          task.id,
          title: title,
          difficulty: difficulty,
          until: until!,
        ),
      final until? when rule == null => controller.repeat(
          task.id,
          title: title,
          difficulty: difficulty,
          from: day,
          until: until,
        ),
      _ => controller.edit(
          task.id,
          title: title,
          day: day,
          difficulty: difficulty,
        ),
    },
  );
}

Future<void> _stop(
  BuildContext context,
  TasksController controller,
  Task task,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final change = controller.stopRepeat(task.id);
  if (!await saveChange(context, change)) return;
  final stopped = await change;
  if (stopped == null) return;
  showNote(
    messenger,
    'Stopped "${task.title}". Finished days stay.',
    action: undoAction(messenger, () => controller.undoStop(stopped)),
  );
}

typedef _EditResult = ({
  bool drop,
  bool later,
  String title,
  Schedule schedule,
  Difficulty difficulty,
});

class _EditDialog extends ConsumerStatefulWidget {
  const _EditDialog(this.task, this.rule, {required this.daysDone});

  final Task task;

  /// Set for a day of a repeating to-do.
  final RepeatRule? rule;
  final int daysDone;

  @override
  ConsumerState<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends ConsumerState<_EditDialog> {
  late final _title = TextEditingController(text: widget.task.title);
  late Schedule _schedule = (widget.task.day, null);
  late var _until = widget.rule?.until;
  late Difficulty _difficulty = widget.task.difficulty;

  String? _problem;

  /// Whether to change later days as well.
  bool _later = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _close({bool drop = false}) {
    if (!drop && _title.text.trim().isEmpty) {
      return setState(() => _problem = 'Add a name first.');
    }
    Navigator.pop(context, (
      drop: drop,
      later: _later,
      title: _title.text,
      schedule: _later ? (widget.task.day, _until) : _schedule,
      difficulty: _difficulty,
    ));
  }

  Future<void> _pick() async {
    if (_later) {
      final until = await pickDay(
        context,
        ref,
        initial: _until,
        first: widget.task.day,
      );
      if (until != null && mounted) setState(() => _until = until);
    } else if (widget.task.isRepeat || widget.task.isDone) {
      final day = await pickDay(context, ref, initial: _schedule.$1);
      if (day != null && mounted) setState(() => _schedule = (day, null));
    } else {
      final picked = await pickSchedule(context, ref, _schedule);
      if (picked != null && mounted) setState(() => _schedule = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final rule = widget.rule;
    final days = widget.daysDone;
    return TextGuard([_title], changed: _later || _schedule != (widget.task.day, null) || _difficulty != widget.task.difficulty, child: AlertDialog(
      scrollable: true,
      title: const Text('Edit to-do'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rule != null) ...[
            Text(
              'Every day until ${dayLabel(context, rule.until, today)}.'
              '${days == 0 ? '' : ' Done on ${days == 1 ? '1 day' : '$days days'}.'}',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final later in [false, true])
                  ChoiceChip(
                    label: Text(later ? 'This and later days' : 'Only this day'),
                    selected: _later == later,
                    onSelected: (_) => setState(() => _later = later),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'To-do',
              error: _problem == null ? null : ProblemText(_problem!),
            ),
            onSubmitted: (_) => _close(),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: Icon(_later ? Icons.repeat : Icons.event_outlined),
            label: Text(
              _later
                  ? 'Until ${dayLabel(context, _until!, today)}'
                  : scheduleLabel(context, _schedule, today),
            ),
            onPressed: _pick,
          ),
          const SizedBox(height: 8),
          DifficultyPicker(
            value: _difficulty,
            onChanged: (d) => setState(() => _difficulty = d),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _close(drop: true),
          child: Text(
            rule == null
                ? 'Drop'
                : _later
                    ? 'Stop from this day'
                    : 'Drop this day',
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _close, child: const Text('Save')),
      ],
    ));
  }
}
