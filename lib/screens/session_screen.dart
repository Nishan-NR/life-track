import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/forge_controller.dart';
import '../forge/lift_controller.dart';
import '../forge/session.dart';
import '../forge/weight.dart';
import '../levels/xp_config.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'exercise_checks.dart';
import 'forge_widgets.dart';
import 'lift_widgets.dart';
import 'neon.dart';
import 'task_actions.dart';

Future<void> openSession(BuildContext context) => Navigator.push(
      context,
      sectionRoute<void>(Section.forge, (_) => const SessionScreen()),
    );

/// Asks before a started workout is dropped.
Future<bool> confirmStop(BuildContext context, {String more = ''}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop this workout?'),
        content: Text(
          "It won't be saved in your history"
          "${xpIsOn(context) ? ' and gives no XP' : ''}.$more",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Stop workout'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
        ],
      ),
    ) ??
    false;

/// The started workout. Every tap is saved, so it can be left at any time.
class SessionScreen extends ConsumerWidget {
  const SessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(forgeProvider).value?.session;
    if (session == null) return Scaffold(appBar: AppBar(leading: const AppBackButton()));
    final controller = ref.read(forgeProvider.notifier);
    final current = session.current;
    final timer = session.timer;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(session.workout.name),
        actions: [
          PopupMenuButton<void Function()>(
            tooltip: 'More',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => _stop(context, ref),
                child: const Text('Stop without saving'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GlowBar(
                              value: session.total == 0
                                  ? 0
                                  : session.done / session.total,
                              label: 'Sets done',
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  setsLabel(session),
                                  style:
                                      Theme.of(context).textTheme.titleSmall,
                                ),
                                FilterChip(
                                  label: const Text('Short version'),
                                  tooltip: 'One set of each exercise',
                                  selected: session.short,
                                  onSelected: (on) => saveChange(
                                    context,
                                    controller.setShort(on),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (timer != null)
                        TimerCard(
                          timer,
                          key: ValueKey(timer.until),
                          onStop: controller.stopTimer,
                        ),
                      for (var i = 0; i < session.ticks.length; i++)
                        _ExerciseCard(session, i, isCurrent: i == current),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: current == null
                        ? FilledButton(
                            onPressed: () => _finish(context, ref, session),
                            child: const Text('Finish'),
                          )
                        : FilledButton.tonal(
                            onPressed: () => _finish(context, ref, session),
                            child: const Text('Finish'),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _finish(
    BuildContext context,
    WidgetRef ref,
    WorkoutSession session,
  ) async {
    if (session.done == 0) return _stop(context, ref);
    final navigator = Navigator.of(context);
    if (await finishPlanned(navigator.context, session) &&
        context.mounted) {
      navigator.pop();
    }
  }

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    final stop = await confirmStop(
      context,
      more: ' Your plan stays as it is, so you can start it again.',
    );
    if (!stop || !context.mounted) return;
    final saved =
        await saveChange(context, ref.read(forgeProvider.notifier).discard());
    if (saved && context.mounted) Navigator.pop(context);
  }
}

/// Finishes the planned workout, and then shows its new bests. Returns whether it
/// was finished. [page] must outlive the card that was tapped.
Future<bool> finishPlanned(BuildContext page, WorkoutSession session) async {
  final container = ProviderScope.containerOf(page, listen: false);
  final controller = container.read(forgeProvider.notifier);
  await saveForXp(
    page,
    controller.finish().then((f) => f?.award),
    plain: () async => 'Workout done!',
    note: (award) async => award.xp == 0
        ? 'Done! $workoutsWithXpPerDay workouts a day give XP. This still '
            'counts for your streak.'
        : 'Workout done! +${award.xp} XP',
    undo: () => controller.undoFinish(session.id),
  );
  if (container.read(forgeProvider).value?.session != null) return false;
  if (page.mounted) await showNewBests(page, session.id);
  return true;
}

class _ExerciseCard extends ConsumerWidget {
  const _ExerciseCard(this.session, this.index, {required this.isCurrent});

  final WorkoutSession session;
  final int index;
  final bool isCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercise = session.workout.exercises[index];
    final sets = session.setsOf(index);
    final done = session.isDone(index);
    final controller = ref.read(forgeProvider.notifier);
    final unit = ref.watch(liftBookProvider).unitOf(exercise.name);
    return NeonCard(
      glow: isCurrent ? context.accent : null,
      color: done ? AppColors.accentCard : AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExerciseCheck(
            name: exercise.name,
            text: exercise.summary,
            done: done,
            partly: session.doneOf(index) > 0,
            large: isCurrent,
            onTap: () => _changeThen(
              context,
              controller.tickExercise(index, ticked: !done, keepOpen: true),
            ),
          ),
          if (!exercise.timed)
            WeightPicker(
              value: session.hasWeight(index) ? unit : null,
              onChanged: (chosen) => saveChange(context, _setUnit(ref, chosen)),
            ),
          if (session.hasWeight(index)) ...[
            LiftLine(exercise.name),
            for (var j = 0; j < sets; j++)
              SetRow(
                key: ValueKey(j),
                number: j + 1,
                reps: session.typed[index][j].reps,
                weight: session.typed[index][j].weight,
                unit: unit,
                done: session.ticks[index][j] != null,
                onReps: (reps) => controller.setReps(index, j, reps),
                onWeight: (weight) => controller.setWeight(index, j, weight),
                onTick: (on) => _changeThen(
                  context,
                  controller.setTick(index, j, ticked: on),
                ),
              ),
          ] else ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var j = 0; j < sets; j++)
                FilterChip(
                  label: Text('Set ${j + 1}'),
                  selected: session.ticks[index][j] != null,
                  onSelected: (on) => _changeThen(
                    context,
                    controller.setTick(index, j, ticked: on),
                  ),
                ),
            ],
          ),
          ],
          if (isCurrent && exercise.timed) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              icon: const Icon(Icons.timer_outlined),
              label: Text('Time a set, ${exercise.amount} s'),
              onPressed: () =>
                  saveChange(context, controller.startSetTimer(index)),
            ),
          ],
        ],
      ),
    );
  }

  /// Saves a tick. If that was the last one, offers to finish.
  Future<void> _changeThen(BuildContext context, Future<void> change) async {
    final navigator = Navigator.of(context);
    if (!await saveChange(context, change) || !navigator.mounted) return;
    final now = ProviderScope.containerOf(navigator.context, listen: false)
        .read(forgeProvider)
        .value
        ?.session;
    // Not when one is unticked.
    if (now == null || now.done <= session.done) return;
    if (await offerFinish(navigator.context)) navigator.pop();
  }

  /// For this exercise everywhere, and for this workout.
  Future<void> _setUnit(WidgetRef ref, WeightUnit? unit) async {
    final exercise = session.workout.exercises[index];
    final book = ref.read(liftBookProvider);
    final forge = ref.read(forgeProvider.notifier);
    await ref.read(liftSetupProvider.notifier).setUnit(exercise.name, unit);
    await forge.setWeighted(
      index,
      unit != null,
      weight: book.lift(exercise.name)?.working ?? exercise.noteWeight,
    );
  }
}

