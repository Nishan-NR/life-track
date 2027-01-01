import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../levels/xp_repository.dart';
import 'forge_data.dart';
import 'forge_repository.dart';
import 'lifts.dart';
import 'session.dart';
import 'weight.dart';
import 'workout.dart';
import 'workout_loop.dart';

final forgeProvider =
    AsyncNotifierProvider<ForgeController, ForgeData>(ForgeController.new);

/// A change to the plan that can be undone until the plan changes again.
class PlanChange {
  const PlanChange(this._before, this._after);

  final ForgePlan _before;
  final ForgePlan _after;
}

/// All changes to workouts go through here. As with tasks, a change shows only
/// once it is saved.
class ForgeController extends AsyncNotifier<ForgeData> {
  Future<void> _lastChange = Future.value();

  ForgeRepository get _repository => ref.read(forgeRepositoryProvider);
  Day get _today => ref.read(todayProvider);
  DateTime get _now => ref.read(clockProvider)();

  @override
  Future<ForgeData> build() async {
    final repository = ref.watch(forgeRepositoryProvider);
    final data = await repository.load();
    // The app closed while a workout was being finished. It is in the history,
    // so do the rest now.
    final done = data.history
        .where((h) => h.session.id == data.session?.id)
        .firstOrNull;
    if (done == null) return data;
    final plan = data.plan.finished(done.session, done.day);
    await repository.savePlan(plan);
    await repository.saveSession(null);
    return ForgeData(plan: plan, history: data.history);
  }

  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0x7fffffff)}';

  /// Adds a workout, or replaces the one with the same id.
  Future<void> saveWorkout(Workout workout) => _changePlan(
        (plan) => plan.withWorkouts(
          plan.workout(workout.id) == null
              ? [...plan.workouts, workout]
              : [
                  for (final w in plan.workouts)
                    w.id == workout.id ? workout : w,
                ],
        ),
      );

  Future<void> copyWorkout(String id) => _changePlan((plan) => plan.withWorkouts([
        for (final w in plan.workouts) ...[
          w,
          if (w.id == id)
            Workout(
              id: newId(),
              name: '${w.name} copy',
              exercises: w.exercises,
            ),
        ],
      ]));

  /// Also takes it out of the loop and off its dates. The history stays.
  Future<PlanChange> deleteWorkout(String id) =>
      _changePlan((plan) => plan.withoutWorkout(id, _today));

  Future<PlanChange> planOnce(String workoutId, Day day) => _changePlan(
        (plan) => plan.withOnce([
          ...plan.once,
          OneOff(id: newId(), workoutId: workoutId, day: day),
        ]),
      );

  Future<void> moveOnce(String id, Day day) => _changePlan(
        (plan) => plan.withOnce([
          for (final o in plan.once)
            o.id == id ? OneOff(id: id, workoutId: o.workoutId, day: day) : o,
        ]),
      );

  /// The day a new or restarted loop begins: today, unless its workout for
  /// today is already done.
  Day _loopStart(ForgeData data) =>
      data.loopFinishedOn(_today) ? _today.addDays(1) : _today;

  Future<void> saveOrderedLoop(List<LoopSlot> slots) => _changePlanWith(
        (data) => data.plan.withLoop(
          switch (data.plan.loop) {
            final loop? when !loop.isWeekly => loop.withSlots(slots, _today),
            _ => WorkoutLoop.ordered(slots, _loopStart(data)),
          },
        ),
      );

  Future<void> saveWeeklyLoop(Map<int, String> weekdays) => _changePlan(
        (plan) => plan.withLoop(
          switch (plan.loop) {
            final loop? when loop.isWeekly => loop.withWeekdays(weekdays),
            _ => WorkoutLoop.weekly(weekdays, _today),
          },
        ),
      );

  Future<PlanChange> removeLoop() => _changePlan((plan) => plan.withLoop(null));

  Future<void> setLoopPaused(bool paused) => _changePlan(
        (plan) => plan.withLoop(
          paused ? plan.loop?.asPaused(_today) : plan.loop?.asResumed(_today),
        ),
      );

  /// Back to the first slot of an ordered loop.
  Future<PlanChange> restartLoop() => _changePlanWith((data) {
        final loop = data.plan.loop;
        return loop == null || loop.isWeekly
            ? data.plan
            : data.plan
                .withLoop(WorkoutLoop.ordered(loop.slots, _loopStart(data)));
      });

  Future<PlanChange> skip(PlannedWorkout planned) => _changePlan((plan) {
        if (planned.source.once case final once?) {
          return plan.withOnce([
            for (final o in plan.once)
              if (o.id != once.id) o,
          ]);
        }
        // Not if the loop moved on in the meantime, such as at a second tap.
        final loop = plan.loop;
        final slot = loop?.slotOn(_today, _today);
        final same = planned.source.loopDay == _today &&
            slot?.workoutId == planned.workout.id &&
            (loop!.isWeekly || slot!.id == planned.source.slotId);
        return same ? plan.withLoop(loop.skipped(_today)) : plan;
      });

  /// Fails if the plan has changed since.
  Future<void> undo(PlanChange change) => _changePlan((plan) {
        if (!identical(plan, change._after)) {
          throw StateError('The plan has changed');
        }
        return change._before;
      });

  /// Does nothing if a workout is already started, or if this one is empty. The
  /// weights come from [lifts].
  Future<void> start(
    PlannedWorkout planned, {
    bool short = false,
    LiftBook? lifts,
  }) =>
      _change((data) async {
        if (data.session != null || planned.workout.exercises.isEmpty) {
          return data;
        }
        final plan = await _planNow(data);
        final session = _started(planned, short: short, lifts: lifts);
        await _repository.saveSession(session);
        return ForgeData(plan: plan, session: session, history: data.history);
      });

  /// Rest days that have passed are behind the loop for good once a workout is
  /// started.
  Future<ForgePlan> _planNow(ForgeData data) async {
    final loop = data.plan.loop, now = loop?.at(_today);
    if (identical(loop, now)) return data.plan;
    final plan = data.plan.withLoop(now);
    await _repository.savePlan(plan);
    return plan;
  }

  WorkoutSession _started(
    PlannedWorkout planned, {
    bool short = false,
    bool byTick = false,
    LiftBook? lifts,
  }) =>
      WorkoutSession.start(
        id: newId(),
        workout: planned.workout,
        source: planned.source,
        startedAt: _now,
        short: short,
        byTick: byTick,
        lifts: lifts,
      );

  /// Ticks all sets of an exercise, or unticks them. With [planned], this starts
  /// the workout if it isn't yet. Unticking takes that back if nothing else was
  /// done, unless [keepOpen] is set.
  Future<void> tickExercise(
    int exercise, {
    required bool ticked,
    PlannedWorkout? planned,
    LiftBook? lifts,
    bool keepOpen = false,
  }) =>
      _change((data) async {
        var session = data.session;
        var plan = data.plan;
        if (session == null) {
          if (planned == null || !ticked) return data;
          plan = await _planNow(data);
          session = _started(planned, byTick: true, lifts: lifts);
        } else if (planned != null && !session.isFrom(planned)) {
          return data;
        }
        final next =
            session.withExercise(exercise, ticked ? _now : null).withTimer(null);
        final open = !keepOpen && next.byTick && next.isUntouched ? null : next;
        await _repository.saveSession(open);
        return ForgeData(plan: plan, session: open, history: data.history);
      });

  /// Switches the weight of an exercise on or off, for this workout.
  Future<void> setWeighted(int exercise, bool on, {Weight? weight}) =>
      _changeSession((s) => s.withWeight(exercise, on, weight));

  /// Ticks or unticks a set. Ticking one starts the rest timer, if there is a
  /// rest and something left to do.
  Future<void> setTick(int exercise, int set, {required bool ticked}) =>
      _changeSession((session) {
        if ((session.ticks[exercise][set] != null) == ticked) return session;
        final next = session.withTick(exercise, set, ticked ? _now : null);
        final rest = session.workout.exercises[exercise].rest;
        return next.withTimer(
          ticked && rest != null && rest > 0 && next.current != null
              ? _timer(rest, isRest: true)
              : null,
        );
      });

  /// Without [reps], the planned ones count.
  Future<void> setReps(int exercise, int set, int? reps) =>
      _changeSession((session) => session.withTyped(
            exercise,
            set,
            (weight: session.typed[exercise][set].weight, reps: reps),
          ));

  Future<void> setWeight(int exercise, int set, Weight? weight) =>
      _changeSession((session) => session.withTyped(
            exercise,
            set,
            (weight: weight, reps: session.typed[exercise][set].reps),
          ));

  /// Times one set of an exercise that is measured in seconds.
  Future<void> startSetTimer(int exercise) => _changeSession(
        (s) => s.withTimer(
          _timer(s.workout.exercises[exercise].amount, isRest: false),
        ),
      );

  Future<void> stopTimer() => _changeSession((s) => s.withTimer(null));

  Future<void> setShort(bool short) =>
      _changeSession((s) => s.withShort(short));

  SetTimer _timer(int seconds, {required bool isRest}) => SetTimer(
        until: _now.add(Duration(seconds: seconds)),
        seconds: seconds,
        isRest: isRest,
      );

  /// Stops the started workout without saving it. Its plan stays.
  Future<void> discard() => _change((data) async {
        await _repository.saveSession(null);
        return ForgeData(plan: data.plan, history: data.history);
      });

  /// Finishes the started workout, with all or only some sets done. Returns the
  /// XP this gave, or null if no set was ticked. Then nothing changes.
  ///
  /// It counts for the day of the last ticked set, so finishing later, or after
  /// midnight, doesn't move it.
  Future<FinishedWorkout?> finish() async {
    FinishedWorkout? finished;
    await _change((data) async {
      final session = data.session?.withTimer(null);
      final last = session?.lastTick;
      if (session == null || last == null) return data;
      final day = Day.of(ref.read(zoneProvider).wall(last));
      final ledger = await ref.read(xpRepositoryProvider).loadReadable();
      final done = FinishedWorkout(
        session: session,
        day: day,
        award: ledger.forWorkout(day),
        finishedAt: session.finishedBefore ?? _now,
      );
      // The history first. If the app closes here, build() does the rest.
      await _repository.saveFinished(done);
      final plan = data.plan.finished(session, day);
      await _repository.savePlan(plan);
      await _repository.saveSession(null);
      finished = done;
      return ForgeData(
        plan: plan,
        history: (await _repository.load()).history,
      );
    });
    return finished;
  }

  /// Takes back the XP and goes on with the workout. Fails if another one is
  /// started.
  Future<void> undoFinish(String id) => _change((data) async {
        final done =
            data.history.where((h) => h.session.id == id).firstOrNull;
        if (done == null) return data;
        if (data.session != null) throw StateError('A workout is started');
        final plan = data.plan.unfinished(done.session, done.day);
        final session = done.session.withFinish(done.finishedAt);
        await _repository.saveSession(session);
        await _repository.savePlan(plan);
        await _repository.removeFinished(id);
        return ForgeData(
          plan: plan,
          session: session,
          history: [
            for (final h in data.history)
              if (h.session.id != id) h,
          ],
        );
      });

  Future<void> _changeSession(WorkoutSession Function(WorkoutSession) change) =>
      _change((data) async {
        final session = data.session;
        if (session == null) return data;
        final next = change(session);
        await _repository.saveSession(next);
        return ForgeData(plan: data.plan, session: next, history: data.history);
      });

  Future<PlanChange> _changePlan(ForgePlan Function(ForgePlan) change) =>
      _changePlanWith((data) => change(data.plan));

  Future<PlanChange> _changePlanWith(
    ForgePlan Function(ForgeData) change,
  ) async {
    late PlanChange result;
    await _change((data) async {
      final next = change(data);
      if (!identical(next, data.plan)) await _repository.savePlan(next);
      result = PlanChange(data.plan, next);
      return ForgeData(plan: next, session: data.session, history: data.history);
    });
    return result;
  }

  /// Runs changes one after another, so quick taps cannot overwrite each other.
  Future<void> _change(Future<ForgeData> Function(ForgeData) change) {
    final result = _lastChange.then((_) async {
      final next = await change(await future);
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
