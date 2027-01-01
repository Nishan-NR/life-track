import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../forge/pushup_controller.dart';
import '../levels/levels_controller.dart';
import '../levels/xp_config.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../tasks/task.dart';
import '../tasks/task_book.dart' show maxHighlights;
import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import '../today/today_plan.dart';
import 'dose_widgets.dart';
import 'forge_widgets.dart';
import 'home_shell.dart';
import 'medicine_editor.dart';
import 'medicine_screen.dart';
import 'neon.dart';
import 'pushup_widgets.dart';
import 'schedule_picker.dart';
import 'skill_steps.dart';
import 'task_actions.dart';
import 'task_editor.dart';
import 'task_widgets.dart';

/// Everything for today in three groups: to-dos with medicine, the workout, and
/// the next step of each skill.
class TodaySection extends StatelessWidget {
  const TodaySection({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
            child: Semantics(
              header: true,
              child: Text(
                'Today',
                style: Theme.of(context).textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.w800,
                      shadows: neonGlow(context.accent),
                    ),
              ),
            ),
          ),
          const Missions(),
          const SectionTheme(
            Section.forge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _GroupTitle(Icons.fitness_center, 'Workout'),
                TodayWorkouts(),
              ],
            ),
          ),
          const SectionTheme(
            Section.skills,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _GroupTitle(Icons.account_tree_outlined, 'Skill Tree'),
                SkillSteps(),
              ],
            ),
          ),
        ],
      );
}

/// The title of a group, and how much of it is done.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.icon, this.text, {this.progress});

  final IconData icon;
  final String text;
  final String? progress;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: context.accent),
                const SizedBox(width: 8),
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
            if (progress case final progress?)
              Pill(progress, color: context.accent),
          ],
        ),
      );
}

/// Today's tasks and doses, as cards that are completed with one tap.
class Missions extends ConsumerWidget {
  const Missions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(todayPlanProvider);
    final all = plan.left + plan.done;
    final loaded =
        ref.watch(tasksProvider).hasValue && ref.watch(medicineProvider).hasValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(
          Icons.check_circle_outline,
          'To-dos',
          progress: all == 0 ? null : '${plan.done} of $all done',
        ),
        if (ref.watch(xpOnProvider)) const _MissionDayLine(),
        const MissionProblems(),
        _doses(plan, plan.waiting),
        const _SafetyNote(),
        if (plan.focus.isNotEmpty) const _Label('Focus'),
        _tasks(plan, plan.focus),
        if (plan.focus.isEmpty && plan.open.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
            child: Text(
              'Tap a star to do that one first. You can pick up to '
              '$maxHighlights.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.quietText),
            ),
          ),
        if (plan.focus.isNotEmpty && plan.open.isNotEmpty)
          const _Label('Other to-dos'),
        _tasks(plan, plan.open),
        if (plan.later.isNotEmpty) const _Label('Later today'),
        _doses(plan, plan.later),
        if (plan.left == 0 && loaded) _NothingLeft(finished: all > 0),
        if (plan.done > 0) const _Label('Done'),
        _doses(plan, plan.answered),
        _tasks(plan, plan.finished),
      ],
    );
  }
}

/// One quiet line about mission days in a row. On a day with only medicine it
/// says nothing before the day counts, so that points never ask for a dose.
class _MissionDayLine extends ConsumerWidget {
  const _MissionDayLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(xpLedgerProvider).value?.days;
    if (days == null) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final plan = ref.watch(todayPlanProvider);
    final isMissionDay = days.isMissionDay(today);
    if (!isMissionDay && plan.focus.isEmpty && plan.open.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 20, 4),
      child: Row(
        children: [
          Icon(
            isMissionDay ? Icons.flag : Icons.outlined_flag,
            size: 20,
            color: isMissionDay ? AppColors.green : AppColors.quietText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              missionDayLabel(
                days.runOn(today),
                isMissionDay: isMissionDay,
                todos: plan.focus.length +
                    plan.open.length +
                    plan.finished.length,
              ),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: AppColors.quietText),
            ),
          ),
        ],
      ),
    );
  }
}

/// [run] is how many mission days in a row there are, with today if it is one.
String missionDayLabel(
  int run, {
  required bool isMissionDay,
  required int todos,
}) {
  final toBonus = missionRunLength - run % missionRunLength;
  if (isMissionDay) {
    return run % missionRunLength == 0
        ? 'Mission day! $run in a row, +$missionRunXp XP'
        : 'Mission day! $toBonus more in a row for +$missionRunXp XP';
  }
  final goal = todos < missionsForMissionDay
      ? "Finish today's to-dos"
      : 'Do $missionsForMissionDay missions';
  return toBonus == 1
      ? '$goal for +$missionRunXp XP'
      : '$goal to make it a mission day';
}

