import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../forge/forge_data.dart';
import '../forge/lift_controller.dart';
import '../forge/session.dart';
import '../forge/weight.dart';
import '../forge/workout.dart';
import '../levels/levels_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'activity_widgets.dart';
import 'day_screen.dart';
import 'forge_widgets.dart';
import 'home_shell.dart';
import 'lift_widgets.dart';
import 'loop_editor.dart';
import 'medicine_screen.dart';
import 'neon.dart';
import 'pushup_widgets.dart';
import 'task_actions.dart';
import 'workout_editor.dart';

/// The workouts tab.
class ForgeScreen extends ConsumerWidget {
  const ForgeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forge = ref.watch(forgeProvider);
    if (forge.hasError) {
      return LoadProblem(
        what: 'workouts',
        onRetry: () => ref.invalidate(forgeProvider),
      );
    }
    final data = forge.value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final today = ref.watch(todayProvider);
    final workouts = data.plan.workouts;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const OpenActivityCard(),
        _Today(data, today),
        for (final p in data.earlier(today)) _Earlier(p),
        const SectionTitle('Every day'),
        const ForgePushups(),
        if (ref.watch(activityProvider).hasError)
          LoadProblem(
            what: 'workouts',
            onRetry: () => ref.invalidate(activityProvider),
          )
        else ...const [
          SectionTitle('Start a workout'),
          ActivityGrid(),
          SectionTitle('Last 7 days'),
          LastSevenDays(),
          HealthNotice(),
        ],
        const BestsSection(),
        if (workouts.isEmpty) ...[
          const SectionTitle('Plans and loops'),
          const NewWorkoutCard(),
        ],
        if (workouts.isNotEmpty) ...[
          const SectionTitle('Next 7 days'),
          _Week(today),
          const SectionTitle('Your loop'),
          _LoopCard(data.plan),
          SectionTitle('Your workouts', trailing: '${workouts.length}'),
          for (final w in workouts) WorkoutTile(w, key: ValueKey(w.id)),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _NewWorkoutButton(),
          ),
        ],
        if (data.history.isNotEmpty) ...[
          SectionTitle('Planned workouts done', trailing: '${data.history.length}'),
          for (final h in data.history.take(3)) HistoryTile(h),
          if (data.history.length > 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  sectionRoute<void>(Section.forge, (_) => const WorkoutHistoryScreen(),
                  ),
                ),
                child: const Text('See all'),
              ),
            ),
        ],
      ],
    );
  }
}

/// What the user's own workouts are for, and the way to make one.
class NewWorkoutCard extends StatelessWidget {
  const NewWorkoutCard({super.key});

  @override
  Widget build(BuildContext context) => NeonCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Make a workout with your own exercises, then plan it for a date '
              'or put it in a loop.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: AppColors.quietText),
            ),
            const SizedBox(height: 12),
            const _NewWorkoutButton(),
          ],
        ),
      );
}

class _NewWorkoutButton extends StatelessWidget {
  const _NewWorkoutButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('New workout'),
        onPressed: () => openWorkoutEditor(context),
      );
}

class _Today extends ConsumerWidget {
  const _Today(this.data, this.today);

  final ForgeData data;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = data.session;
    final planned = data.plannedOn(today, today);
    final done = data.finishedOn(today);
    final rest = data.isRestOn(today, today);
    if (session == null && planned.isEmpty && done.isEmpty && !rest) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Today'),
        if (session != null) OpenWorkoutCard(session),
        for (final p in planned)
          NeonCard(
            glow: session == null && p == planned.first ? context.accent : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlannedStart(p),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => changePlan(
                        context,
                        ref,
                        ref.read(forgeProvider.notifier).skip(p),
                        'Skipped "${p.workout.name}"',
                      ),
                      child: const Text('Skip this one'),
                    ),
                    TextButton(
                      onPressed: () =>
                          startWorkout(context, ref, p, short: true),
                      child: const Text('Short version'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (rest) const RestCard(),
        for (final h in done) FinishedCard(h),
      ],
    );
  }
}

/// A one-off from a day that has passed.
class _Earlier extends ConsumerWidget {
  const _Earlier(this.planned);

  final PlannedWorkout planned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final once = planned.source.once!;
    final controller = ref.read(forgeProvider.notifier);
    return NeonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            icon: Icons.event_outlined,
            iconColor: AppColors.quietText,
            title: planned.workout.name,
            text: 'Was planned for ${dayLabel(context, once.day, today)}',
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => changePlan(
                  context,
                  ref,
                  controller.skip(planned),
                  'Dropped "${planned.workout.name}"',
                ),
                child: const Text('Drop'),
              ),
              TextButton(
                onPressed: () =>
                    saveChange(context, controller.moveOnce(once.id, today)),
                child: const Text('Move to today'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Week extends ConsumerWidget {
  const _Week(this.today);

  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final loop = ref.watch(forgeProvider).value?.plan.loop;
    return NeonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 1; i <= 7; i++)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        i == 1
                            ? 'Tomorrow'
                            : '${weekdayNames[today.addDays(i).weekday - 1]} '
                                '${today.addDays(i).day}',
                        style: text.bodyMedium!
                            .copyWith(color: AppColors.quietText),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        plannedLabel(ref, today.addDays(i), today) ??
                            'Nothing planned',
                        style: text.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (loop != null && !loop.isWeekly && !loop.paused)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'If you do each one on its day. If not, the loop waits for you.',
                style: text.bodySmall!.copyWith(color: AppColors.quietText),
              ),
            ),
        ],
      ),
    );
  }
}

