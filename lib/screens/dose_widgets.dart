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
import 'home_shell.dart';
import 'task_actions.dart';

/// Today's doses in time order. Takes no space if there are none.
class TodayDoses extends ConsumerWidget {
  const TodayDoses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medicine = ref.watch(medicineProvider);
    if (medicine.hasError) {
      return LoadProblem(
        what: 'medicines',
        onRetry: () => ref.invalidate(medicineProvider),
      );
    }
    final data = medicine.value;
    if (data == null || data.current.isEmpty && data.records.isEmpty) {
      return const SizedBox.shrink();
    }
    final now = ref.watch(nowProvider);
    final zone = ref.watch(zoneProvider);
    final doses = data.dosesForToday(now, zone);
    DoseStatus status(Dose d) =>
        doseStatus(d.key, data.records[d.key], now: now, zone: zone);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.current.isNotEmpty) const ReminderWarning(),
        if (doses.isNotEmpty)
          Card.outlined(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    'Medicine',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (final d in doses)
                  DoseTile(d, data.records[d.key], key: ValueKey('${d.key}')),
                if (doses.any((d) => status(d) == DoseStatus.notRecorded))
                  const MissedDoseNote(),
              ],
            ),
          ),
      ],
    );
  }
}

class MissedDoseNote extends StatelessWidget {
  const MissedDoseNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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

class DoseTile extends ConsumerWidget {
  const DoseTile(this.dose, this.record, {super.key});

  final Dose dose;
  final DoseRecord? record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zone = ref.watch(zoneProvider);
    final now = ref.watch(nowProvider);
    final status = doseStatus(dose.key, record, now: now, zone: zone);
    final controller = ref.read(medicineProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final taken = status == DoseStatus.taken;
    final answered = taken || status == DoseStatus.skipped;
    final yesterday = dose.key.day != Day.of(zone.wall(now));

    return Container(
      color: taken ? colors.primaryContainer : null,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${dose.key.time.label}${yesterday ? ', yesterday' : ''}  '
            '${dose.details.name}',
            style: text.titleMedium,
          ),
          if (dose.details.note.isNotEmpty) Text(dose.details.note),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                doseStatusIcon(status),
                size: 20,
                color: taken ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  doseStatusText(context, status, dose.key, record, zone),
                  style: taken ? text.titleSmall : text.bodyMedium,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              if (answered)
                TextButton(
                  onPressed: () =>
                      saveChange(context, controller.clear(dose.key)),
                  child: const Text('Undo'),
                )
              else ...[
                if (status == DoseStatus.due)
                  FilledButton(
                    onPressed: () => _taken(context, ref),
                    child: const Text('Taken'),
                  )
                else
                  FilledButton.tonal(
                    onPressed: () => status == DoseStatus.notRecorded
                        ? recordLateDose(context, ref, dose.key)
                        : _taken(context, ref),
                    child: const Text('Taken'),
                  ),
                if (status == DoseStatus.due || status == DoseStatus.snoozed)
                  TextButton(
                    onPressed: () =>
                        saveChange(context, controller.snooze(dose.key)),
                    child: const Text('Snooze'),
                  ),
                TextButton(
                  onPressed: () => saveChange(
                    context,
                    controller.answer(dose.key, DoseAnswer.skipped),
                  ),
                  child: const Text('Skip'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _taken(BuildContext context, WidgetRef ref) => saveForXp(
        context,
        ref
            .read(medicineProvider.notifier)
            .answer(dose.key, DoseAnswer.taken),
      );
}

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
  await saveForXp(
    context,
    ref
        .read(medicineProvider.notifier)
        .answer(key, DoseAnswer.taken, at: at),
  );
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
