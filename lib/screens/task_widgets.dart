import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../tasks/task.dart';
import '../tasks/task_rules.dart';
import '../tasks/tasks_controller.dart';
import 'task_actions.dart';

/// One-line task entry. Without a [fixedDay] it adds to today, or to a date
/// the user picks.
class QuickAdd extends ConsumerStatefulWidget {
  const QuickAdd({super.key, this.fixedDay});

  final Day? fixedDay;

  @override
  ConsumerState<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends ConsumerState<QuickAdd> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Day? _picked;
  Difficulty _difficulty = Difficulty.medium;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Day _dayFor(Day today) {
    final day = widget.fixedDay ?? _picked ?? today;
    return day.isBefore(today) ? today : day;
  }

  Future<void> _add() async {
    final title = _text.text.trim();
    if (title.isEmpty || _saving) return;
    _saving = true;
    final today = ref.read(todayProvider);
    final day = _dayFor(today);
    final saved = await saveChange(
      context,
      ref
          .read(tasksProvider.notifier)
          .add(title, day, difficulty: _difficulty),
    );
    _saving = false;
    if (!saved || !mounted) return;
    if (_text.text.trim() == title) _text.clear();
    setState(() {
      _picked = null;
      _difficulty = Difficulty.medium;
    });
    _focus.requestFocus();
    if (widget.fixedDay == null && day != today) {
      showNote(
        ScaffoldMessenger.of(context),
        'Saved for ${dayLabel(context, day, today)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final day = _dayFor(today);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            focusNode: _focus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              hintText: widget.fixedDay == null
                  ? 'Add a task'
                  : 'Add a task for this day',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Add task',
                icon: const Icon(Icons.add),
                onPressed: _add,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                if (widget.fixedDay == null)
                  ActionChip(
                    avatar: const Icon(Icons.event_outlined),
                    label: Text(dayLabel(context, day, today)),
                    tooltip: 'Choose a date',
                    onPressed: () async {
                      final picked = await pickDay(context, ref, initial: day);
                      if (picked != null && mounted) {
                        setState(() => _picked = picked);
                      }
                    },
                  ),
                DifficultyChip(
                  value: _difficulty,
                  onChanged: (d) => setState(() => _difficulty = d),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A task that is ticked off by tapping anywhere on its row.
class TaskTile extends ConsumerWidget {
  const TaskTile(this.task, {super.key});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final colors = Theme.of(context).colorScheme;
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      value: task.isDone,
      onChanged: (_) => toggleTask(context, ref, task),
      title: Text(
        task.title,
        style: task.isDone
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: colors.onSurfaceVariant,
              )
            : null,
      ),
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.day == today && !task.isDone)
            IconButton(
              tooltip: task.highlighted ? 'Remove from focus' : 'Focus on this',
              icon: Icon(task.highlighted ? Icons.star : Icons.star_border),
              color: task.highlighted ? colors.primary : null,
              onPressed: () => _toggleHighlight(context, ref),
            ),
          IconButton(
            tooltip: 'Edit task',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editTask(context, ref, task),
          ),
        ],
      ),
    );
  }

  void _toggleHighlight(BuildContext context, WidgetRef ref) {
    final tasks = ref.read(tasksProvider).value ?? const [];
    if (!task.highlighted && !tasks.canHighlightOn(task.day)) {
      showNote(
        ScaffoldMessenger.of(context),
        'You already have $maxHighlights focus tasks today.',
      );
      return;
    }
    saveChange(
      context,
      ref.read(tasksProvider.notifier).toggleHighlight(task.id),
    );
  }
}
