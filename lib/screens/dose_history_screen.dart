import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../medicine/medicine_data.dart';
import 'back.dart';
import 'dose_widgets.dart';
import 'task_actions.dart';

/// Past doses, newest day first. Tap one to correct it.
class DoseHistoryScreen extends ConsumerWidget {
  const DoseHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(medicineProvider).value ?? const MedicineData();
    final now = ref.watch(nowProvider);
    final zone = ref.watch(zoneProvider);
    final today = Day.of(zone.wall(now));
    final first = data.firstDay ?? today;
    // Tomorrow is included, in case one of its doses was answered early.
    final days = first.daysUntil(today) + 2;

    // Planned time has passed, or it was answered early.
    List<Dose> past(Day day) => [
          for (final d in data.dosesOn(day))
            if (!zone.instant(d.key.day, d.key.time).isAfter(now) ||
                data.records[d.key] != null)
              d,
        ];

    final none = [for (var i = 0; i < days; i++) ...past(today.addDays(1 - i))]
        .isEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Medicine history'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.builder(
              itemCount: none ? 1 : days + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      none
                          ? 'No doses yet. They show here once their time has '
                              'come.'
                          : 'Tap a dose to correct it.',
                    ),
                  );
                }
                final day = today.addDays(1 - i);
                final doses = past(day);
                if (doses.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
                      child: Text(
                        dayLabel(context, day, today),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final d in doses)
                      _HistoryTile(d, data.records[d.key], now, zone),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends ConsumerWidget {
  const _HistoryTile(this.dose, this.record, this.now, this.zone);

  final Dose dose;
  final DoseRecord? record;
  final DateTime now;
  final Zone zone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = doseStatus(dose.key, record, now: now, zone: zone);
    return ListTile(
      leading: Icon(doseStatusIcon(status)),
      title: Text('${dose.key.time.label}  ${dose.details.name}'),
      subtitle: Text(
        [
          if (dose.details.note.isNotEmpty) dose.details.note,
          doseStatusText(context, status, dose.key, record, zone),
        ].join('\n'),
      ),
      onTap: () => _correct(context, ref),
    );
  }

  Future<void> _correct(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(medicineProvider.notifier);
    final action = await showDialog<Future<void> Function()>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('${dose.key.time.label}  ${dose.details.name}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(
              dialog,
              () => recordLateDose(context, ref, dose.key),
            ),
            child: const Text('Taken'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(
              dialog,
              () => saveChange(
                context,
                controller.answer(dose.key, DoseAnswer.skipped),
              ),
            ),
            child: const Text('Skipped'),
          ),
          if (record != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(
                dialog,
                () => saveChange(context, controller.clear(dose.key)),
              ),
              child: const Text('Not recorded'),
            ),
        ],
      ),
    );
    if (action != null && context.mounted) await action();
  }
}