/// Counts down a rest or a set.
class TimerCard extends ConsumerStatefulWidget {
  const TimerCard(this.timer, {super.key, required this.onStop});

  final SetTimer timer;
  final Future<void> Function() onStop;

  @override
  ConsumerState<TimerCard> createState() => _TimerCardState();
}

class _TimerCardState extends ConsumerState<TimerCard> {
  late int _left = _leftNow();
  Timer? _tick;

  // Read from the clock each time, never counted down.
  int _leftNow() => widget.timer.leftAt(ref.read(clockProvider)());

  @override
  void initState() {
    super.initState();
    if (_left == 0) return;
    _tick = Timer.periodic(const Duration(milliseconds: 250), (tick) {
      final left = _leftNow();
      if (left == _left) return;
      setState(() => _left = left);
      if (left == 0) {
        tick.cancel();
        HapticFeedback.heavyImpact();
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final SetTimer(:isRest, :seconds) = widget.timer;
    if (_left == 0) {
      return Semantics(
        liveRegion: true,
        child: NeonCard(
          padding: const EdgeInsets.all(12),
          child: ActionRow(
            icon: Icons.check_circle_outline,
            title: isRest ? 'Rest is over' : 'Time is up',
            text: isRest ? 'Ready for the next set.' : 'Tick the set when ready.',
          ),
        ),
      );
    }
    final clock = '${_left ~/ 60}:${'${_left % 60}'.padLeft(2, '0')}';
    return NeonCard(
      glow: context.accent,
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              Text(isRest ? 'Rest' : 'Go!', style: text.titleMedium),
              Text(
                clock,
                semanticsLabel: '$_left seconds left',
                style: text.displaySmall!.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextButton(
                onPressed: () => saveChange(context, widget.onStop()),
                child: Text(isRest ? 'Skip rest' : 'Stop timer'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GlowBar(value: _left / seconds, label: 'Time left', height: 8),
        ],
      ),
    );
  }
}
