import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/activity_controller.dart';
import '../forge/day_log.dart';
import '../forge/forge_controller.dart';
import '../forge/lift_controller.dart';
import '../forge/pushup_controller.dart';
import '../forge/session.dart';
import '../forge/workout.dart';
import '../levels/levels_controller.dart';
import '../theme/app_theme.dart';
import 'day_screen.dart';
import 'activity_widgets.dart';
import 'exercise_checks.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'pushup_widgets.dart';
import 'session_screen.dart';
import 'task_actions.dart';

String? startedPlannedWorkout(WidgetRef ref) =>
    ref.read(forgeProvider).value?.session?.workout.name;

/// Starts a workout and opens it. If another one is started, says so.
Future<void> startWorkout(
  BuildContext context,
  WidgetRef ref,
  PlannedWorkout planned, {
  bool short = false,
}) async {
  final open = startedWorkout(ref);
  if (open != null) {
    return showNote(
      ScaffoldMessenger.of(context),
      '"$open" is still open. Finish or stop it first.',
    );
  }
  final started = await saveChange(
    context,
    ref.read(forgeProvider.notifier).start(
          planned,
          short: short,
          lifts: ref.read(liftBookProvider),
        ),
  );
  if (started && context.mounted) await openSession(context);
}

/// Runs a change to the plan, with a message that offers to undo it.
Future<void> changePlan(
  BuildContext context,
  WidgetRef ref,
  Future<PlanChange> change,
  String done,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(forgeProvider.notifier);
  if (!await saveChange(context, change)) return;
  final made = await change;
  showNote(
    messenger,
    done,
    action: undoAction(messenger, () => controller.undo(made)),
  );
}

/// Asks which workout, by id.
Future<String?> pickWorkout(BuildContext context, List<Workout> workouts) =>
    showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Which workout?'),
        children: [
          for (final w in workouts)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, w.id),
              child: Text(w.name),
            ),
        ],
      ),
    );

/// An icon, two lines of text and a button, which moves below if the text is
/// large.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.iconColor,
    this.action,
  });

  final IconData icon;

  /// The accent of the section, unless given.
  final Color? iconColor;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final action = this.action;
    final below = MediaQuery.textScalerOf(context).scale(10) > 13;
    final row = Row(
      children: [
        Icon(icon, color: iconColor ?? context.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: styles.titleSmall!.copyWith(fontSize: 16)),
              Text(
                text,
                style: styles.bodyMedium!.copyWith(color: AppColors.quietText),
              ),
            ],
          ),
        ),
        if (action != null && !below) ...[const SizedBox(width: 8), action],
      ],
    );
    return action == null || !below
        ? row
        : Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [row, const SizedBox(height: 8), action],
          );
  }
}

/// The planned workout that is started, with a box for each exercise.
class OpenWorkoutCard extends StatelessWidget {
  const OpenWorkoutCard(this.session, {super.key, this.most});

  final WorkoutSession session;
  final int? most;

  @override
  Widget build(BuildContext context) => NeonCard(
        glow: context.accent,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ActionRow(
              icon: Icons.fitness_center,
              title: session.workout.name,
              text: setsLabel(session),
              action: session.current == null
                  ? FilledButton(
                      onPressed: () =>
                          finishPlanned(Navigator.of(context).context, session),
                      child: const Text('Finish'),
                    )
                  : FilledButton(
                      onPressed: () => openSession(context),
                      child: const Text('Continue'),
                    ),
            ),
            PlannedChecks(null, session: session, most: most),
          ],
        ),
      );
}

/// A workout planned for today, with a box for each exercise and a start
/// button.
class PlannedStart extends ConsumerWidget {
  const PlannedStart(this.planned, {super.key, this.most});

  final PlannedWorkout planned;
  final int? most;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            icon: Icons.fitness_center,
            title: planned.workout.name,
            text: planned.workout.size,
            action: FilledButton(
              onPressed: () => startWorkout(context, ref, planned),
              child: const Text('Start'),
            ),
          ),
          PlannedChecks(planned, most: most),
        ],
      );
}

/// The started workout, then the ones still to do today.
class WorkoutsToDo extends ConsumerWidget {
  const WorkoutsToDo({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(forgeProvider).value;
    if (data == null) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final session = data.session;
    return Column(
      children: [
        if (session != null) OpenWorkoutCard(session, most: 4),
        for (final p in data.plannedOn(today, today))
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: PlannedStart(p, most: 4),
          ),
      ],
    );
  }
}

