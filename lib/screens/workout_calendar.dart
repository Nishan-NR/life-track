import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/day_log.dart';
import '../theme/app_theme.dart';
import 'day_grid.dart';
import 'day_screen.dart';
import 'year_calendar.dart';

/// How bright a day is, from 0 (no workout) to 4. Any workout is at least 1, and
/// so is a day whose pushups were reached.
int workoutLevel(DayLog? log) {
  if (log == null) return 0;
  if (log.workouts.isEmpty) return log.pushupsDone ? 1 : 0;
  return switch (log.seconds ~/ 60) {
    < 15 => 1,
    < 30 => 2,
    < 60 => 3,
    _ => 4,
  };
}

Color workoutColor(int level) => Color.lerp(
      AppColors.background,
      AppColors.green,
      const [0.0, 0.25, 0.45, 0.7, 1.0][level],
    )!;

/// The days with workouts, brighter for more minutes. It has at least the last
/// 12 months, and goes back to the first workout. Tapping a day opens it.
class WorkoutCalendar extends ConsumerWidget {
  const WorkoutCalendar({super.key});

  static const _cell = 32.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final days = ref.watch(dayLogsProvider);
    final small = Theme.of(context)
        .textTheme
        .bodySmall!
        .copyWith(color: AppColors.quietText);
    var first = yearStart(today);
    for (final MapEntry(:key, :value) in days.entries) {
      if (workoutLevel(value) > 0 && key.isBefore(first)) first = key;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayGrid(
          first: first,
          last: today,
          cell: _cell,
          dayBuilder: (day) => _day(context, day, days[day]),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text('Tap a day to see its workouts', style: small),
            ExcludeSemantics(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  Text('Less', style: small),
                  for (var level = 0; level <= 4; level++)
                    _square(level, 14, 4),
                  Text('More', style: small),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _day(BuildContext context, Day day, DayLog? log) {
    final count = log?.workouts.length ?? 0;
    final date =
        MaterialLocalizations.of(context).formatFullDate(day.toDateTime());
    return Semantics(
      key: ValueKey('workouts-$day'),
      button: true,
      label: '$date, ${switch (count) {
        0 => 'no workouts',
        1 => '1 workout',
        _ => '$count workouts',
      }}${log?.pushupsDone ?? false ? ', pushups done' : ''}',
      excludeSemantics: true,
      onTap: () => openDay(context, day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openDay(context, day),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: _square(workoutLevel(log), _cell - 4, 6),
        ),
      ),
    );
  }

  static Widget _square(int level, double size, double radius) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: workoutColor(level),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AppColors.divider),
        ),
      );
}
