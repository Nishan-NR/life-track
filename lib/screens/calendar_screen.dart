import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/forge_controller.dart';
import '../forge/workout.dart';
import '../tasks/task_book.dart';
import '../theme/app_theme.dart';
import 'forge_screen.dart';
import 'forge_widgets.dart';
import 'task_actions.dart';
import 'task_widgets.dart';

/// Shows what is planned from today onwards. Days with open tasks have a dot,
/// and days with a workout have a bar.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen(this.tasks, {super.key});

  final TaskBook tasks;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  Day? _selected;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final chosen = _selected;
    final day = chosen == null || chosen.isBefore(today) ? today : chosen;
    final planned = widget.tasks.plannedFor(day);
    final forge = ref.watch(forgeProvider).value;
    List<PlannedWorkout> workoutsOn(Day day) =>
        forge?.plannedOn(day, today) ?? const [];
    final session = day == today ? forge?.session : null;
    final workouts = workoutsOn(day);
    final finished = forge?.finishedOn(day) ?? const [];
    final rest = forge?.isRestOn(day, today) ?? false;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        CalendarDatePicker(
          key: ValueKey(today),
          initialDate: day.toDateTime(),
          currentDate: today.toDateTime(),
          firstDate: today.toDateTime(),
          lastDate: lastPickableDay(today).toDateTime(),
          onDateChanged: (date) => setState(() => _selected = Day.of(date)),
          dayBuilder: (context, details) {
            final date = Day.of(details.day);
            if (date.isBefore(today)) return details.child;
            final hasTask = widget.tasks.hasOpenOn(date);
            final hasWorkout = workoutsOn(date).isNotEmpty;
            if (!hasTask && !hasWorkout) return details.child;
            final colors = Theme.of(context).colorScheme;
            final color = details.states.contains(WidgetState.selected)
                ? colors.onPrimary
                : colors.primary;
            return Stack(
              fit: StackFit.passthrough,
              children: [
                details.child,
                Positioned(
                  bottom: 2,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          if (hasTask)
                            Container(
                              key: ValueKey('dot-$date'),
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: color,
                              ),
                            ),
                          if (hasWorkout)
                            Container(
                              key: ValueKey('bar-$date'),
                              width: 12,
                              height: 4,
                              color: color,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            dayLabel(context, day, today),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        QuickAdd(fixedDay: day),
        if (session != null)
          ListTile(
            leading: const Icon(Icons.fitness_center, color: AppColors.cyan),
            title: Text(session.workout.name),
            subtitle: Text(setsLabel(session)),
          ),
        for (final w in workouts) _WorkoutRow(w),
        for (final h in finished)
          ListTile(
            leading: const Icon(Icons.check_circle, color: AppColors.green),
            title: Text(h.session.workout.name),
            subtitle: const Text('Workout done'),
          ),
        if (rest)
          const ListTile(
            leading: Icon(Icons.nightlight_outlined, color: AppColors.violet),
            title: Text('Rest day'),
          ),
        for (final t in planned) TaskTile(t, key: ValueKey(t.id)),
        if (forge != null && forge.plan.workouts.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Plan a workout'),
                onPressed: () async {
                  final id = await pickWorkout(context, forge.plan.workouts);
                  if (id == null || !context.mounted) return;
                  await planWorkout(context, ref, id, day);
                },
              ),
            ),
          ),
        if (planned.isEmpty &&
            session == null &&
            workouts.isEmpty &&
            finished.isEmpty &&
            !rest)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Nothing planned.', textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

class _WorkoutRow extends ConsumerWidget {
  const _WorkoutRow(this.planned);

  final PlannedWorkout planned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnce = planned.source.once != null;
    return ListTile(
      leading: const Icon(Icons.fitness_center, color: AppColors.cyan),
      title: Text(planned.workout.name),
      subtitle: Text(
        '${planned.workout.size}, ${isOnce ? 'just this day' : 'from your loop'}',
      ),
      trailing: isOnce
          ? IconButton(
              tooltip: 'Take off this day',
              icon: const Icon(Icons.close),
              onPressed: () => changePlan(
                context,
                ref,
                ref.read(forgeProvider.notifier).skip(planned),
                'Dropped "${planned.workout.name}"',
              ),
            )
          : null,
    );
  }
}
