import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../medicine/medicine_controller.dart';
import '../tasks/task.dart';
import '../tasks/tasks_controller.dart';
import '../today/today_plan.dart';
import '../theme/app_theme.dart';
import 'dashboard_cards.dart';
import 'dose_widgets.dart';
import 'home_shell.dart' show openProfile;
import 'missions.dart';
import 'neon.dart';
import 'quests.dart';
import 'task_actions.dart';
import 'task_widgets.dart';

/// The dashboard.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earlier = ref.watch(todayPlanProvider).earlier;
    final hasMedicine =
        ref.watch(medicineProvider).value?.current.isNotEmpty ?? false;
    return Column(
      children: [
        // Always in reach, wherever the page is scrolled to.
        if (ref.watch(tasksProvider).hasValue) const QuickAdd(forToday: true),
        Expanded(
          child: ListView(
            // Room for the Add button.
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              if (hasMedicine)
                const SectionTheme(Section.medicine, child: ReminderAlert()),
              const PlayerCard(),
              const TodaySection(),
              const DailyQuests(),
              if (earlier.isNotEmpty)
                _MoveOrDrop(earlier, ref.watch(todayProvider)),
              const WeekStrip(),
              const _ProfileLink(),
            ],
          ),
        ),
      ],
    );
  }
}

/// The way to the profile by name, next to the picture at the top. Medicines
/// have no button of their own here, as Nishan asked.
class _ProfileLink extends StatelessWidget {
  const _ProfileLink();

  @override
  Widget build(BuildContext context) => NeonCard(
        margin: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.person_outline, color: context.accent),
          title: const Text('Your profile'),
          subtitle: const Text('Active days, badges, medicines and history'),
          trailing:
              const Icon(Icons.chevron_right, color: AppColors.quietText),
          onTap: () => openProfile(context),
        ),
      );
}

class _MoveOrDrop extends ConsumerWidget {
  const _MoveOrDrop(this.tasks, this.today);

  final List<Task> tasks;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(tasksProvider.notifier);

    Future<void> move(Task task, Day day) => saveChange(
          context,
          controller.edit(task.id, title: task.title, day: day),
        );

    return Card.outlined(
      margin: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        title: const Text('Move or drop?'),
        subtitle: Text(
          tasks.length == 1
              ? '1 to-do from an earlier day'
              : '${tasks.length} to-dos from earlier days',
        ),
        children: [
          for (final t in tasks)
            Column(
              key: ValueKey(t.id),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TaskTile(t),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => move(t, today),
                        child: const Text('Move to today'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final day = await pickDay(context, ref);
                          if (day != null && context.mounted) {
                            await move(t, day);
                          }
                        },
                        child: const Text('Pick a date'),
                      ),
                      TextButton(
                        onPressed: () => dropTask(context, ref, t),
                        child: const Text('Drop'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