/// Today's workouts on the dashboard, kept small.
class TodayWorkouts extends ConsumerWidget {
  const TodayWorkouts({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final activities = ref.watch(activityProvider);
    final logs = activities.value?.logs ?? const [];
    return Column(
      children: [
        if (activities.hasError)
          LoadProblem(
            what: 'finished workouts',
            onRetry: () => ref.invalidate(activityProvider),
          ),
        const OpenActivityCard(),
        const _TodayPlanned(),
        if (ref.watch(pushupProvider).hasError)
          LoadProblem(
            what: 'pushups',
            onRetry: () => ref.invalidate(pushupProvider),
          ),
        const PushupCard(),
        for (final l in logs)
          if (l.day == today)
            NeonCard(
              color: AppColors.accentCard,
              padding: const EdgeInsets.all(12),
              onTap: () => openDay(context, today),
              tapHint: 'see the workouts of today',
              child: ActionRow(
                icon: Icons.check_circle,
                iconColor: AppColors.green,
                title: l.activity.name,
                text: DoneWorkout.of(l).summary,
                action: const Icon(
                  Icons.chevron_right,
                  color: AppColors.quietText,
                ),
              ),
            ),
      ],
    );
  }
}

class _TodayPlanned extends ConsumerWidget {
  const _TodayPlanned();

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
    if (data == null) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final done = data.finishedOn(today);
    if (data.session != null || data.plannedOn(today, today).isNotEmpty) {
      return Column(
        children: [
          const WorkoutsToDo(),
          for (final h in done) FinishedCard(h),
        ],
      );
    }
    if (done.isNotEmpty) {
      return Column(children: [for (final h in done) FinishedCard(h)]);
    }
    if (data.isRestOn(today, today)) return const RestCard();
    return NeonCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => ref.read(homeTabProvider.notifier).show(HomeTab.forge),
      tapHint: 'open The Forge',
      child: Row(
        children: [
          Icon(Icons.fitness_center, color: context.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              data.plan.workouts.isEmpty
                  ? 'Plan a workout'
                  : 'No workout planned today',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.quietText),
        ],
      ),
    );
  }
}

class RestCard extends StatelessWidget {
  const RestCard({super.key});

  @override
  Widget build(BuildContext context) => NeonCard(
        padding: EdgeInsets.all(12),
        child: ActionRow(
          icon: Icons.nightlight_outlined,
          iconColor: context.accent,
          title: 'Rest day',
          text: 'Recovery is part of the work.',
        ),
      );
}

/// A workout finished today, with Undo.
class FinishedCard extends ConsumerWidget {
  const FinishedCard(this.finished, {super.key});

  final FinishedWorkout finished;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NeonCard(
        color: AppColors.accentCard,
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: ActionRow(
          icon: Icons.check_circle,
          iconColor: AppColors.green,
          title: finished.session.workout.name,
          text: !ref.watch(xpOnProvider)
              ? 'Done'
              : finished.award.xp == 0
              ? 'Done, streak only'
              : 'Done, ${finished.award.xp} XP',
          action: TextButton(
            onPressed: () => undoFinish(context, ref, finished.session.id),
            child: const Text('Undo'),
          ),
        ),
      );
}

/// Opens the workout again, as it was before Finish.
Future<void> undoFinish(BuildContext context, WidgetRef ref, String id) async {
  final open = startedWorkout(ref);
  if (open != null) {
    return showNote(
      ScaffoldMessenger.of(context),
      '"$open" is still open. Finish or stop it first.',
    );
  }
  await saveChange(context, ref.read(forgeProvider.notifier).undoFinish(id));
}

String setsLabel(WorkoutSession session) =>
    '${session.done} of ${session.total} sets done';

/// The names planned for a day, "Rest", or null if nothing is planned.
String? plannedLabel(WidgetRef ref, Day day, Day today) {
  final data = ref.watch(forgeProvider).value;
  if (data == null) return null;
  final names = [for (final p in data.plannedOn(day, today)) p.workout.name];
  if (data.isRestOn(day, today)) names.insert(0, 'Rest');
  return names.isEmpty ? null : names.join(', ');
}
