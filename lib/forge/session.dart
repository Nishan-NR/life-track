import 'dart:math';

import '../core/day.dart';
import '../levels/xp.dart';
import 'workout.dart';

/// A countdown that follows the clock, so it stays right while the app is
/// closed.
class SetTimer {
  const SetTimer({
    required this.until,
    required this.seconds,
    required this.isRest,
  });

  factory SetTimer.fromJson(Map<String, Object?> json) => SetTimer(
        until: DateTime.parse(json['until'] as String),
        seconds: json['seconds'] as int,
        isRest: json['rest'] as bool,
      );

  final DateTime until;
  final int seconds;

  /// Or else it times a set.
  final bool isRest;

  /// Whole seconds left, rounded up.
  int leftAt(DateTime now) =>
      (until.difference(now).inMilliseconds / 1000).ceil().clamp(0, seconds);

  Map<String, Object?> toJson() => {
        'until': until.toUtc().toIso8601String(),
        'seconds': seconds,
        'rest': isRest,
      };
}

/// A started workout. It has its own copy of the [workout], so later edits
/// don't change it.
class WorkoutSession {
  WorkoutSession({
    required this.id,
    required this.workout,
    required this.source,
    required this.startedAt,
    required List<List<DateTime?>> ticks,
    this.short = false,
    this.timer,
  }) : ticks = List.unmodifiable(ticks);

  WorkoutSession.start({
    required this.id,
    required this.workout,
    required this.source,
    required this.startedAt,
    this.short = false,
  })  : ticks = [
          for (final e in workout.exercises) List.filled(e.sets, null),
        ],
        timer = null;

  factory WorkoutSession.fromJson(Map<String, Object?> json) {
    final session = WorkoutSession(
      id: json['id'] as String,
      workout: Workout.fromJson(json['workout'] as Map<String, Object?>),
      source: WorkoutSource.fromJson(json['source'] as Map<String, Object?>),
      startedAt: DateTime.parse(json['startedAt'] as String),
      short: json['short'] as bool? ?? false,
      ticks: [
        for (final sets in json['ticks'] as List<Object?>)
          [
            for (final t in sets as List<Object?>)
              t == null ? null : DateTime.parse(t as String),
          ],
      ],
      timer: switch (json['timer']) {
        null => null,
        final timer => SetTimer.fromJson(timer as Map<String, Object?>),
      },
    );
    final exercises = session.workout.exercises;
    if (session.ticks.length != exercises.length ||
        [
          for (final (i, e) in exercises.indexed)
            session.ticks[i].length == e.sets,
        ].contains(false)) {
      throw const FormatException("The saved sets don't fit the workout");
    }
    return session;
  }

  final String id;
  final Workout workout;
  final WorkoutSource source;
  final DateTime startedAt;

  /// One set of each exercise is enough.
  final bool short;

  /// When each set of each exercise was ticked, or null.
  final List<List<DateTime?>> ticks;
  final SetTimer? timer;

  /// How many sets of an exercise to show. The short version still shows sets
  /// that were already ticked.
  int setsOf(int exercise) => short
      ? max(1, ticks[exercise].lastIndexWhere((t) => t != null) + 1)
      : ticks[exercise].length;

  int doneOf(int exercise) => ticks[exercise].nonNulls.length;

  int get done => ticks.fold(0, (sum, sets) => sum + sets.nonNulls.length);

  int get total => [
        for (var i = 0; i < ticks.length; i++) setsOf(i),
      ].fold(0, (sum, n) => sum + n);

  /// The first exercise with sets to do, or null when all are ticked.
  int? get current {
    for (var i = 0; i < ticks.length; i++) {
      if (ticks[i].take(setsOf(i)).contains(null)) return i;
    }
    return null;
  }

  /// When the last set was ticked, or null if none was.
  DateTime? get lastTick {
    DateTime? last;
    for (final t in ticks.expand((sets) => sets).nonNulls) {
      if (last == null || t.isAfter(last)) last = t;
    }
    return last;
  }

  WorkoutSession withTick(int exercise, int set, DateTime? at) => _with(
        ticks: [
          for (final (i, sets) in ticks.indexed)
            i == exercise
                ? [for (final (j, t) in sets.indexed) j == set ? at : t]
                : sets,
        ],
      );

  WorkoutSession withTimer(SetTimer? timer) => WorkoutSession(
        id: id,
        workout: workout,
        source: source,
        startedAt: startedAt,
        ticks: ticks,
        short: short,
        timer: timer,
      );

  WorkoutSession withShort(bool short) => _with(short: short);

  WorkoutSession _with({List<List<DateTime?>>? ticks, bool? short}) =>
      WorkoutSession(
        id: id,
        workout: workout,
        source: source,
        startedAt: startedAt,
        ticks: ticks ?? this.ticks,
        short: short ?? this.short,
        timer: timer,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'workout': workout.toJson(),
        'source': source.toJson(),
        'startedAt': startedAt.toUtc().toIso8601String(),
        if (short) 'short': true,
        'ticks': [
          for (final sets in ticks)
            [for (final t in sets) t?.toUtc().toIso8601String()],
        ],
        'timer': ?timer?.toJson(),
      };
}

/// A finished session, for the history. It never changes.
class FinishedWorkout {
  const FinishedWorkout({
    required this.session,
    required this.day,
    required this.award,
  });

  factory FinishedWorkout.fromJson(Map<String, Object?> json) =>
      FinishedWorkout(
        session:
            WorkoutSession.fromJson(json['session'] as Map<String, Object?>),
        day: Day.parse(json['day'] as String),
        award: XpAward.fromJson(json['award'] as Map<String, Object?>),
      );

  final WorkoutSession session;

  /// The day of the last ticked set.
  final Day day;
  final XpAward award;

  Map<String, Object?> toJson() => {
        'session': session.toJson(),
        'day': '$day',
        'award': award.toJson(),
      };
}
