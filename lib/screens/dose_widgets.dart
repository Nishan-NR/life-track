import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/clock_time.dart';
import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../reminders/reminder_platform.dart';
import '../theme/app_theme.dart';
import 'medicine_screen.dart';
import 'neon.dart';
import 'task_actions.dart';

class MissedDoseNote extends StatelessWidget {
  const MissedDoseNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Text(
          'Not sure what to do about a dose? Check the label, or ask a doctor '
          'or pharmacist.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
}

/// What to say about a dose, such as "Taken at 8:05 AM".
String doseStatusText(
  BuildContext context,
  DoseStatus status,
  DoseKey key,
  DoseRecord? record,
  Zone zone,
) {
  String at(DateTime wall) {
    final time = clockTimeOf(wall).label;
    final day = Day.of(wall);
    if (day == key.day) return time;
    final date =
        MaterialLocalizations.of(context).formatMediumDate(day.toDateTime());
    return '$time on $date';
  }

  return switch (status) {
    DoseStatus.upcoming => 'Later',
    DoseStatus.due => 'Due now',
    DoseStatus.snoozed => 'Snoozed until ${at(zone.wall(record!.snoozedUntil!))}',
    DoseStatus.notRecorded => 'Not recorded',
    DoseStatus.taken => 'Taken at ${at(record!.wall!)}',
    DoseStatus.skipped => 'Skipped at ${at(record!.wall!)}',
  };
}

IconData doseStatusIcon(DoseStatus status) => switch (status) {
      DoseStatus.upcoming => Icons.schedule,
      DoseStatus.due => Icons.notifications_active_outlined,
      DoseStatus.snoozed => Icons.snooze,
      DoseStatus.notRecorded => Icons.radio_button_unchecked,
      DoseStatus.taken => Icons.check_circle,
      DoseStatus.skipped => Icons.remove_circle_outline,
    };

/// Asks when an unrecorded dose was taken, since it may not have been just now.
Future<void> recordLateDose(
  BuildContext context,
  WidgetRef ref,
  DoseKey key,
) async {
  final justNow = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('When did you take it?'),
      content: Text('This dose was planned for ${key.time.label}.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Earlier'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Just now'),
        ),
      ],
    ),
  );
  if (justNow == null || !context.mounted) return;

  DateTime? at;
  if (!justNow) {
    final picked = await showTimePicker(
      context: context,
      helpText: 'Time you took it',
      initialTime: TimeOfDay(hour: key.time.hour, minute: key.time.minute),
    );
    if (picked == null || !context.mounted) return;
    at = ref
        .read(zoneProvider)
        .instant(key.day, ClockTime(picked.hour, picked.minute));
    if (at.isAfter(ref.read(clockProvider)())) {
      showNote(
        ScaffoldMessenger.of(context),
        "That time hasn't come yet, so nothing was recorded.",
      );
      return;
    }
  }
  final controller = ref.read(medicineProvider.notifier);
  await saveForXp(
    context,
    controller.answer(key, DoseAnswer.taken, at: at, onlyIfOpen: true),
    done: 'Taken',
    undo: () => controller.clear(key),
  );
}

/// One line on Today when reminders may not ring. It leads to the page that
/// explains and fixes it. Takes no space when all is well.
class ReminderAlert extends ConsumerWidget {
  const ReminderAlert({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(reminderHealthProvider);
    final text = switch (health) {
      ReminderHealth.ok => null,
      ReminderHealth.blocked => "Reminders can't ring yet",
      ReminderHealth.mayBeLate => 'Reminders may come late',
      ReminderHealth.unsupported => 'Reminders only ring on an Android phone',
      null => "Reminders couldn't be set",
    };
    if (text == null) return const SizedBox.shrink();
    final problem = health != ReminderHealth.unsupported;
    return NeonCard(
      glow: problem ? AppColors.cyan : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: () => openMedicinePage(context),
      tapHint: 'open Medicine and reminders',
      child: Row(
        children: [
          Icon(
            problem ? Icons.notifications_off_outlined : Icons.info_outline,
            color: problem ? AppColors.cyan : AppColors.quietText,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleSmall),
          ),
          if (problem) ...[
            const SizedBox(width: 8),
            const Pill('Fix', color: AppColors.cyan),
          ],
          const Icon(Icons.chevron_right, color: AppColors.quietText),
        ],
      ),
    );
  }
}

/// Explains why reminders may not ring, with a button to fix it. Takes no
/// space when all is well.
class ReminderWarning extends ConsumerWidget {
  const ReminderWarning({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(reminderHealthProvider);
    final (text, button) = switch (health) {
      ReminderHealth.ok => (null, null),
      ReminderHealth.blocked => (
          "Reminders can't ring yet. Life_Track needs your permission to show "
              'notifications, and uses them only for the times you set.',
          'Allow reminders',
        ),
      ReminderHealth.mayBeLate => (
          'Reminders may come late. To ring on time, Life_Track needs the '
              '"Alarms & reminders" permission.',
          'Allow exact times',
        ),
      ReminderHealth.unsupported => (
          'Reminders only ring on an Android phone, not on this device. What '
              "you enter here stays here and isn't copied to your phone.",
          null,
        ),
      null => (
          "Reminders couldn't be set. Your medicines are saved, but don't rely "
              'on being reminded.',
          'Try again',
        ),
    };
    if (text == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final controller = ref.read(medicineProvider.notifier);

    return Card.filled(
      color: colors.secondaryContainer,
      // A bright edge makes a real problem stand out from a plain notice.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: health == ReminderHealth.unsupported
            ? BorderSide.none
            : BorderSide(color: colors.primary, width: 2),
      ),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  health == ReminderHealth.unsupported
                      ? Icons.info_outline
                      : Icons.notifications_off_outlined,
                  color: health == ReminderHealth.unsupported
                      ? colors.onSecondaryContainer
                      : colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            if (button != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => saveChange(
                  context,
                  health == null
                      ? controller.refresh()
                      : controller.askPermission(),
                ),
                child: Text(button),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
