import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/nepali_date.dart';
import '../core/today.dart';
import '../forge/day_log.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'activity_widgets.dart';
import 'forge_widgets.dart';
import 'medicine_screen.dart';
import 'neon.dart';
import 'pushup_widgets.dart';

Future<void> openDay(BuildContext context, Day day) => Navigator.push(
      context,
      sectionRoute<void>(Section.forge, (_) => DayScreen(day)),
    );

/// The workouts of one day. Opens from "Last 7 days" and from the calendar on
/// the profile.
class DayScreen extends ConsumerWidget {
  const DayScreen(this.day, {super.key});

  final Day day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(dayLogsProvider)[day] ?? const DayLog();
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    final format = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Workouts of the day'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        format.formatFullDate(day.toDateTime()),
                        style: text.titleLarge,
                      ),
                      Text(nepaliDateLabel(day), style: quiet),
                    ],
                  ),
                ),
                if (log.health case final health?)
                  NeonCard(child: HealthStats(health)),
                if (log.pushups > 0)
                  NeonCard(
                    onTap: () => openPushups(context),
                    child: ActionRow(
                      icon: log.pushupsDone
                          ? Icons.check_circle
                          : Icons.accessibility_new,
                      iconColor: log.pushupsDone
                          ? AppColors.green
                          : AppColors.quietText,
                      title: 'Pushups',
                      text: log.pushupsLabel,
                    ),
                  ),
                if (log.workouts.isEmpty && log.pushups == 0)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('No workouts on this day.', style: quiet),
                  ),
                for (final w in log.workouts) _WorkoutCard(w),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutCard extends StatelessWidget {
  const _WorkoutCard(this.done);

  final DoneWorkout done;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    final started = TimeOfDay.fromDateTime(done.startedAt.toLocal());
    return MergeSemantics(
      child: NeonCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(activityIcon(done.icon), color: AppColors.green),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(done.name, style: text.titleSmall),
                  Text(done.summary, style: text.bodyLarge),
                  for (final line in done.details) Text(line, style: quiet),
                  Text(
                    [
                      'Started at ${started.format(context)}',
                      if (done.bySets && done.seconds > 0)
                        'took ${durationLabel(done.seconds)}',
                      if (done.fromHealth) 'from Health Connect',
                    ].join(', '),
                    style: quiet,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row for each of the last 7 days, today first.
class LastSevenDays extends ConsumerWidget {
  const LastSevenDays({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(dayLogsProvider);
    final today = ref.watch(todayProvider);
    final text = Theme.of(context).textTheme;
    return NeonCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          for (var i = 0; i < 7; i++)
            _row(context, text, today.addDays(-i), i, days),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    TextTheme text,
    Day day,
    int ago,
    Map<Day, DayLog> days,
  ) {
    final log = days[day] ?? const DayLog();
    final workouts = log.workouts;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    return MergeSemantics(
      key: ValueKey('day-$day'),
      child: InkWell(
        onTap: () => openDay(context, day),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  switch (ago) {
                    0 => 'Today',
                    1 => 'Yesterday',
                    _ => '${weekdayNames[day.weekday - 1]} ${day.day}',
                  },
                  style: quiet,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: workouts.isEmpty && log.pushups == 0
                    ? Text('No workout', style: quiet)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          for (final w in workouts)
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(
                                  text: w.name,
                                  style: text.titleSmall,
                                ),
                                TextSpan(
                                  text: '  ${w.summary}',
                                  style: quiet,
                                ),
                              ]),
                            ),
                          if (log.pushups > 0)
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(
                                  text: 'Pushups',
                                  style: text.titleSmall,
                                ),
                                TextSpan(
                                  text: '  ${log.pushupsLabel}',
                                  style: quiet,
                                ),
                              ]),
                            ),
                        ],
                      ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.quietText),
            ],
          ),
        ),
      ),
    );
  }
}
