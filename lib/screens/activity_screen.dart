import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/activity.dart';
import '../forge/activity_controller.dart';
import '../forge/day_log.dart';
import '../forge/health_controller.dart';
import '../levels/xp_config.dart';
import '../theme/app_theme.dart';
import 'activity_editor.dart';
import 'activity_widgets.dart';
import 'neon.dart';
import 'session_screen.dart';
import 'task_actions.dart';

/// A longer time asks to be checked, since the clock may have been forgotten.
const _longWorkout = Duration(hours: 3);

Future<void> openActivity(BuildContext context, String id) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ActivityScreen(id)),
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
    if (data == null || activity == null) return const Scaffold();
    final bySets = activity.tracking == Tracking.sets;
    return Scaffold(
      appBar: AppBar(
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
                    value: () => openActivityEditor(context, activity),
                    child: const Text('Change name or icon'),
                  ),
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
                if (session == null)
                  _Ready(activity, data)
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
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(taken?.exercisesOf(activity.id) ?? const []),
    );
    if (name == null || !mounted) return;
    await saveChange(
      context,
      ref.read(activityProvider.notifier).addExercise(activity.id, name),
    );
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
    // As of the tap, however long the question stays open.
    final seconds = session.secondsAt(ref.read(clockProvider)());
    final result = await showDialog<_Result>(
      context: context,
      builder: (_) => _FinishDialog(session, seconds),
    );
    if (result == null || !mounted) return;
    final short = session.activity.tracking == Tracking.timer &&
        result.seconds < shortestWorkoutWithXp;
    await saveForXp(
      context,
      ref
          .read(activityProvider.notifier)
          .finish(seconds: result.seconds, jumps: result.jumps)
          .then((log) => log?.award),
      note: (award) async => award.xp > 0
          ? 'Workout done! +${award.xp} XP'
          : short
              ? 'Saved! From 1 minute on, a workout also gives XP.'
              : 'Done! $workoutsWithXpPerDay workouts a day give XP. This '
                  'still counts for your streak.',
    );
    if (mounted && ref.read(activityProvider).value?.session == null) {
      Navigator.pop(context);
    }
  }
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
      glow: AppColors.cyan,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(activityIcon(activity.icon), size: 64, color: AppColors.cyan),
          if (last != null) ...[
            const SizedBox(height: 12),
            Text(
              'Last time: ${DoneWorkout.of(last).summary}',
              textAlign: TextAlign.center,
              style: text.bodyMedium!.copyWith(color: AppColors.quietText),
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
                ref.read(activityProvider.notifier).start(activity),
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
      glow: session.paused ? null : AppColors.violet,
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
    final last = data.lastReps(activity.id, name);
    return ListTile(
      title: Text(name),
      subtitle: Text(
        last.isEmpty ? 'Not done yet' : 'Last time: ${repsLabel(last)}',
      ),
      trailing: IconButton(
        tooltip: 'Take $name off the list',
        icon: const Icon(Icons.close),
        onPressed: () => _removeExercise(context, ref, activity.id, name),
      ),
    );
  }
}

Future<void> _removeExercise(
  BuildContext context,
  WidgetRef ref,
  String activityId,
  String name,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(activityProvider.notifier);
  if (!await saveChange(context, controller.removeExercise(activityId, name))) {
    return;
  }
  showNote(
    messenger,
    '"$name" is off the list. Its history stays.',
    action: undoAction(
      messenger,
      () => controller.addExercise(activityId, name),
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
    final done = sets.isNotEmpty && exercise.done == sets.length;
    final controller = ref.read(activityProvider.notifier);
    return NeonCard(
      color: done ? AppColors.accentCard : AppColors.card,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  exercise.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (exercise.done == 0)
                IconButton(
                  tooltip: 'Take ${exercise.name} off the list',
                  icon: const Icon(Icons.close),
                  onPressed: () => _removeExercise(
                    context,
                    ref,
                    session.activity.id,
                    exercise.name,
                  ),
                ),
            ],
          ),
          for (final (i, set) in sets.indexed)
            _SetRow(index, i, set, key: ValueKey(i)),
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

class _SetRow extends ConsumerStatefulWidget {
  const _SetRow(this.exercise, this.index, this.entry, {super.key});

  final int exercise;
  final int index;
  final SetEntry entry;

  @override
  ConsumerState<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<_SetRow> {
  late final _reps =
      TextEditingController(text: widget.entry.reps?.toString());

  @override
  void dispose() {
    _reps.dispose();
    super.dispose();
  }

  int? get _typed {
    final reps = int.tryParse(_reps.text) ?? 0;
    return reps > 0 ? reps : null;
  }

  Future<void> _tick() async {
    final done = widget.entry.at != null;
    if (!done && _typed == null) {
      return showNote(
        ScaffoldMessenger.of(context),
        'Type how many reps first.',
      );
    }
    FocusScope.of(context).unfocus();
    await saveChange(
      context,
      ref
          .read(activityProvider.notifier)
          .setTick(widget.exercise, widget.index, ticked: !done),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.entry.at != null;
    final number = widget.index + 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text('Set $number')),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(72).clamp(72, 110),
            child: TextField(
              controller: _reps,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              onChanged: (_) => saveChange(
                context,
                ref
                    .read(activityProvider.notifier)
                    .setReps(widget.exercise, widget.index, _typed),
              ),
              decoration: const InputDecoration(
                labelText: 'Reps',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: done ? 'Set $number is done' : 'Mark set $number as done',
            isSelected: done,
            iconSize: 32,
            icon: Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? AppColors.green : AppColors.outline,
            ),
            onPressed: _tick,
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
  const _NameDialog(this.taken);

  final List<String> taken;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();
  String? _problem;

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
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Add exercise'),
        content: TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _save(),
          decoration:
              InputDecoration(labelText: 'Exercise', errorText: _problem),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      );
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
