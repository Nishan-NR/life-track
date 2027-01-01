import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../reminders/reminder_platform.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'dose_history_screen.dart';
import 'dose_widgets.dart';
import 'home_shell.dart';
import 'medicine_editor.dart';
import 'task_actions.dart';

Future<void> openMedicinePage(BuildContext context) => Navigator.push(
      context,
      sectionRoute<void>(Section.medicine, (_) => const MedicineScreen()),
    );

/// Everything about medicines and their reminders. The doses themselves are
/// answered in today's missions.
class MedicineScreen extends StatelessWidget {
  const MedicineScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Medicine and reminders'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: const _MedicineList(),
            ),
          ),
        ),
      );
}

class _MedicineList extends ConsumerWidget {
  const _MedicineList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medicine = ref.watch(medicineProvider);
    final data = medicine.value;
    if (medicine.hasError) {
      return LoadProblem(
        what: 'medicines',
        onRetry: () => ref.invalidate(medicineProvider),
      );
    }
    if (data == null) return const Center(child: CircularProgressIndicator());

    final health = ref.watch(reminderHealthProvider);
    final phone = health != ReminderHealth.unsupported;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const ReminderWarning(),
        if (health == ReminderHealth.ok)
          const ListTile(
            leading: Icon(
              Icons.notifications_active_outlined,
              color: AppColors.green,
            ),
            title: Text('Reminders are allowed'),
            subtitle: Text('They ring at the times you set.'),
          ),
        if (data.current.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              "No medicines yet. Once you add one, its doses show on Today.",
              textAlign: TextAlign.center,
            ),
          ),
        for (final m in data.current) _MedicineTile(m, key: ValueKey(m.id)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add medicine'),
            onPressed: () => openMedicineEditor(context),
          ),
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('History'),
          onTap: () => Navigator.push(
            context,
            sectionRoute<void>(Section.medicine, (_) => const DoseHistoryScreen()),
          ),
        ),
        if (phone)
          SwitchListTile(
            secondary: const Icon(Icons.visibility_outlined),
            title: const Text('Show names in reminders'),
            subtitle: const Text(
              'If on, medicine names may be visible on your lock screen.',
            ),
            value: data.showNames,
            onChanged: (value) => saveChange(
              context,
              ref.read(medicineProvider.notifier).setShowNames(value),
            ),
          ),
        if (phone)
          ListTile(
            enabled: health == ReminderHealth.ok,
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Send a test reminder'),
            subtitle: Text(
              health == ReminderHealth.ok
                  ? 'Comes in one minute. Close the app and wait.'
                  : 'Fix the problem at the top of this page first.',
            ),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final set = await saveChange(
                context,
                ref.read(medicineProvider.notifier).testReminder(),
              );
              if (set) showNote(messenger, 'Test reminder set.');
            },
          ),
      ],
    );
  }
}

String scheduleText(BuildContext context, MedicineDetails details) {
  final times = details.times.map((t) => t.label).join(', ');
  if (details.isEveryDay) return 'Every day at $times';
  final days = [
    for (var d = 1; d <= 7; d++)
      if (details.weekdays.contains(d)) weekdayNames[d - 1],
  ];
  return '${days.join(', ')} at $times';
}

class _MedicineTile extends ConsumerWidget {
  const _MedicineTile(this.medicine, {super.key});

  final Medicine medicine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallNow = ref.watch(zoneProvider).wall(ref.watch(nowProvider));
    final later = medicine.startsLater(wallNow);
    final current = medicine.planAt(wallNow) ?? medicine.latest;
    final details = current.details;
    final next = medicine.latest;
    final paused = next.paused;
    final controller = ref.read(medicineProvider.notifier);

    return ListTile(
      title: Text(details.name),
      subtitle: Text(
        [
          if (details.note.isNotEmpty) details.note,
          if (paused) 'Paused' else scheduleText(context, details),
          if (later && !paused)
            'From ${dayLabel(
              context,
              Day.of(next.from),
              Day.of(wallNow),
            ).toLowerCase()}: ${scheduleText(context, next.details)}',
        ].join('\n'),
      ),
      onTap: () => openMedicineEditor(context, medicine),
      trailing: PopupMenuButton<void Function()>(
        tooltip: 'More for ${details.name}',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => openMedicineEditor(context, medicine),
            child: const Text('Edit'),
          ),
          PopupMenuItem(
            value: () => saveChange(
              context,
              controller.setPaused(medicine.id, !paused),
            ),
            child: Text(paused ? 'Resume' : 'Pause'),
          ),
          PopupMenuItem(
            value: () => _delete(context, ref, details.name),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    String name,
  ) async {
    final withHistory = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: const Text(
          'Its reminders will stop. You can keep the record of past doses, or '
          "delete that too. Deleted history can't be brought back.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete with history'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Delete, keep history'),
          ),
        ],
      ),
    );
    if (withHistory == null || !context.mounted) return;
    await saveChange(
      context,
      ref
          .read(medicineProvider.notifier)
          .delete(medicine.id, withHistory: withHistory),
    );
  }
}

const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
