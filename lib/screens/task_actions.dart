import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/levels_controller.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart';
import '../levels/xp_repository.dart';
import '../tasks/task.dart';
import '../tasks/tasks_controller.dart';
import 'neon.dart';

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

/// Asks for a date from [first] onwards, which is today unless it is later.
Future<Day?> pickDay(
  BuildContext context,
  WidgetRef ref, {
  Day? initial,
  Day? first,
  String? help,
}) async {
  final today = ref.read(todayProvider);
  final earliest = first == null || first.isBefore(today) ? today : first;
  final start =
      initial == null || initial.isBefore(earliest) ? earliest : initial;
  final picked = await showDatePicker(
    context: context,
    helpText: help,
    initialDate: start.toDateTime(),
    currentDate: today.toDateTime(),
    firstDate: earliest.toDateTime(),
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

/// Whether XP is shown.
bool xpIsOn(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(xpOnProvider);

/// Like [saveChange], for something that may give XP. Says how much it gave,
/// with a short burst of light, and offers to [undo] it. While XP is switched
/// off, it says [plain] instead, or else [done].
///
/// If it gave none, the message is [done]. Without that, any earlier message
/// goes away, such as "+10 XP" when a task is unticked.
Future<void> saveForXp(
  BuildContext context,
  Future<XpAward?> change, {
  Future<String> Function(XpAward award)? note,
  Future<String> Function()? plain,
  String? done,
  Future<void> Function()? undo,
}) async {
  final xpOn = xpIsOn(context);
  final messenger = ScaffoldMessenger.of(context);
  final burst = Burst.over(context);
  if (!await saveChange(context, change)) return;
  final award = await change;
  final action = undo == null ? null : undoAction(messenger, undo);
  if (award == null) {
    if (done == null) return messenger.hideCurrentSnackBar();
    burst.play(done);
    return showNote(messenger, done, action: action);
  }
  if (!xpOn) {
    burst.play('Done!');
    return showNote(
      messenger,
      plain == null ? done ?? 'Done!' : await plain(),
      action: action,
      duration: const Duration(seconds: 5),
    );
  }
  final short = '+${award.xp} XP';
  burst.play(award.xp == 0 ? 'Done!' : short);
  showNote(
    messenger,
    note == null ? short : await note(award),
    action: action,
    duration: const Duration(seconds: 5),
  );
}

SnackBarAction undoAction(
  ScaffoldMessengerState messenger,
  Future<void> Function() undo,
) =>
    SnackBarAction(
      label: 'Undo',
      onPressed: () async {
        try {
          await undo();
        } catch (e) {
          debugPrint('Undo failed: $e');
          showNote(messenger, "That couldn't be undone.");
        }
      },
    );

/// Ticks a task, or unticks it.
Future<void> toggleTask(
  BuildContext context,
  WidgetRef ref,
  Task task, {
  required bool done,
}) {
  final xp = ref.read(xpRepositoryProvider);
  final controller = ref.read(tasksProvider.notifier);
  final today = ref.read(todayProvider);
  bool hasRun(XpLedger? ledger) =>
      ledger?.runs.any((a) => a.day == today) ?? false;
  final hadRun = hasRun(ref.read(xpLedgerProvider).value);
  return saveForXp(
    context,
    controller.setDone(task.id, done: done),
    done: done ? 'Done!' : null,
    undo: done ? () => controller.setDone(task.id, done: false) : null,
    note: (award) async {
      final ledger = await xp.loadReadable();
      if (!hadRun && hasRun(ledger)) {
        return '+${award.xp} XP, and +$missionRunXp XP for '
            '${ledger.days!.runOn(today)} mission days in a row!';
      }
      if (award.xp == 0) {
        return "Done! You already have today's $dailyTaskXpLimit task XP. "
            'This still counts for your streak.';
      }
      return ledger.limitedXpOn(award.day) < dailyTaskXpLimit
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

/// Drops a task, or one day of a repeating to-do.
Future<void> dropTask(BuildContext context, WidgetRef ref, Task task) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(tasksProvider.notifier);
  if (!await saveChange(context, controller.drop(task.id))) return;
  showNote(
    messenger,
    'Dropped "${task.title}"',
    action: undoAction(messenger, () => controller.restore(task)),
  );
}

/// Shows the difficulty, and opens a short list to change it. It only decides
/// how much XP a to-do gives, so it is hidden while XP is switched off.
class DifficultyPicker extends ConsumerWidget {
  const DifficultyPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.iconOnly = false,
  });

  final Difficulty value;
  final ValueChanged<Difficulty> onChanged;
  final bool iconOnly;

  static const _tooltip = 'Choose how hard it is';
  static const _icon = Icon(Icons.bar_chart);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(xpOnProvider)) return const SizedBox.shrink();
    return MenuAnchor(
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
      builder: (context, menu, _) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        return iconOnly
            ? IconButton(tooltip: _tooltip, icon: _icon, onPressed: toggle)
            : ActionChip(
                avatar: _icon,
                label: Text(value.label),
                tooltip: _tooltip,
                onPressed: toggle,
              );
      },
    );
  }
}
