import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/forge_controller.dart';
import '../forge/session.dart';
import '../levels/xp_config.dart';
import '../theme/app_theme.dart';
import 'forge_widgets.dart';
import 'neon.dart';
import 'task_actions.dart';

Future<void> openSession(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const SessionScreen()),
    );

/// Asks before a started workout is dropped.
Future<bool> confirmStop(BuildContext context, {String more = ''}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop this workout?'),
        content: Text(
          "It won't be saved in your history and gives no XP.$more",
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
    if (session == null) return const Scaffold();
    final controller = ref.read(forgeProvider.notifier);
    final current = session.current;
    final timer = session.timer;
    return Scaffold(
      appBar: AppBar(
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
    final controller = ref.read(forgeProvider.notifier);
    await saveForXp(
      context,
      controller.finish().then((f) => f?.award),
      note: (award) async => award.xp == 0
          ? 'Done! $workoutsWithXpPerDay workouts a day give XP. This still '
              'counts for your streak.'
          : 'Workout done! +${award.xp} XP',
      undo: () => controller.undoFinish(session.id),
    );
    if (context.mounted && ref.read(forgeProvider).value?.session == null) {
      Navigator.pop(context);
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

class _ExerciseCard extends ConsumerWidget {
  const _ExerciseCard(this.session, this.index, {required this.isCurrent});

  final WorkoutSession session;
  final int index;
  final bool isCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final exercise = session.workout.exercises[index];
    final sets = session.setsOf(index);
    final done = !session.ticks[index].take(sets).contains(null);
    final controller = ref.read(forgeProvider.notifier);
    return NeonCard(
      glow: isCurrent ? AppColors.cyan : null,
      color: done ? AppColors.accentCard : AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                exercise.name,
                style: isCurrent ? text.titleLarge : text.titleMedium,
              ),
              if (isCurrent)
                const Pill(
                  'Now',
                  color: AppColors.cyan,
                  icon: Icons.arrow_forward,
                ),
              if (done)
                const Pill('Done', color: AppColors.green, icon: Icons.check),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            exercise.summary,
            style: text.bodyMedium!.copyWith(color: AppColors.quietText),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var j = 0; j < sets; j++)
                FilterChip(
                  label: Text('Set ${j + 1}'),
                  selected: session.ticks[index][j] != null,
                  onSelected: (on) => saveChange(
                    context,
                    controller.setTick(index, j, ticked: on),
                  ),
                ),
            ],
          ),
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
      glow: AppColors.violet,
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
