import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart';
import '../levels/xp_repository.dart';
import '../tasks/task.dart';
import '../tasks/tasks_controller.dart';

/// The last date that can be picked.
Day lastPickableDay(Day today) => Day(today.year + 50, 12, 31);

String dayLabel(BuildContext context, Day day, Day today) {
  if (day == today) return 'Today';
  if (day == today.addDays(1)) return 'Tomorrow';
  final format = MaterialLocalizations.of(context);
  final date = day.toDateTime();
  return day.year == today.year
      ? format.formatMediumDate(date)
      : '${format.formatMediumDate(date)}, ${day.year}';
}

/// Asks for a date from today onwards.
Future<Day?> pickDay(BuildContext context, WidgetRef ref, {Day? initial}) async {
  final today = ref.read(todayProvider);
  final start = initial == null || initial.isBefore(today) ? today : initial;
  final picked = await showDatePicker(
    context: context,
    initialDate: start.toDateTime(),
    currentDate: today.toDateTime(),
    firstDate: today.toDateTime(),
    lastDate: lastPickableDay(today).toDateTime(),
  );
  return picked == null ? null : Day.of(picked);
}

/// Runs a change, and tells the user if it could not be saved.
Future<bool> saveChange(BuildContext context, Future<void> change) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await change;
    return true;
  } catch (e, stack) {
    debugPrint('Saving failed: $e\n$stack');
    showNote(messenger, "That couldn't be saved. Please try again.");
    return false;
  }
}

/// Like [saveChange], for finishing something that may give XP. Says how much
/// it gave.
Future<void> saveForXp(
  BuildContext context,
  Future<XpAward?> change, {
  Future<String> Function(XpAward award)? note,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await saveChange(context, change)) return;
  final award = await change;
  // Also takes away an old "+10 XP" when something is unticked.
  if (award == null) return messenger.hideCurrentSnackBar();
  final short = '+${award.xp} XP';
  final text = note == null ? short : await note(award);
  showNote(
    messenger,
    text,
    duration: Duration(seconds: text == short ? 2 : 5),
  );
}

/// Ticks or unticks a task.
Future<void> toggleTask(BuildContext context, WidgetRef ref, Task task) {
  final xp = ref.read(xpRepositoryProvider);
  return saveForXp(
    context,
    ref.read(tasksProvider.notifier).toggleDone(task.id),
    note: (award) async {
      if (award.xp == 0) {
        return "Done! You already have today's $dailyTaskXpLimit task XP. "
            'This still counts for your streak.';
      }
      final ledger = await xp.loadReadable();
      return ledger.taskXpOn(award.day) < dailyTaskXpLimit
          ? '+${award.xp} XP'
          : "+${award.xp} XP. That's all $dailyTaskXpLimit task XP for today. "
              'Great work!';
    },
  );
}

void showNote(
  ScaffoldMessengerState messenger,
  String text, {
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        duration: duration,
        persist: false,
      ),
    );
}

Future<void> dropTask(BuildContext context, WidgetRef ref, Task task) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(tasksProvider.notifier);
  if (!await saveChange(context, controller.drop(task.id))) return;
  showNote(
    messenger,
    'Dropped "${task.title}"',
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () async {
        try {
          await controller.restore(task);
        } catch (e) {
          debugPrint('Undo failed: $e');
          showNote(messenger, "That couldn't be undone.");
        }
      },
    ),
  );
}

Future<void> editTask(BuildContext context, WidgetRef ref, Task task) async {
  final result = await showDialog<_EditResult>(
    context: context,
    builder: (_) => _EditDialog(task),
  );
  if (result == null || !context.mounted) return;
  if (result.drop) return dropTask(context, ref, task);
  await saveChange(
    context,
    ref
        .read(tasksProvider.notifier)
        .edit(
          task.id,
          title: result.title,
          day: result.day,
          difficulty: result.difficulty,
        ),
  );
}

typedef _EditResult = ({
  bool drop,
  String title,
  Day day,
  Difficulty difficulty,
});

/// Shows the difficulty, and opens a short list to change it.
class DifficultyChip extends StatelessWidget {
  const DifficultyChip({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final Difficulty value;
  final ValueChanged<Difficulty> onChanged;

  @override
  Widget build(BuildContext context) => MenuAnchor(
        menuChildren: [
          for (final d in Difficulty.values)
            MenuItemButton(
              leadingIcon: Icon(
                d == value
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              onPressed: () => onChanged(d),
              child: Text('${d.label}, ${taskXp[d]} XP'),
            ),
        ],
        builder: (context, menu, _) => ActionChip(
          avatar: const Icon(Icons.bar_chart),
          label: Text(value.label),
          tooltip: 'Choose how hard it is',
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      );
}

class _EditDialog extends ConsumerStatefulWidget {
  const _EditDialog(this.task);

  final Task task;

  @override
  ConsumerState<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends ConsumerState<_EditDialog> {
  late final _title = TextEditingController(text: widget.task.title);
  late Day _day = widget.task.day;
  late Difficulty _difficulty = widget.task.difficulty;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _close({bool drop = false}) {
    if (!drop && _title.text.trim().isEmpty) return;
    Navigator.pop(context, (
      drop: drop,
      title: _title.text,
      day: _day,
      difficulty: _difficulty,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit task'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Task'),
              onSubmitted: (_) => _close(),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: Text(dayLabel(context, _day, ref.watch(todayProvider))),
              onPressed: () async {
                final day = await pickDay(context, ref, initial: _day);
                if (day != null && mounted) setState(() => _day = day);
              },
            ),
            const SizedBox(height: 8),
            DifficultyChip(
              value: _difficulty,
              onChanged: (d) => setState(() => _difficulty = d),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _close(drop: true),
            child: const Text('Drop'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _close, child: const Text('Save')),
        ],
      );
}
