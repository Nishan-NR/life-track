import 'dart:math';

import '../core/day.dart';
import '../levels/xp.dart';
import 'lifts.dart';
import 'weight.dart';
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

/// The weight and reps typed for one set.
typedef Typed = ({Weight? weight, int? reps});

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
    List<List<Typed>> typed = const [],
    this.finishedBefore,
    this.plain = const {},
    this.quick = const {},
    this.byHand = const {},
    this.byTick = false,
  })  : ticks = List.unmodifiable(ticks),
        typed = List.unmodifiable(typed);

  WorkoutSession.start({
    required this.id,
    required this.workout,
    required this.source,
    required this.startedAt,
    this.short = false,
    this.byTick = false,
    LiftBook? lifts,
  })  : ticks = [
          for (final e in workout.exercises) List.filled(e.sets, null),
        ],
        typed = [
          for (final e in workout.exercises)
            usesWeight(e, lifts)
                ? List.filled(e.sets, (
                    weight: lifts?.lift(e.name)?.working ?? e.noteWeight,
                    reps: e.amount,
                  ))
                : const [],
        ],
        plain = const {},
        quick = const {},
        byHand = const {},
        finishedBefore = null,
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
      typed: [
        for (final sets in json['typed'] as List<Object?>? ?? const [])
          [
            for (final s in sets as List<Object?>)
              switch (s as Map<String, Object?>) {
                final set => (
                    weight: weightFromJson(set['weight']),
                    reps: set['reps'] as int?,
                  ),
              },
          ],
      ],
      finishedBefore: switch (json['finishedBefore']) {
        null => null,
        final at => DateTime.parse(at as String),
      },
      plain: {
        for (final i in json['plain'] as List<Object?>? ?? const []) i as int,
      },
      quick: _sets(json['quick']),
      byHand: _sets(json['byHand']),
      byTick: json['byTick'] as bool? ?? false,
    );
    final exercises = session.workout.exercises;
    if (session.ticks.length != exercises.length ||
        [
          for (final (i, e) in exercises.indexed)
            session.ticks[i].length == e.sets,
        ].contains(false)) {
      throw const FormatException("The saved sets don't fit the workout");
    }
    final typed = session.typed;
    if (typed.isNotEmpty &&
        (typed.length != exercises.length ||
            [
              for (final (i, e) in exercises.indexed)
                typed[i].isEmpty || typed[i].length == e.sets,
            ].contains(false))) {
      throw const FormatException("The saved weights don't fit the workout");
    }
    return session;
  }

  static Set<(int, int)> _sets(Object? json) => {
        for (final set in json as List<Object?>? ?? const [])
          if (set case [final int exercise, final int set]) (exercise, set),
      };

  /// Whether the sets of an exercise have a weight. A choice made for the
  /// exercise itself wins over the workout it is in.
  static bool usesWeight(Exercise exercise, LiftBook? lifts) =>
      !exercise.timed &&
      (lifts != null && lifts.hasChoice(exercise.name)
          ? lifts.choiceOf(exercise.name) != null
          : exercise.usesWeight);

  final String id;
  final Workout workout;
  final WorkoutSource source;
  final DateTime startedAt;

  /// One set of each exercise is enough.
  final bool short;

  /// When each set of each exercise was ticked, or null.
  final List<List<DateTime?>> ticks;
  final SetTimer? timer;

  /// For each set of each exercise with a weight. Empty for the others, and in
  /// workouts saved before weights were added.
  final List<List<Typed>> typed;

  /// When it was finished the first time, if that was undone. It stays the time
  /// that counts, so that a weight chosen by hand since then still wins.
  final DateTime? finishedBefore;

  /// Exercises whose weight was switched off. What was typed is still in [typed].
  final Set<int> plain;

  /// Sets that were ticked with their whole exercise, as exercise and set. See
  /// [LiftLog.quick].
  final Set<(int, int)> quick;

  /// Sets with a weight or reps that were typed.
  final Set<(int, int)> byHand;

  /// Started by ticking an exercise. Unticking it again takes that back.
  final bool byTick;

  bool isFrom(PlannedWorkout planned) =>
      workout.id == planned.workout.id &&
      source.once?.id == planned.source.once?.id &&
      source.loopDay == planned.source.loopDay &&
      source.slotId == planned.source.slotId;

  /// Whether there is nothing in it to keep.
  bool get isUntouched => done == 0 && byHand.isEmpty;

  /// Whether the sets of an exercise have a weight and reps to type.
  bool hasWeight(int exercise) =>
      !plain.contains(exercise) &&
      typed.isNotEmpty &&
      typed[exercise].isNotEmpty;

  /// The finished sets of an exercise with a weight.
  List<LiftSet> liftsOf(int exercise) => [
        if (hasWeight(exercise))
          for (final (j, t) in ticks[exercise].indexed)
            if (t != null)
              (
                weight: typed[exercise][j].weight,
                reps: typed[exercise][j].reps ??
                    workout.exercises[exercise].amount,
              ),
      ];

  /// How many sets of an exercise to show. The short version still shows sets
  /// that were already ticked.
  int setsOf(int exercise) => short
      ? max(1, ticks[exercise].lastIndexWhere((t) => t != null) + 1)
      : ticks[exercise].length;

  bool isDone(int exercise) =>
      !ticks[exercise].take(setsOf(exercise)).contains(null);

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
        quick: {...quick}..remove((exercise, set)),
      );

  /// Ticks all sets of an exercise, or unticks them.
  WorkoutSession withExercise(int exercise, DateTime? at) {
    final sets = setsOf(exercise);
    return _with(
      ticks: [
        for (final (i, old) in ticks.indexed)
          i == exercise
              ? [
                  for (final (j, t) in old.indexed)
                    at == null ? null : t ?? (j < sets ? at : null),
                ]
              : old,
      ],
      quick: {
        for (final q in quick)
          if (q.$1 != exercise) q,
        if (at != null)
          for (var j = 0; j < sets; j++)
            if (quick.contains((exercise, j)) ||
                ticks[exercise][j] == null && !byHand.contains((exercise, j)))
              (exercise, j),
      },
    );
  }

  /// Switches the weight of an exercise on or off. [weight] is filled in if it
  /// had none before.
  WorkoutSession withWeight(int exercise, bool on, Weight? weight) => _with(
        plain: on
            ? ({...plain}..remove(exercise))
            : {...plain, exercise},
        typed: [
          for (final (i, e) in workout.exercises.indexed)
            i == exercise && on && (typed.isEmpty || typed[i].isEmpty)
                ? List.filled(e.sets, (weight: weight, reps: e.amount))
                : typed.isEmpty
                    ? const []
                    : typed[i],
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
        typed: typed,
        finishedBefore: finishedBefore,
        plain: plain,
        quick: quick,
        byHand: byHand,
        byTick: byTick,
      );

  WorkoutSession withShort(bool short) => _with(short: short);

  WorkoutSession withTyped(int exercise, int set, Typed value) => _with(
        typed: [
          for (final (i, sets) in typed.indexed)
            i == exercise
                ? [for (final (j, s) in sets.indexed) j == set ? value : s]
                : sets,
        ],
        quick: {...quick}..remove((exercise, set)),
        byHand: {...byHand, (exercise, set)},
      );

  WorkoutSession _with({
    List<List<DateTime?>>? ticks,
    bool? short,
    List<List<Typed>>? typed,
    DateTime? finishedBefore,
    Set<int>? plain,
    Set<(int, int)>? quick,
    Set<(int, int)>? byHand,
  }) =>
      WorkoutSession(
        id: id,
        workout: workout,
        source: source,
        startedAt: startedAt,
        ticks: ticks ?? this.ticks,
        short: short ?? this.short,
        timer: timer,
        typed: typed ?? this.typed,
        finishedBefore: finishedBefore ?? this.finishedBefore,
        plain: plain ?? this.plain,
        quick: quick ?? this.quick,
        byHand: byHand ?? this.byHand,
        byTick: byTick,
      );

  WorkoutSession withFinish(DateTime? at) => _with(finishedBefore: at);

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
        if (typed.any((sets) => sets.isNotEmpty))
          'typed': [
            for (final sets in typed)
              [
                for (final s in sets)
                  {'weight': ?s.weight?.toJson(), 'reps': ?s.reps},
              ],
          ],
        'timer': ?timer?.toJson(),
        'finishedBefore': ?finishedBefore?.toUtc().toIso8601String(),
        if (plain.isNotEmpty) 'plain': plain.toList(),
        if (quick.isNotEmpty) 'quick': [for (final (i, j) in quick) [i, j]],
        if (byHand.isNotEmpty) 'byHand': [for (final (i, j) in byHand) [i, j]],
        if (byTick) 'byTick': true,
      };
}

