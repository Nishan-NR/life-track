import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart';
import '../levels/xp_repository.dart';
import 'activity.dart';
import 'activity_repository.dart';
import 'forge_controller.dart';
import 'lifts.dart';
import 'session.dart';
import 'weight.dart';

/// The unit to type an exercise's weights in, or null if it has none.
WeightUnit? weightChoice(LiftBook book, ExerciseSets exercise) =>
    book.choiceOf(exercise.name) ??
    (!book.hasChoice(exercise.name) &&
            exercise.sets.any((s) => s.weight != null)
        ? book.unitOf(exercise.name)
        : null);

final activityProvider =
    AsyncNotifierProvider<ActivityController, ActivityData>(
  ActivityController.new,
);

/// All changes to workouts without a plan go through here. As with tasks, a
/// change shows only once it is saved.
class ActivityController extends AsyncNotifier<ActivityData> {
  Future<void> _lastChange = Future.value();

  ActivityRepository get _repository => ref.read(activityRepositoryProvider);
  DateTime get _now => ref.read(clockProvider)();

  @override
  Future<ActivityData> build() async {
    final repository = ref.watch(activityRepositoryProvider);
    final data = await repository.load();
    // The app closed while a workout was being finished. It is in the history,
    // so do the rest now.
    if (!data.logs.any((l) => l.id == data.session?.id)) return data;
    await repository.saveSession(null);
    return ActivityData(setup: data.setup, logs: data.logs);
  }

  /// Adds a workout of the user's own, or replaces the one with the same id.
  Future<void> saveCustom(Activity activity) =>
      _changeSetup((setup) => setup.withCustom(activity));

  /// Takes it off the list. Its history stays.
  Future<void> removeCustom(String id) =>
      _changeSetup((setup) => setup.withoutCustom(id));

  Future<void> setRest(String id, int seconds) =>
      _changeSetup((setup) => setup.withRest(id, seconds));

  /// Also adds it to the workout, if it is started.
  /// Its weight comes from [lifts].
  Future<void> addExercise(String id, String name, {LiftBook? lifts}) =>
      _change((data) async {
        final names = data.setup.exercisesOf(id);
        var setup = data.setup;
        if (!names.any((n) => sameExercise(n, name))) {
          setup = setup.withExercises(id, [...names, name]);
          await _repository.saveSetup(setup);
        }
        var session = data.session;
        if (session != null &&
            session.activity.id == id &&
            !session.exercises.any((e) => sameExercise(e.name, name))) {
          session = session.withExercises(
            [
              ...session.exercises,
              data.prefilled(id, name, lifts?.lift(name)?.working),
            ],
          );
          await _repository.saveSession(session);
        }
        return ActivityData(setup: setup, session: session, logs: data.logs);
      });

  /// Takes it off the list for next time. The history stays, and so does a
  /// started workout that already has sets of it done.
  Future<void> removeExercise(String id, String name) => _change((data) async {
        final setup = data.setup.withExercises(id, [
          for (final n in data.setup.exercisesOf(id))
            if (!sameExercise(n, name)) n,
        ]);
        await _repository.saveSetup(setup);
        var session = data.session;
        if (session != null && session.activity.id == id) {
          session = session.withExercises([
            for (final e in session.exercises)
              if (e.done > 0 || !sameExercise(e.name, name)) e,
          ]);
          await _repository.saveSession(session);
        }
        return ActivityData(setup: setup, session: session, logs: data.logs);
      });

  /// Does nothing if a workout is already started. The weights come from [lifts].
  Future<void> start(Activity activity, {LiftBook? lifts}) =>
      _change((data) async {
        if (data.session != null) return data;
        final session = _started(data, activity, lifts);
        await _repository.saveSession(session);
        return ActivityData(
          setup: data.setup,
          session: session,
          logs: data.logs,
        );
      });

  ActivitySession _started(
    ActivityData data,
    Activity activity,
    LiftBook? lifts, {
    bool byTick = false,
  }) {
    final now = _now;
    return ActivitySession(
      id: ForgeController.newId(),
      activity: activity,
      startedAt: now,
      runningSince: now,
      byTick: byTick,
      exercises: [
        if (activity.tracking == Tracking.sets)
          for (final name in data.setup.exercisesOf(activity.id))
            data.prefilled(activity.id, name, lifts?.lift(name)?.working),
      ],
    );
  }

  /// Ticks all sets of an exercise, or unticks them. This starts the workout if
  /// it isn't yet, and unticking takes that back if nothing else was done.
  Future<void> tickExercise(
    Activity activity,
    String name, {
    required bool ticked,
    LiftBook? lifts,
  }) =>
      _change((data) async {
        if (data.session == null && !ticked) return data;
        final old = data.session ?? _started(data, activity, lifts, byTick: true);
        if (old.activity.id != activity.id) return data;
        final now = _now;
        final next = old.withExercises([
          for (final e in old.exercises)
            sameExercise(e.name, name)
                ? ExerciseSets(e.name, [
                    for (final s in e.sets)
                      ticked ? s.ticked(now) : s.withTick(null),
                  ])
                : e,
        ]).withRest(null);
        final session = next.byTick && next.isUntouched ? null : next;
        await _repository.saveSession(session);
        return ActivityData(
          setup: data.setup,
          session: session,
          logs: data.logs,
        );
      });

  Future<void> pause() => _changeSession((s, _) => s.pausedAt(_now));

  Future<void> resume() => _changeSession((s, _) => s.resumedAt(_now));

  Future<void> skipRest() => _changeSession((s, _) => s.withRest(null));

  Future<void> setReps(int exercise, int set, int? reps) => _changeSet(
        exercise,
        set,
        (old) => SetEntry(
          reps: reps,
          weight: old.weight,
          at: old.at,
          byHand: true,
        ),
      );

