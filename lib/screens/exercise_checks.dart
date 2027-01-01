import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/activity.dart';
import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../forge/lift_controller.dart';
import '../forge/session.dart';
import '../forge/weight.dart';
import '../forge/workout.dart';
import '../theme/app_theme.dart';
import 'activity_screen.dart';
import 'activity_widgets.dart';
import 'session_screen.dart';
import 'task_actions.dart';

/// The box to tick a whole exercise. The row around it takes the tap.
class DoneBox extends StatelessWidget {
  const DoneBox({super.key, required this.done, this.partly = false});

  final bool done;
  final bool partly;

  @override
  Widget build(BuildContext context) => Icon(
        done
            ? Icons.check_box
            : partly
                ? Icons.indeterminate_check_box_outlined
                : Icons.check_box_outline_blank,
        size: 30,
        color: done ? AppColors.green : AppColors.outline,
      );
}

/// An exercise with its box. A tap anywhere on it ticks or unticks it.
class ExerciseCheck extends StatelessWidget {
  const ExerciseCheck({
    super.key,
    required this.name,
    required this.text,
    required this.done,
    this.partly = false,
    required this.onTap,
    this.large = false,
  });

  final String name;
  final String text;
  final bool done;
  final bool partly;
  final VoidCallback onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Semantics(
      checked: done,
      mixed: partly && !done ? true : null,
      onTapHint: done ? 'mark as not done' : 'mark as done',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                DoneBox(done: done, partly: partly),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: large ? styles.titleLarge : styles.titleSmall,
                      ),
                      if (text.isNotEmpty)
                        Text(
                          text,
                          style: styles.bodyMedium!
                              .copyWith(color: AppColors.quietText),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The exercises of a planned workout, each with a box. Ticking one starts the
/// workout if it isn't yet, and ticking the last one offers to finish it.
class PlannedChecks extends ConsumerStatefulWidget {
  const PlannedChecks(this.planned, {super.key, this.session, this.most});

  /// Null for the workout that is started, [session].
  final PlannedWorkout? planned;
  final WorkoutSession? session;

  /// How many to show at first.
  final int? most;

  @override
  ConsumerState<PlannedChecks> createState() => _PlannedChecksState();
}

class _PlannedChecksState extends ConsumerState<PlannedChecks> {
  bool _all = false;

  Future<void> _tap(int exercise, bool ticked) async {
    final session = widget.session;
    if (session == null) {
      final open = startedWorkout(ref);
      if (open != null) {
        return showNote(
          ScaffoldMessenger.of(context),
          '"$open" is still open. Finish or stop it first.',
        );
      }
    }
    // This row is replaced once the workout is started.
    final page = Navigator.of(context).context;
    final forge = ref.read(forgeProvider.notifier);
    final saved = await saveChange(
      context,
      forge.tickExercise(
        exercise,
        ticked: ticked,
        planned: widget.planned,
        lifts: ref.read(liftBookProvider),
      ),
    );
    if (saved && ticked && page.mounted) await offerFinish(page);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final exercises =
        (session?.workout ?? widget.planned!.workout).exercises;
    final most = widget.most;
    final shown = _all || most == null || exercises.length <= most + 1
        ? exercises.length
        : most;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in exercises.take(shown).indexed)
          ExerciseCheck(
            key: ValueKey('check-$i'),
            name: e.name,
            text: session == null || session.doneOf(i) == 0
                ? e.summary
                : '${session.doneOf(i)} of ${session.setsOf(i)} sets done',
            done: session?.isDone(i) ?? false,
            partly: (session?.doneOf(i) ?? 0) > 0,
            onTap: () => _tap(i, !(session?.isDone(i) ?? false)),
          ),
        if (shown < exercises.length)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text('Show ${exercises.length - shown} more exercises'),
            ),
          ),
      ],
    );
  }
}

/// The exercises of a started workout without a plan.
class ActivityChecks extends ConsumerWidget {
  const ActivityChecks(this.session, {super.key});

  final ActivitySession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in session.exercises)
            ExerciseCheck(
              key: ValueKey('check-${e.name}'),
              name: e.name,
              text: e.done == 0 || e.isDone
                  ? ''
                  : '${e.done} of ${e.sets.length} sets done',
              done: e.isDone,
              partly: e.done > 0,
              onTap: () =>
                  tickActivityExercise(context, ref, session.activity, e),
            ),
        ],
      );
}

/// Ticks or unticks an exercise of a workout without a plan. Ticking the last
/// one offers to finish it. Returns whether it was finished.
Future<bool> tickActivityExercise(
  BuildContext context,
  WidgetRef ref,
  Activity activity,
  ExerciseSets exercise,
) async {
  final session = ref.read(activityProvider).value?.session;
  final open = startedWorkout(ref);
  if (open != null && session?.activity.id != activity.id) {
    showNote(
      ScaffoldMessenger.of(context),
      '"$open" is still open. Finish or stop it first.',
    );
    return false;
  }
  final page = Navigator.of(context).context;
  final ticked = !exercise.isDone;
  final saved = await saveChange(
    context,
    ref.read(activityProvider.notifier).tickExercise(
          activity,
          exercise.name,
          ticked: ticked,
          lifts: ref.read(liftBookProvider),
        ),
  );
  if (!saved || !ticked || !page.mounted) return false;
  final now =
      ProviderScope.containerOf(page, listen: false)
          .read(activityProvider)
          .value
          ?.session;
  return now != null && now.allDone && await finishActivity(page, now);
}

/// Offers to finish the planned workout if all of it is done. Returns whether
/// it was finished.
Future<bool> offerFinish(BuildContext page) async {
  final session =
      ProviderScope.containerOf(page, listen: false)
          .read(forgeProvider)
          .value
          ?.session;
  if (session == null || session.current != null) return false;
  final finish = await showDialog<bool>(
    context: page,
    builder: (context) => SectionTheme(Section.forge, child: AlertDialog(
      title: const Text('All exercises done!'),
      content: Text('Finish "${session.workout.name}" now?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not yet'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Finish workout'),
        ),
      ],
    )),
  );
  return finish == true && page.mounted && await finishPlanned(page, session);
}

/// "None", "kg" and "lb" side by side. Null is no weight.
class WeightPicker extends StatelessWidget {
  const WeightPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.labelAbove = false,
  });

  final WeightUnit? value;
  final ValueChanged<WeightUnit?> onChanged;

  /// For a dialog, where the label and the choices don't fit on one line.
  final bool labelAbove;

  @override
  Widget build(BuildContext context) => labelAbove
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [const Text('Weight'), const SizedBox(height: 4), _chips()],
        )
      : _chips(label: const Text('Weight'));

  Widget _chips({Widget? label}) => Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ?label,
          for (final unit in [null, ...WeightUnit.values])
            ChoiceChip(
              label: Text(unit?.name ?? 'None'),
              selected: value == unit,
              onSelected: (_) => onChanged(unit),
            ),
        ],
      );
}