class _NothingLeft extends ConsumerWidget {
  const _NothingLeft({required this.finished});

  /// Whether something was done today, or else nothing was planned.
  final bool finished;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    final next = ref.watch(medicineProvider).value?.nextDoseAfter(today)?.key;
    if (finished) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
        child: Text("That's everything for today.", style: text.titleSmall),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AddLine(
          'No to-dos yet. Add one',
          onTap: () => ref.read(addMissionFocusProvider).requestFocus(),
        ),
        // Otherwise a medicine added after its time seems to be missing.
        if (next != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text(
              'Next medicine: ${dayLabel(context, next.day, today)}, '
              '${next.time.label}',
              style: text.bodyMedium!.copyWith(color: AppColors.quietText),
            ),
          ),
      ],
    );
  }
}

/// The bell's page: today's doses in time order, then workouts and tasks, which
/// have no time.
class TodayListScreen extends ConsumerWidget {
  const TodayListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(todayPlanProvider);
    final tasks = [...plan.focus, ...plan.open];
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(leftLabel(plan.leftWithWorkouts)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const MissionProblems(),
                if (plan.doses.isNotEmpty) const _Label('By time'),
                _doses(plan, plan.doses),
                const _SafetyNote(),
                if (plan.workouts > 0 ||
                    (ref.watch(pushupProvider).value?.due ?? false))
                  const _Label('Workout'),
                const SectionTheme(
                  Section.forge,
                  child: Column(children: [WorkoutsToDo(), PushupCard()]),
                ),
                if (tasks.isNotEmpty) const _Label('Any time today'),
                _tasks(plan, tasks),
                if (plan.leftWithWorkouts == 0)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'You are free. What you plan for today shows here.',
                    ),
                  ),
                if (plan.finished.isNotEmpty) const _Label('Done'),
                _tasks(plan, plan.finished),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String leftLabel(int left) =>
    left == 0 ? 'Nothing left today' : '$left left today';

Widget _doses(TodayPlan plan, List<DoseMission> doses) => SectionTheme(
    Section.medicine,
    child: Column(
      children: [
        for (final d in doses)
          DoseCard(
            d,
            isNext: d.dose.key == plan.next,
            key: ValueKey('${d.dose.key}'),
          ),
      ],
    ),
    );

Widget _tasks(TodayPlan plan, List<Task> tasks) => Column(
      children: [
        for (final t in tasks)
          TaskCard(t, isNext: t.id == plan.next, key: ValueKey(t.id)),
      ],
    );

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleSmall!
              .copyWith(color: AppColors.quietText),
        ),
      );
}

/// Says so if tasks or medicines are loading or can't be read. One never hides
/// the other.
class MissionProblems extends ConsumerWidget {
  const MissionProblems({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    return Column(
      children: [
        if (ref.watch(medicineProvider).hasError)
          LoadProblem(
            what: 'medicines',
            onRetry: () => ref.invalidate(medicineProvider),
          ),
        if (!tasks.hasValue) TasksUnavailable(tasks),
      ],
    );
  }
}

class _SafetyNote extends ConsumerWidget {
  const _SafetyNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
          .watch(todayPlanProvider)
          .doses
          .any((d) => d.status == DoseStatus.notRecorded)
      ? const MissedDoseNote()
      : const SizedBox.shrink();
}

class _NextPill extends StatelessWidget {
  const _NextPill();

  @override
  Widget build(BuildContext context) =>
      Pill('Next', color: context.accent, icon: Icons.arrow_forward);
}

class TaskCard extends ConsumerWidget {
  const TaskCard(this.task, {super.key, this.isNext = false});

  final Task task;
  final bool isNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = task.isDone;
    final today = ref.watch(todayProvider);
    // What it would give right now, with the streak and the daily limit.
    final xp = !ref.watch(xpOnProvider) || (!done && task.doneBeforeXp)
        ? null
        : done
            ? task.award?.xp
            : ref
                .watch(xpLedgerProvider)
                .value
                ?.forTask(task.difficulty, today)
                .xp;
    void set(bool done) => toggleTask(context, ref, task, done: done);

    return NeonCard(
      glow: isNext ? context.accent : null,
      onTap: done ? null : () => set(true),
      tapHint: 'mark as done',
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            color: done ? AppColors.green : AppColors.outline,
            semanticLabel: done ? 'Done' : 'Not done yet',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontSize: 16,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? AppColors.quietText : null,
                      ),
                ),
                if (isNext || xp != null || task.isRepeat) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (isNext) const _NextPill(),
                      if (xp != null)
                        Pill(
                          xp == 0 ? 'Streak only' : '$xp XP',
                          color: done ? AppColors.green : AppColors.violet,
                        ),
                      if (task.isRepeat) const RepeatLabel(),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (done)
            TextButton(onPressed: () => set(false), child: const Text('Undo'))
          else
            FocusStar(task),
          IconButton(
            tooltip: 'Edit to-do',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editTask(context, ref, task),
          ),
        ],
      ),
    );
  }
}