  Future<void> setWeight(int exercise, int set, Weight? weight) => _changeSet(
        exercise,
        set,
        (old) =>
            SetEntry(reps: old.reps, weight: weight, at: old.at, byHand: true),
      );

  Future<void> _changeSet(
    int exercise,
    int set,
    SetEntry Function(SetEntry) change,
  ) =>
      _changeSession(
        (s, _) => s.withSets(exercise, (sets) => [
              for (final (i, old) in sets.indexed) i == set ? change(old) : old,
            ]),
      );

  /// Ticks or unticks a set. Ticking one starts the rest timer.
  Future<void> setTick(int exercise, int set, {required bool ticked}) =>
      _changeSession((session, setup) {
        final entry = session.exercises[exercise].sets[set];
        if ((entry.at != null) == ticked) return session;
        final now = _now;
        final rest = setup.restOf(session.activity.id);
        return session
            .withSets(exercise, (sets) => [
                  for (final (i, old) in sets.indexed)
                    i == set ? old.withTick(ticked ? now : null) : old,
                ])
            .withRest(
              ticked && rest > 0
                  ? SetTimer(
                      until: now.add(Duration(seconds: rest)),
                      seconds: rest,
                      isRest: true,
                    )
                  : null,
            );
      });

  /// Adds a set with the same reps and weight as the one before.
  Future<void> addSet(int exercise) => _changeSession(
        (s, _) => s.withSets(
          exercise,
          (sets) => sets.length >= ExerciseSets.mostSets
              ? sets
              : [
                  ...sets,
                  SetEntry(
                    reps: sets.lastOrNull?.reps,
                    weight: sets.lastOrNull?.weight,
                  ),
                ],
        ),
      );

  /// Takes off the last set, unless it is done.
  Future<void> removeSet(int exercise) => _changeSession(
        (s, _) => s.withSets(
          exercise,
          (sets) => sets.isEmpty || sets.last.at != null
              ? sets
              : sets.sublist(0, sets.length - 1),
        ),
      );

  /// Stops the started workout without saving it.
  Future<void> discard() => _change((data) async {
        await _repository.saveSession(null);
        return ActivityData(setup: data.setup, logs: data.logs);
      });

  /// Moves the started workout to the history, for the day it was started.
  /// Returns null and changes nothing if there is none, or if it is one with
  /// sets and none is done. The planned reps come from [lifts].
  Future<ActivityLog?> finish({
    required int seconds,
    int? jumps,
    LiftBook? lifts,
  }) async {
    ActivityLog? finished;
    await _change((data) async {
      final session = data.session;
      if (session == null) return data;
      final bySets = session.activity.tracking == Tracking.sets;
      if (bySets && session.setsDone == 0) return data;
      final day = Day.of(ref.read(zoneProvider).wall(session.startedAt));
      final XpAward award;
      if (bySets || seconds >= shortestWorkoutWithXp) {
        award = (await ref.read(xpRepositoryProvider).loadReadable())
            .forWorkout(day);
      } else {
        award = XpAward(day, 0);
      }
      final log = ActivityLog(
        id: session.id,
        activity: session.activity,
        day: day,
        startedAt: session.startedAt,
        seconds: seconds,
        award: award,
        jumps: jumps,
        exercises: [
          for (final e in session.exercises)
            if (e.done > 0) _logOf(e, lifts),
        ],
        finishedAt: _now,
      );
      // The history first. If the app closes here, build() does the rest.
      await _repository.saveLog(log);
      await _repository.saveSession(null);
      finished = log;
      return ActivityData(
        setup: data.setup,
        logs: [...data.logs, log]
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      );
    });
    return finished;
  }

  ExerciseLog _logOf(ExerciseSets e, LiftBook? lifts) {
    final done = [for (final s in e.sets) if (s.at != null) s];
    return ExerciseLog(
      e.name,
      [for (final s in done) s.reps ?? 0],
      weights: [
        if (lifts == null || weightChoice(lifts, e) != null)
          for (final s in done) s.weight,
      ],
      plan: lifts?.lift(e.name)?.plan,
      quick: {
        for (final (i, s) in done.indexed)
          if (s.quick) i,
      },
    );
  }

  /// Takes a workout that was just finished out of the history, and goes on with
  /// it. Its clock is paused. Fails if another one is started.
  Future<void> undoFinish(ActivitySession session) => _change((data) async {
        if (!data.logs.any((l) => l.id == session.id)) return data;
        if (data.session != null) throw StateError('A workout is started');
        // The history last. If the app closes here, build() finishes it again.
        final open = session.pausedAt(_now);
        await _repository.saveSession(open);
        await _repository.removeLog(session.id);
        return ActivityData(
          setup: data.setup,
          session: open,
          logs: [for (final l in data.logs) if (l.id != session.id) l],
        );
      });

  Future<void> _changeSetup(ActivitySetup Function(ActivitySetup) change) =>
      _change((data) async {
        final setup = change(data.setup);
        await _repository.saveSetup(setup);
        return ActivityData(
          setup: setup,
          session: data.session,
          logs: data.logs,
        );
      });

  Future<void> _changeSession(
    ActivitySession Function(ActivitySession, ActivitySetup) change,
  ) =>
      _change((data) async {
        final session = data.session;
        if (session == null) return data;
        final next = change(session, data.setup);
        if (identical(next, session)) return data;
        await _repository.saveSession(next);
        return ActivityData(setup: data.setup, session: next, logs: data.logs);
      });

  /// Runs changes one after another, so quick taps cannot overwrite each other.
  Future<void> _change(Future<ActivityData> Function(ActivityData) change) {
    final result = _lastChange.then((_) async {
      final next = await change(await future);
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