class _LoopCard extends ConsumerWidget {
  const _LoopCard(this.plan);

  final ForgePlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loop = plan.loop;
    final controller = ref.read(forgeProvider.notifier);
    if (loop == null) {
      return NeonCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('A loop repeats your workouts and rest days by itself.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.repeat),
              label: const Text('Make a loop'),
              onPressed: () => openLoopEditor(context, plan),
            ),
          ],
        ),
      );
    }
    final weekdays = loop.weekdays;
    return NeonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            icon: loop.paused ? Icons.pause_circle_outline : Icons.repeat,
            title: loop.paused
                ? 'Paused'
                : loop.isWeekly
                    ? 'By weekday'
                    : 'In order',
            text: weekdays == null
                ? [
                    for (final s in loop.slots)
                      plan.workout(s.workoutId)?.name ?? 'Rest',
                  ].join(', ')
                : [
                    for (final (i, name) in weekdayNames.indexed)
                      if (weekdays[i + 1] case final id?)
                        '$name ${plan.workout(id)?.name}',
                  ].join(', '),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => changePlan(
                  context,
                  ref,
                  controller.removeLoop(),
                  'Loop removed. Your workouts are still here.',
                ),
                child: const Text('Remove'),
              ),
              if (!loop.isWeekly)
                TextButton(
                  onPressed: () => changePlan(
                    context,
                    ref,
                    controller.restartLoop(),
                    'The loop starts from the top',
                  ),
                  child: const Text('Restart'),
                ),
              TextButton(
                onPressed: () => saveChange(
                  context,
                  controller.setLoopPaused(!loop.paused),
                ),
                child: Text(loop.paused ? 'Resume' : 'Pause'),
              ),
              TextButton(
                onPressed: () => openLoopEditor(context, plan),
                child: const Text('Edit loop'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class WorkoutTile extends ConsumerWidget {
  const WorkoutTile(this.workout, {super.key});

  final Workout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(forgeProvider.notifier);
    Future<void> plan() async {
      final day = await pickDay(context, ref);
      if (day == null || !context.mounted) return;
      await planWorkout(context, ref, workout.id, day);
    }

    final text = Theme.of(context).textTheme;
    final more = PopupMenuButton<void Function()>(
        tooltip: 'More for ${workout.name}',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => openWorkoutEditor(context, workout),
            child: const Text('Edit'),
          ),
          PopupMenuItem(
            value: () =>
                saveChange(context, controller.copyWorkout(workout.id)),
            child: const Text('Copy'),
          ),
          PopupMenuItem(
            value: () => changePlan(
              context,
              ref,
              controller.deleteWorkout(workout.id),
              'Deleted "${workout.name}". Your history stays.',
            ),
            child: const Text('Delete'),
          ),
        ],
      );
    return NeonCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workout.name,
                      style: text.titleSmall!.copyWith(fontSize: 16),
                    ),
                    Text(
                      [for (final e in workout.exercises) e.name].join(', '),
                      style: text.bodyMedium!
                          .copyWith(color: AppColors.quietText),
                    ),
                  ],
                ),
              ),
              more,
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                onPressed: () => startWorkout(
                  context,
                  ref,
                  PlannedWorkout(workout, const WorkoutSource.free()),
                ),
                child: const Text('Start now'),
              ),
              OutlinedButton(
                onPressed: plan,
                child: const Text('Plan for a date'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> planWorkout(
  BuildContext context,
  WidgetRef ref,
  String workoutId,
  Day day,
) =>
    changePlan(
      context,
      ref,
      ref.read(forgeProvider.notifier).planOnce(workoutId, day),
      'Planned for ${dayLabel(context, day, ref.read(todayProvider))}',
    );

class HistoryTile extends ConsumerWidget {
  const HistoryTile(this.finished, {super.key});

  final FinishedWorkout finished;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = finished.session;
    final today = ref.watch(todayProvider);
    final book = ref.watch(liftBookProvider);
    return ExpansionTile(
      key: PageStorageKey(session.id),
      shape: const Border(),
      leading: const Icon(Icons.check_circle, color: AppColors.green),
      title: Text(session.workout.name),
      subtitle: Text(
        [
          dayLabel(context, finished.day, today),
          if (session.short) 'short version',
          if (ref.watch(xpOnProvider)) '${finished.award.xp} XP',
        ].join(', '),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, e) in session.workout.exercises.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${e.name}: ${session.doneOf(i)} of ${e.sets} sets '
              '(${[
                e.summary,
                if (session.liftsOf(i) case final sets when sets.isNotEmpty)
                  'did ${liftsLabel(sets, book.unitOf(e.name))}',
                if (session.hasWeight(i) &&
                    book.recordOf(session.id, e.name) != null)
                  'new best',
              ].join(', ')})',
            ),
          ),
        if (finished.day == today)
          TextButton(
            onPressed: () => undoFinish(context, ref, session.id),
            child: const Text('Undo'),
          ),
      ],
    );
  }
}

class WorkoutHistoryScreen extends ConsumerWidget {
  const WorkoutHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(forgeProvider).value?.history ?? const [];
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Planned workouts done'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.builder(
              itemCount: history.length,
              itemBuilder: (_, i) => HistoryTile(history[i]),
            ),
          ),
        ),
      ),
    );
  }
}