class DoseCard extends ConsumerWidget {
  const DoseCard(this.mission, {super.key, this.isNext = false});

  final DoseMission mission;
  final bool isNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DoseMission(:dose, :record, :status) = mission;
    final zone = ref.watch(zoneProvider);
    final yesterday =
        dose.key.day != Day.of(zone.wall(ref.watch(nowProvider)));
    final text = Theme.of(context).textTheme;
    final taken = status == DoseStatus.taken;
    final controller = ref.read(medicineProvider.notifier);
    final xp = !ref.watch(xpOnProvider) ||
            (!taken && (status == DoseStatus.skipped || yesterday))
        ? null
        : taken
            ? record?.award?.xp
            : ref.watch(xpLedgerProvider).value?.forDose(dose.key.day).xp;

    void take() => status == DoseStatus.notRecorded
        ? recordLateDose(context, ref, dose.key)
        : saveForXp(
            context,
            controller.answer(dose.key, DoseAnswer.taken, onlyIfOpen: true),
            done: 'Taken',
            undo: () => controller.clear(dose.key),
          );
    void skip() => saveForXp(
          context,
          controller.answer(dose.key, DoseAnswer.skipped, onlyIfOpen: true),
          done: 'Skipped',
          undo: () => controller.clear(dose.key),
        );

    return NeonCard(
      glow: isNext ? context.accent : null,
      color: taken ? AppColors.accentCard : AppColors.card,
      // A dose for later needs its button, so that a stray tap can't record it.
      onTap: mission.isAnswered || status == DoseStatus.upcoming ? null : take,
      tapHint: 'record as taken',
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                doseStatusIcon(status),
                color: taken
                    ? AppColors.green
                    : status == DoseStatus.due
                        ? context.accent
                        : AppColors.quietText,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${dose.key.time.label}${yesterday ? ', yesterday' : ''}'
                      '  ${dose.details.name}',
                      style: text.titleSmall!.copyWith(fontSize: 16),
                    ),
                    if (dose.details.note.isNotEmpty) Text(dose.details.note),
                    Text(
                      doseStatusText(context, status, dose.key, record, zone),
                      style: text.bodyMedium!
                          .copyWith(color: AppColors.quietText),
                    ),
                    if (isNext || xp != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (isNext) const _NextPill(),
                            if (xp != null)
                              Pill(
                                '$xp XP',
                                color:
                                    taken ? AppColors.green : AppColors.violet,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              _DoseMenu(dose),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              spacing: 8,
              children: [
                if (mission.isAnswered)
                  TextButton(
                    onPressed: () =>
                        saveChange(context, controller.clear(dose.key)),
                    child: const Text('Undo'),
                  )
                else ...[
                  TextButton(onPressed: skip, child: const Text('Skip')),
                  if (status == DoseStatus.due || status == DoseStatus.snoozed)
                    TextButton(
                      onPressed: () => _snooze(context, controller),
                      child: const Text('Snooze'),
                    ),
                  if (status == DoseStatus.due)
                    FilledButton(onPressed: take, child: const Text('Taken'))
                  else
                    FilledButton.tonal(
                      onPressed: take,
                      child: const Text('Taken'),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _snooze(
    BuildContext context,
    MedicineController controller,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final key = mission.dose.key;
    if (!await saveChange(context, controller.snooze(key))) return;
    showNote(
      messenger,
      'Snoozed for ${snoozeFor.inMinutes} minutes',
      action: undoAction(messenger, () => controller.clear(key)),
    );
  }
}

/// From a dose to its medicine. The card itself is for recording the dose.
class _DoseMenu extends ConsumerWidget {
  const _DoseMenu(this.dose);

  final Dose dose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Null if it was deleted and only today's record is left.
    final medicine = ref
        .watch(medicineProvider)
        .value
        ?.current
        .where((m) => m.id == dose.key.medicineId)
        .firstOrNull;
    return PopupMenuButton<void Function()>(
      tooltip: 'More for ${dose.details.name}',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (medicine != null)
          PopupMenuItem(
            value: () => openMedicineEditor(context, medicine),
            child: const Text('Edit this medicine'),
          ),
        PopupMenuItem(
          value: () => openMedicinePage(context),
          child: const Text('Medicine and reminders'),
        ),
      ],
    );
  }
}
