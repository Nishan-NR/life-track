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
import 'session.dart';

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
  Future<void> addExercise(String id, String name) => _change((data) async {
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
            [...session.exercises, data.prefilled(id, name)],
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

  /// Does nothing if a workout is already started.
  Future<void> start(Activity activity) => _change((data) async {
        if (data.session != null) return data;
        final now = _now;
        final session = ActivitySession(
          id: ForgeController.newId(),
          activity: activity,
          startedAt: now,
          runningSince: now,
          exercises: [
            if (activity.tracking == Tracking.sets)
              for (final name in data.setup.exercisesOf(activity.id))
                data.prefilled(activity.id, name),
          ],
        );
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

  /// A set without reps can't stay ticked.
  Future<void> setReps(int exercise, int set, int? reps) => _changeSession(
        (s, _) => s.withSets(exercise, (sets) => [
              for (final (i, old) in sets.indexed)
                i == set
                    ? SetEntry(reps: reps, at: reps == null ? null : old.at)
                    : old,
            ]),
      );

  /// Ticks or unticks a set. Ticking one starts the rest timer. A set without
  /// reps can't be ticked.
  Future<void> setTick(int exercise, int set, {required bool ticked}) =>
      _changeSession((session, setup) {
        final entry = session.exercises[exercise].sets[set];
        if ((entry.at != null) == ticked || ticked && entry.reps == null) {
          return session;
        }
        final now = _now;
        final rest = setup.restOf(session.activity.id);
        return session
            .withSets(exercise, (sets) => [
                  for (final (i, old) in sets.indexed)
                    i == set
                        ? SetEntry(reps: old.reps, at: ticked ? now : null)
                        : old,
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

  /// Adds a set with the same reps as the one before.
  Future<void> addSet(int exercise) => _changeSession(
        (s, _) => s.withSets(
          exercise,
          (sets) => sets.length >= ExerciseSets.mostSets
              ? sets
              : [...sets, SetEntry(reps: sets.lastOrNull?.reps)],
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
  /// sets and none is done.
  Future<ActivityLog?> finish({required int seconds, int? jumps}) async {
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
            if (e.done > 0)
              ExerciseLog(e.name, [
                for (final s in e.sets)
                  if (s.at != null) s.reps!,
              ]),
        ],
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
