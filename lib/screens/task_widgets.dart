import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../tasks/task.dart';
import '../tasks/task_book.dart';
import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import 'schedule_picker.dart';
import 'task_actions.dart';
import 'task_editor.dart';

/// The field on Today, so that a button elsewhere can open the keyboard there.
final addMissionFocusProvider = Provider((ref) {
  final focus = FocusNode();
  ref.onDispose(focus.dispose);
  return focus;
});

/// One-line task entry. It adds to today, or to a date the user picks.
///
/// With a [fixedDay], it adds to that day and shows the dates below the field,
/// where they can be changed.
class QuickAdd extends ConsumerStatefulWidget {
  const QuickAdd({super.key, this.fixedDay, this.forToday = false});

  final Day? fixedDay;

  /// Whether this is the field on Today, which "Add one" jumps to.
  final bool forToday;

  @override
  ConsumerState<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends ConsumerState<QuickAdd> {
  final _text = TextEditingController();
  final _ownFocus = FocusNode();
  late final _focus =
      widget.forToday ? ref.read(addMissionFocusProvider) : _ownFocus;
  Schedule? _picked;
  Difficulty _difficulty = Difficulty.medium;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    _ownFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(QuickAdd old) {
    super.didUpdateWidget(old);
    if (old.fixedDay != widget.fixedDay) _picked = null;
  }

  Schedule _scheduleFor(Day today) {
    final (day, until) = _picked ?? (widget.fixedDay ?? today, null);
    return day.isBefore(today) ? (today, until) : (day, until);
  }

  Future<void> _add() async {
    final title = _text.text.trim();
    if (title.isEmpty) return _focus.requestFocus();
    if (_saving) return;
    _saving = true;
    final today = ref.read(todayProvider);
    final schedule = _scheduleFor(today);
    final (day, until) = schedule;
    final saved = await saveChange(
      context,
      ref
          .read(tasksProvider.notifier)
          .add(title, day, difficulty: _difficulty, until: until),
    );
    _saving = false;
    if (!saved || !mounted) return;
    if (_text.text.trim() == title) _text.clear();
    setState(() {
      _picked = null;
      _difficulty = Difficulty.medium;
    });
    _focus.requestFocus();
    if (until != null || day != (widget.fixedDay ?? today)) {
      showNote(
        ScaffoldMessenger.of(context),
        'Saved for ${scheduleLabel(context, schedule, today)}',
      );
    }
  }

  Future<void> _pickDay(Schedule schedule) async {
    final (day, until) = schedule;
    final picked = await pickDay(context, ref, initial: day);
    if (picked == null || !mounted) return;
    setState(() => _picked =
        (picked, until == null || until.isBefore(picked) ? null : until));
  }

  Future<void> _pickUntil(Schedule schedule) async {
    final (day, until) = schedule;
    final picked = await pickDay(
      context,
      ref,
      initial: until ?? day,
      first: day,
      help: 'Last day, which is included',
    );
    if (picked != null && mounted) setState(() => _picked = (day, picked));
  }

  Widget _dates(Schedule schedule, Day today) {
    final (day, until) = schedule;
    String label(Day day) => dayLabel(context, day, today);
    final color = context.accent;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        children: [
          ActionChip(
            avatar: Icon(Icons.event_outlined, color: color),
            tooltip: until == null ? 'Choose the day' : 'Choose the first day',
            label: Text(until == null ? label(day) : 'From ${label(day)}'),
            onPressed: () => _pickDay(schedule),
          ),
          if (until == null)
            ActionChip(
              avatar: Icon(Icons.repeat, color: color),
              tooltip: 'Repeat every day until a last day',
              label: const Text('Every day until…'),
              onPressed: () => _pickUntil(schedule),
            )
          else
            InputChip(
              avatar: Icon(Icons.repeat, color: color),
              tooltip: 'Choose the last day',
              label: Text('Every day until ${label(until)}'),
              deleteButtonTooltipMessage: 'Only one day',
              onPressed: () => _pickUntil(schedule),
              onDeleted: () => setState(() => _picked = (day, null)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final schedule = _scheduleFor(today);
    final showsDates = widget.fixedDay != null || _text.text.trim().isNotEmpty;
    // Shown only when it isn't the usual medium task for today.
    final details = [
      if (!showsDates && schedule != (today, null))
        'For ${scheduleLabel(context, schedule, today)}',
      if (_difficulty != Difficulty.medium) _difficulty.label,
    ].join(', ');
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
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              hintText: 'Add a to-do',
              helperText: details.isEmpty ? null : details,
              helperStyle: TextStyle(color: Theme.of(context).colorScheme.primary),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(16)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!showsDates)
                    IconButton(
                      tooltip: 'Choose a date or repeat',
                      icon: const Icon(Icons.event_outlined),
                      onPressed: () async {
                        final picked =
                            await pickSchedule(context, ref, schedule);
                        if (picked != null && mounted) {
                          setState(() => _picked = picked);
                        }
                      },
                    ),
                  DifficultyPicker(
                    iconOnly: true,
                    value: _difficulty,
                    onChanged: (d) => setState(() => _difficulty = d),
                  ),
                  IconButton(
                    tooltip: 'Add to-do',
                    icon: const Icon(Icons.add_circle),
                    color: Theme.of(context).colorScheme.primary,
                    onPressed: _add,
                  ),
                ],
              ),
            ),
          ),
          if (showsDates) _dates(schedule, today),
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
      onChanged: (_) => toggleTask(context, ref, task, done: !task.isDone),
      title: Text(
        task.title,
        style: task.isDone
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: colors.onSurfaceVariant,
              )
            : null,
      ),
      subtitle: task.isRepeat ? const RepeatLabel() : null,
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.day == today && !task.isDone)
            FocusStar(task),
          IconButton(
            tooltip: 'Edit to-do',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editTask(context, ref, task),
          ),
        ],
      ),
    );
  }

}

/// Adds a task to today's focus, or takes it out.
class FocusStar extends ConsumerWidget {
  const FocusStar(this.task, {super.key});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        tooltip: task.highlighted ? 'Remove from focus' : 'Focus on this',
        icon: Icon(task.highlighted ? Icons.star : Icons.star_border),
        color: task.highlighted ? Theme.of(context).colorScheme.primary : null,
        onPressed: () => _toggleHighlight(context, ref),
      );

  void _toggleHighlight(BuildContext context, WidgetRef ref) {
    final tasks = ref.read(tasksProvider).value ?? TaskBook([]);
    if (!task.highlighted && !tasks.canHighlightOn(task.day)) {
      showNote(
        ScaffoldMessenger.of(context),
        'You already have $maxHighlights focus to-dos today.',
      );
      return;
    }
    saveChange(
      context,
      ref.read(tasksProvider.notifier).toggleHighlight(task.id),
    );
  }
}
