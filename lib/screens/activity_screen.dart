import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/activity.dart';
import '../forge/activity_controller.dart';
import '../forge/day_log.dart';
import '../forge/health_controller.dart';
import '../forge/lift_controller.dart';
import '../forge/lifts.dart';
import '../forge/weight.dart';
import '../levels/xp_config.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'activity_editor.dart';
import 'activity_widgets.dart';
import 'exercise_checks.dart';
import 'lift_widgets.dart';
import 'neon.dart';
import 'session_screen.dart';
import 'task_actions.dart';

/// A longer time asks to be checked, since the clock may have been forgotten.
const _longWorkout = Duration(hours: 3);

Future<void> openActivity(BuildContext context, String id) => Navigator.push(
      context,
      sectionRoute<void>(Section.forge, (_) => ActivityScreen(id)),
    );

/// One workout: a start button, or its clock and sets once it is started.
/// Every tap is saved, so it can be left at any time.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.id != Activity.walking.id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(healthProvider.notifier).sync();
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(activityProvider).value;
    final open = data?.session;
    final session = open?.activity.id == widget.id ? open : null;
    final activity = session?.activity ?? data?.setup.activity(widget.id);
    if (data == null || activity == null) return Scaffold(appBar: AppBar(leading: const AppBackButton()));
    final bySets = activity.tracking == Tracking.sets;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(activity.name),
        actions: [
          if (session != null || !activity.isDefault)
            PopupMenuButton<void Function()>(
              tooltip: 'More',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (session != null)
                  PopupMenuItem(
                    value: _stop,
                    child: const Text('Stop without saving'),
                  )
                else ...[
                  PopupMenuItem(
                    value: () => _remove(activity),
                    child: const Text('Take off the list'),
                  ),
                ],
              ],
            ),
        ],
      ),
      // Not in the body, so that messages show above it and never cover it.
      bottomNavigationBar: session == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 608),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _finish(session),
                        child: const Text('Finish'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                if (activity.id == Activity.walking.id) const StepsCard(),
                if (session == null) ...[
                  _Ready(activity, data),
                  if (!activity.isDefault)
                    Align(
                      child: TextButton.icon(
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Change name or icon'),
                        onPressed: () => openActivityEditor(context, activity),
                      ),
                    ),
                ]
                else ...[
                  _Clock(session),
                  if (session.rest case final rest?)
                    TimerCard(
                      rest,
                      key: ValueKey(rest.until),
                      onStop: ref.read(activityProvider.notifier).skipRest,
                    ),
                ],
                if (bySets) ...[
                  if (session == null)
                    for (final name in data.setup.exercisesOf(activity.id))
                      _ExerciseTile(activity, name, data)
                  else
                    for (var i = 0; i < session.exercises.length; i++)
                      _SetsCard(
                        session,
                        i,
                        key: ValueKey(
                          '${session.id} ${session.exercises[i].name}',
                        ),
                      ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Add exercise'),
                      onPressed: () => _addExercise(activity),
                    ),
                  ),
                  if (data.setup.exercisesOf(activity.id).isNotEmpty ||
                      session != null)
                    _RestPicker(activity, data.setup.restOf(activity.id)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _addExercise(Activity activity) async {
    final taken = ref.read(activityProvider).value?.setup;
    final book = ref.read(liftBookProvider);
    final result = await showDialog<(String, WeightUnit?)>(
      context: context,
      builder: (_) =>
          _NameDialog(taken?.exercisesOf(activity.id) ?? const [], book),
    );
    if (result == null || !mounted) return;
    final (name, unit) = result;
    final controller = ref.read(activityProvider.notifier);
    final lifts = ref.read(liftSetupProvider.notifier);
    await saveChange(context, () async {
      if (book.choiceOf(name) != unit) await lifts.setUnit(name, unit);
      await controller.addExercise(activity.id, name, lifts: book);
    }());
  }

  Future<void> _remove(Activity activity) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(activityProvider.notifier);
    if (!await saveChange(context, controller.removeCustom(activity.id))) {
      return;
    }
    if (mounted) Navigator.pop(context);
    showNote(
      messenger,
      '"${activity.name}" is off the list. Its history stays.',
      action: undoAction(messenger, () => controller.saveCustom(activity)),
    );
  }

  Future<void> _stop() async {
    if (!await confirmStop(context) || !mounted) return;
    await saveChange(context, ref.read(activityProvider.notifier).discard());
  }

  Future<void> _finish(ActivitySession session) async {
    if (session.activity.tracking == Tracking.sets && session.setsDone == 0) {
      return _stop();
    }
    final navigator = Navigator.of(context);
    if (await finishActivity(navigator.context, session) && mounted) {
      navigator.pop();
    }
  }
}