/// A finished session, for the history. It never changes.
class FinishedWorkout {
  const FinishedWorkout({
    required this.session,
    required this.day,
    required this.award,
    this.finishedAt,
  });

  factory FinishedWorkout.fromJson(Map<String, Object?> json) =>
      FinishedWorkout(
        session:
            WorkoutSession.fromJson(json['session'] as Map<String, Object?>),
        day: Day.parse(json['day'] as String),
        award: XpAward.fromJson(json['award'] as Map<String, Object?>),
        finishedAt: switch (json['finishedAt']) {
          null => null,
          final at => DateTime.parse(at as String),
        },
      );

  final WorkoutSession session;

  /// The day of the last ticked set.
  final Day day;
  final XpAward award;

  /// Null in workouts saved before weights were added.
  final DateTime? finishedAt;

  List<LiftLog> get lifts => [
        for (final (i, e) in session.workout.exercises.indexed)
          if (session.hasWeight(i))
            LiftLog(
              id: session.id,
              name: e.name,
              day: day,
              at: finishedAt ?? session.lastTick ?? session.startedAt,
              sets: session.liftsOf(i),
              plan: e.amount,
              start: e.noteWeight,
              quick: _quickOf(i),
            ),
      ];

  /// By their place among the finished sets.
  Set<int> _quickOf(int exercise) {
    final done = [
      for (final (j, t) in session.ticks[exercise].indexed)
        if (t != null) j,
    ];
    return {
      for (final (k, j) in done.indexed)
        if (session.quick.contains((exercise, j))) k,
    };
  }

  Map<String, Object?> toJson() => {
        'session': session.toJson(),
        'day': '$day',
        'award': award.toJson(),
        'finishedAt': ?finishedAt?.toUtc().toIso8601String(),
      };
}
