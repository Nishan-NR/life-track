import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/day_log.dart';
import '../forge/forge_controller.dart';
import '../forge/workout.dart';
import '../levels/levels_controller.dart';
import '../tasks/task.dart';
import '../tasks/task_book.dart';
import '../theme/app_theme.dart';
import 'day_screen.dart';
import 'forge_screen.dart';
import 'forge_widgets.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'session_screen.dart';
import 'task_actions.dart';
import 'task_widgets.dart';
import 'workout_editor.dart';
import 'year_calendar.dart' show yearStart;
import 'year_grid.dart';

/// One month, or every day in one grid that scrolls sideways.
///
/// The tab always opens with the month. Days with open tasks have a dot there,
/// days with a workout a bar, and past days a purple dot if something was done.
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
    ref.listen(homeTabProvider, (_, tab) {
      if (tab == HomeTab.calendar) {
        ref.read(calendarYearProvider.notifier).show(false);
      }
    });
    final year = ref.watch(calendarYearProvider);
    final today = ref.watch(todayProvider);
    final day = _selected ?? today;
    final isPast = day.isBefore(today);
    final planned = isPast ? const <Task>[] : widget.tasks.plannedFor(day);
    final doneThen = [
      if (isPast)
        for (final t in widget.tasks)
          if (t.doneOn == day) t,
    ];
    final forge = ref.watch(forgeProvider).value;
    List<PlannedWorkout> workoutsOn(Day day) =>
        forge?.plannedOn(day, today) ?? const [];
    final session = day == today ? forge?.session : null;
    final workouts = isPast ? const <PlannedWorkout>[] : workoutsOn(day);
    final log = ref.watch(dayLogsProvider)[day] ?? const DayLog();
    final rest = !isPast && (forge?.isRestOn(day, today) ?? false);

    final recorded = ref.watch(dayActivityProvider);
    final activity = recorded.hasError ? null : recorded.value;
    // At least the last 12 months, and back to the first thing that was done.
    final first = (activity ?? const {})
        .keys
        .fold(yearStart(today), (first, d) => d.isBefore(first) ? d : first);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SegmentedButton(
            segments: const [
              ButtonSegment(value: false, label: Text('Month')),
              ButtonSegment(value: true, label: Text('Year')),
            ],
            selected: {year},
            onSelectionChanged: (view) =>
                ref.read(calendarYearProvider.notifier).show(view.single),
          ),
        ),
        if (year)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ActivityCalendar(
              first: first,
              // A day further away can be chosen in the month.
              last: _later(Day(today.year + 1, 12, 31), day),
              today: today,
              selected: day,
              activity: activity ?? const {},
              onSelected: (day) => setState(() => _selected = day),
            ),
          )
        else ...[
          CalendarDatePicker(
            key: ValueKey(today),
            initialDate: day.toDateTime(),
            currentDate: today.toDateTime(),
            firstDate: first.toDateTime(),
            lastDate: lastPickableDay(today).toDateTime(),
            onDateChanged: (date) => setState(() => _selected = Day.of(date)),
            dayBuilder: (context, details) {
              final date = Day.of(details.day);
              final past = date.isBefore(today);
              final wasDone = past && (activity?.containsKey(date) ?? false);
              final hasTask = !past && widget.tasks.hasOpenOn(date);
              final hasWorkout = !past && workoutsOn(date).isNotEmpty;
              if (!wasDone && !hasTask && !hasWorkout) return details.child;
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
                            if (wasDone)
                              _Dot(
                                color == colors.onPrimary
                                    ? color
                                    : AppColors.violet,
                                key: ValueKey('done-$date'),
                              ),
                            if (hasTask)
                              _Dot(color, key: ValueKey('dot-$date')),
                            if (hasWorkout)
                              _Bar(
                                color == colors.onPrimary
                                    ? color
                                    : AppColors.red,
                                key: ValueKey('bar-$date'),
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
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ExcludeSemantics(
              child: Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  ColorKey('To-do', [_Dot(AppColors.cyan)]),
                  ColorKey('Workout', [_Bar(AppColors.red)]),
                  ColorKey('Done', [_Dot(AppColors.violet)]),
                ],
              ),
            ),
          ),
          SectionTitle(dayLabel(context, day, today)),
          // The year has this in its own line for the chosen day.
          if (isPast && activity != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                activity[day]?.summary ?? nothingRecorded,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall!
                    .copyWith(color: AppColors.violet),
              ),
            ),
        ],
        if (recorded.hasError)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              "Your saved progress couldn't be opened, so finished days can't "
              'glow. Nothing has been changed or deleted.',
              textAlign: TextAlign.center,
            ),
          ),
        if (!isPast) QuickAdd(fixedDay: day),
        if (session != null)
          ListTile(
            leading: const Icon(Icons.fitness_center, color: AppColors.red),
            title: Text(session.workout.name),
            subtitle: Text(setsLabel(session)),
            trailing: FilledButton(
              onPressed: () => openSession(context),
              child: const Text('Continue'),
            ),
          ),
        for (final w in workouts) _WorkoutRow(w, isToday: day == today),
        for (final w in log.workouts)
          ListTile(
            leading: const Icon(Icons.check_circle, color: AppColors.green),
            title: Text(w.name),
            subtitle: Text('Workout done, ${w.summary}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openDay(context, day),
          ),
        if (log.pushups > 0)
          ListTile(
            leading: Icon(
              log.pushupsDone ? Icons.check_circle : Icons.accessibility_new,
              color: log.pushupsDone ? AppColors.green : AppColors.quietText,
            ),
            title: const Text('Pushups'),
            subtitle: Text(log.pushupsLabel),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openDay(context, day),
          ),
        if (rest)
          const ListTile(
            leading: Icon(Icons.nightlight_outlined, color: AppColors.violet),
            title: Text('Rest day'),
          ),
        for (final t in doneThen)
          ListTile(
            leading: const Icon(Icons.check_circle, color: AppColors.green),
            title: Text(t.title),
          ),
        for (final t in planned) TaskTile(t, key: ValueKey(t.id)),
        if (!isPast && forge != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(
                  forge.plan.workouts.isEmpty
                      ? 'Make a workout to plan'
                      : 'Plan a workout',
                ),
                onPressed: () async {
                  if (forge.plan.workouts.isEmpty) {
                    return openWorkoutEditor(context);
                  }
                  final id = await pickWorkout(context, forge.plan.workouts);
                  if (id == null || !context.mounted) return;
                  await planWorkout(context, ref, id, day);
                },
              ),
            ),
          ),
        if (!isPast &&
            planned.isEmpty &&
            session == null &&
            workouts.isEmpty &&
            log.workouts.isEmpty &&
            log.pushups == 0 &&
            !rest)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Nothing planned.', textAlign: TextAlign.center),
          ),
      ],
    );
  }

  static Day _later(Day a, Day b) => a.isAfter(b) ? a : b;
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      );
}

class _Bar extends StatelessWidget {
  const _Bar(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: 12, height: 4, color: color);
}

class _WorkoutRow extends ConsumerWidget {
  const _WorkoutRow(this.planned, {required this.isToday});

  final PlannedWorkout planned;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnce = planned.source.once != null;
    return ListTile(
      leading: const Icon(Icons.fitness_center, color: AppColors.red),
      title: Text(planned.workout.name),
      onTap: isToday
          ? () => startWorkout(context, ref, planned)
          : () => openWorkoutEditor(context, planned.workout),
      subtitle: Text(
        '${planned.workout.size}, ${isOnce ? 'just this day' : 'from your loop'}\n'
        '${isToday ? 'Tap to start' : 'Tap to see or change it'}',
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