/// Shows what will be saved, saves it, and then shows the new bests. Returns
/// whether it was saved. [page] must outlive the card that was tapped.
Future<bool> finishActivity(BuildContext page, ActivitySession session) async {
  final container = ProviderScope.containerOf(page, listen: false);
  final controller = container.read(activityProvider.notifier);
  // As of the tap, however long the question stays open.
  final seconds = session.secondsAt(container.read(clockProvider)());
  final result = await showDialog<_Result>(
    context: page,
    builder: (_) => SectionTheme(
      Section.forge,
      child: _FinishDialog(session, seconds),
    ),
  );
  if (result == null || !page.mounted) return false;
  final short = session.activity.tracking == Tracking.timer &&
      result.seconds < shortestWorkoutWithXp;
  await saveForXp(
    page,
    controller
        .finish(
          seconds: result.seconds,
          jumps: result.jumps,
          lifts: container.read(liftBookProvider),
        )
        .then((log) => log?.award),
    plain: () async => 'Workout done!',
    note: (award) async => award.xp > 0
        ? 'Workout done! +${award.xp} XP'
        : short
            ? 'Saved! From 1 minute on, a workout also gives XP.'
            : 'Done! $workoutsWithXpPerDay workouts a day give XP. This '
                'still counts for your streak.',
    undo: () => controller.undoFinish(session),
  );
  if (container.read(activityProvider).value?.session != null) return false;
  if (page.mounted) await showNewBests(page, session.id);
  return true;
}

/// Before starting.
class _Ready extends ConsumerWidget {
  const _Ready(this.activity, this.data);

  final Activity activity;
  final ActivityData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = data.lastOf(activity.id);
    final text = Theme.of(context).textTheme;
    return NeonCard(
      glow: context.accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(activityIcon(activity.icon), size: 64, color: context.accent),
          if (last != null) ...[
            const SizedBox(height: 12),
            Text(
              'Last time: ${DoneWorkout.of(last).summary}',
              textAlign: TextAlign.center,
              style: text.bodyMedium!.copyWith(color: AppColors.quietText),
            ),
          ],
          if (activity.tracking == Tracking.sets) ...[
            const SizedBox(height: 12),
            Text(
              data.setup.exercisesOf(activity.id).isEmpty
                  ? 'Add your exercises, then tick each one when it is done.'
                  : 'Tick an exercise when it is done, or start to count sets.',
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start'),
            onPressed: () {
              final open = startedWorkout(ref);
              if (open != null) {
                return showNote(
                  ScaffoldMessenger.of(context),
                  '"$open" is still open. Finish or stop it first.',
                );
              }
              saveChange(
                context,
                ref
                    .read(activityProvider.notifier)
                    .start(activity, lifts: ref.read(liftBookProvider)),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Counts up, with pause.
class _Clock extends ConsumerStatefulWidget {
  const _Clock(this.session);

  final ActivitySession session;

  @override
  ConsumerState<_Clock> createState() => _ClockState();
}

class _ClockState extends ConsumerState<_Clock> {
  late final Timer _tick;
  late int _shown = _now();

  // Read from the phone's clock each time, never counted.
  int _now() => widget.session.secondsAt(ref.read(clockProvider)());

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_now() != _shown) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _shown = _now();
    final session = widget.session;
    final controller = ref.read(activityProvider.notifier);
    // Smaller next to sets, which are the main thing there.
    final bySets = session.activity.tracking == Tracking.sets;
    final text = Theme.of(context).textTheme;
    return NeonCard(
      glow: session.paused ? null : context.accent,
      padding: EdgeInsets.all(bySets ? 12 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              clockLabel(seconds),
              semanticsLabel: durationLabel(seconds),
              style: (bySets ? text.displaySmall! : text.displayLarge!)
                  .copyWith(
                fontWeight: FontWeight.w800,
                color: session.paused ? AppColors.quietText : AppColors.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(height: bySets ? 4 : 16),
          Center(
            child: TextButton.icon(
              icon: Icon(session.paused ? Icons.play_arrow : Icons.pause),
              label: Text(session.paused ? 'Go on' : 'Pause'),
              onPressed: () => saveChange(
                context,
                session.paused ? controller.resume() : controller.pause(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// For example "4:05" or "1:04:05".
String clockLabel(int seconds) {
  String two(int n) => '$n'.padLeft(2, '0');
  final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
  return hours == 0
      ? '$minutes:${two(seconds % 60)}'
      : '$hours:${two(minutes)}:${two(seconds % 60)}';
}

/// An exercise on the list, before starting.
class _ExerciseTile extends ConsumerWidget {
  const _ExerciseTile(this.activity, this.name, this.data);

  final Activity activity;
  final String name;
  final ActivityData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(liftBookProvider);
    final last = data.lastSets(activity.id, name);
    final today = ref.watch(todayProvider);
    final doneToday = data.logs.any(
      (l) =>
          l.activity.id == activity.id &&
          l.day == today &&
          l.exercises.any((e) => sameExercise(e.name, name)),
    );
    final unit = book.unitOf(name);
    return NeonCard(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: ExerciseCheck(
              name: name,
              text: [
                last.isEmpty
                    ? 'Tap when you have done it'
                    : '${doneToday ? 'Done today' : 'Last time'}: '
                        '${liftsLabel(last, unit)}',
                if (book.choiceOf(name) != null)
                  ?liftLabel(book.lift(name), unit),
              ].join('\n'),
              done: false,
              onTap: () =>
                  _tickHere(context, ref, activity, ExerciseSets(name, const [])),
            ),
          ),
          _ExerciseMenu(activity.id, name),
        ],
      ),
    );
  }
}

/// Ticks an exercise, and leaves the screen if that finished the workout.
Future<void> _tickHere(
  BuildContext context,
  WidgetRef ref,
  Activity activity,
  ExerciseSets exercise,
) async {
  final navigator = Navigator.of(context);
  if (await tickActivityExercise(context, ref, activity, exercise) &&
      navigator.mounted) {
    navigator.pop();
  }
}

/// What else can be done with an exercise on the list.
class _ExerciseMenu extends ConsumerWidget {
  const _ExerciseMenu(this.activityId, this.name);

  final String activityId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      PopupMenuButton<VoidCallback>(
        tooltip: 'More for $name',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => openLift(context, name),
            child: const Text('Weight, best and history'),
          ),
          PopupMenuItem(
            value: () => _removeExercise(context, ref, activityId, name),
            child: const Text('Take off the list'),
          ),
        ],
      );
}

Future<void> _removeExercise(
  BuildContext context,
  WidgetRef ref,
  String activityId,
  String name,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(activityProvider.notifier);
  final lifts = ref.read(liftBookProvider);
  if (!await saveChange(context, controller.removeExercise(activityId, name))) {
    return;
  }
  showNote(
    messenger,
    '"$name" is off the list. Its history stays.',
    action: undoAction(
      messenger,
      () => controller.addExercise(activityId, name, lifts: lifts),
    ),
  );
}

/// The sets of one exercise in a started workout.
class _SetsCard extends ConsumerWidget {
  const _SetsCard(this.session, this.index, {super.key});

  final ActivitySession session;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercise = session.exercises[index];
    final sets = exercise.sets;
    final controller = ref.read(activityProvider.notifier);
    final book = ref.watch(liftBookProvider);
    final unit = weightChoice(book, exercise);
    return NeonCard(
      color: exercise.isDone ? AppColors.accentCard : AppColors.card,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ExerciseCheck(
                  name: exercise.name,
                  text: '',
                  done: exercise.isDone,
                  partly: exercise.done > 0,
                  onTap: () =>
                      _tickHere(context, ref, session.activity, exercise),
                ),
              ),
              _ExerciseMenu(session.activity.id, exercise.name),
            ],
          ),
          WeightPicker(
            value: unit,
            onChanged: (chosen) => saveChange(
              context,
              ref
                  .read(liftSetupProvider.notifier)
                  .setUnit(exercise.name, chosen),
            ),
          ),
          if (unit != null) LiftLine(exercise.name),
          for (final (i, set) in sets.indexed)
            SetRow(
              key: ValueKey(i),
              number: i + 1,
              reps: set.reps,
              weight: set.weight,
              unit: unit,
              done: set.at != null,
              onReps: (reps) => controller.setReps(index, i, reps),
              onWeight: (weight) => controller.setWeight(index, i, weight),
              onTick: (on) =>
                  saveChange(context, controller.setTick(index, i, ticked: on)),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (sets.length < ExerciseSets.mostSets)
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add set'),
                  onPressed: () => saveChange(context, controller.addSet(index)),
                ),
              if (sets.length > 1 && sets.last.at == null)
                TextButton(
                  onPressed: () =>
                      saveChange(context, controller.removeSet(index)),
                  child: const Text('Remove last set'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RestPicker extends ConsumerWidget {
  const _RestPicker(this.activity, this.seconds);

  final Activity activity;
  final int seconds;

  static const _choices = [0, 30, 60, 90, 120, 180];

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Rest between sets'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in _choices)
                  ChoiceChip(
                    label: Text(s == 0 ? 'Off' : '$s s'),
                    selected: s == seconds,
                    onSelected: (_) => saveChange(
                      context,
                      ref
                          .read(activityProvider.notifier)
                          .setRest(activity.id, s),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.taken, this.book);

  final List<String> taken;
  final LiftBook book;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();
  String? _problem;

  /// Null until something is chosen. Then an exercise from before keeps what it
  /// had, and a new one has no weight.
  ({WeightUnit? unit})? _chosen;

  WeightUnit? get _unit =>
      _chosen == null ? widget.book.choiceOf(_name.text) : _chosen!.unit;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _problem = 'Add a name first.');
    if (widget.taken.any((n) => sameExercise(n, name))) {
      return setState(() => _problem = 'It is already on the list.');
    }
    Navigator.pop(context, (name, _unit));
  }

  @override
  Widget build(BuildContext context) => TextGuard([_name], child: AlertDialog(
        scrollable: true,
        title: const Text('Add exercise'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _problem = null),
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'Exercise',
                error: _problem == null ? null : ProblemText(_problem!),
              ),
            ),
            const SizedBox(height: 16),
            WeightPicker(
              labelAbove: true,
              value: _unit,
              onChanged: (unit) => setState(() => _chosen = (unit: unit)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      ));
}

typedef _Result = ({int seconds, int? jumps});

/// Shows what will be saved. History can't be changed later, so this is the
/// moment to correct a forgotten clock or to add the jumps.
class _FinishDialog extends StatefulWidget {
  const _FinishDialog(this.session, this.seconds);

  final ActivitySession session;
  final int seconds;

  @override
  State<_FinishDialog> createState() => _FinishDialogState();
}

class _FinishDialogState extends State<_FinishDialog> {
  late final _long = widget.seconds > _longWorkout.inSeconds;
  late final _minutes =
      TextEditingController(text: '${widget.seconds ~/ 60}');
  final _jumps = TextEditingController();

  @override
  void dispose() {
    _minutes.dispose();
    _jumps.dispose();
    super.dispose();
  }

  void _save() {
    final minutes = int.tryParse(_minutes.text);
    final jumps = int.tryParse(_jumps.text) ?? 0;
    Navigator.pop<_Result>(context, (
      // Never longer than the clock.
      seconds: _long && minutes != null && minutes * 60 < widget.seconds
          ? minutes * 60
          : widget.seconds,
      jumps: jumps > 0 ? jumps : null,
    ));
  }

  Widget _number(TextEditingController controller, String label) => TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final sets = session.setsDone;
    return AlertDialog(
      scrollable: true,
      title: Text('Finish ${session.activity.name}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (session.activity.tracking == Tracking.sets)
                sets == 1 ? '1 set' : '$sets sets',
              // Exercises can also be ticked afterwards.
              if (session.activity.tracking != Tracking.sets ||
                  widget.seconds >= 60)
                durationLabel(widget.seconds),
            ].join(', '),
          ),
          if (_long) ...[
            const SizedBox(height: 12),
            const Text('That is a long one. Is the time right?'),
            _number(_minutes, 'Minutes'),
          ],
          if (session.activity.id == Activity.jumpRope.id)
            _number(_jumps, 'How many jumps? (optional)'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep going'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save workout')),
      ],
    );
  }
}
