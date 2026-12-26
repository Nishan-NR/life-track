import '../core/day.dart';
import '../levels/xp.dart';
import 'session.dart';

/// How a workout is measured. Both kinds also have a running clock.
enum Tracking { timer, sets }

/// A kind of workout that can be started at any time, without a plan.
class Activity {
  const Activity({
    required this.id,
    required this.name,
    required this.icon,
    required this.tracking,
  });

  factory Activity.fromJson(Map<String, Object?> json) => Activity(
        id: json['id'] as String,
        name: json['name'] as String,
        icon: json['icon'] as String,
        tracking: Tracking.values.asNameMap()[json['tracking']] ??
            (throw FormatException('Unknown tracking', json['tracking'])),
      );

  static const running = Activity(
    id: 'running',
    name: 'Running',
    icon: 'run',
    tracking: Tracking.timer,
  );
  static const walking = Activity(
    id: 'walking',
    name: 'Walking',
    icon: 'walk',
    tracking: Tracking.timer,
  );
  static const cycling = Activity(
    id: 'cycling',
    name: 'Cycling',
    icon: 'bike',
    tracking: Tracking.timer,
  );
  static const jumpRope = Activity(
    id: 'jump_rope',
    name: 'Jump rope',
    icon: 'jump',
    tracking: Tracking.timer,
  );
  static const weights = Activity(
    id: 'weights',
    name: 'Weight training',
    icon: 'weights',
    tracking: Tracking.sets,
  );
  static const stretching = Activity(
    id: 'stretching',
    name: 'Stretching',
    icon: 'stretch',
    tracking: Tracking.timer,
  );

  /// Always there, in this order.
  static const defaults = [
    running, walking, cycling, jumpRope, weights, stretching, //
  ];

  final String id;
  final String name;

  /// A name from `activityIcons`, so that saved data never holds icon codes.
  final String icon;
  final Tracking tracking;

  bool get isDefault => defaults.any((a) => a.id == id);

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'icon': icon, 'tracking': tracking.name};
}

/// One set in a started workout.
class SetEntry {
  const SetEntry({this.reps, this.at});

  factory SetEntry.fromJson(Map<String, Object?> json) => SetEntry(
        reps: json['reps'] as int?,
        at: _time(json['at']),
      );

  /// Typed by hand, or filled in from last time.
  final int? reps;

  /// When it was ticked, or null.
  final DateTime? at;

  Map<String, Object?> toJson() =>
      {'reps': ?reps, 'at': ?at?.toUtc().toIso8601String()};
}

class ExerciseSets {
  ExerciseSets(this.name, List<SetEntry> sets) : sets = List.unmodifiable(sets);

  factory ExerciseSets.fromJson(Map<String, Object?> json) => ExerciseSets(
        json['name'] as String,
        [
          for (final s in json['sets'] as List<Object?>)
            SetEntry.fromJson(s as Map<String, Object?>),
        ],
      );

  static const mostSets = 20;

  final String name;
  final List<SetEntry> sets;

  int get done => sets.where((s) => s.at != null).length;

  Map<String, Object?> toJson() =>
      {'name': name, 'sets': [for (final s in sets) s.toJson()]};
}

/// A started workout that is not finished yet. Its clock follows the phone's
/// clock, so it stays right while the app is closed.
class ActivitySession {
  ActivitySession({
    required this.id,
    required this.activity,
    required this.startedAt,
    this.ranMs = 0,
    this.runningSince,
    List<ExerciseSets> exercises = const [],
    this.rest,
  }) : exercises = List.unmodifiable(exercises);

  factory ActivitySession.fromJson(Map<String, Object?> json) =>
      ActivitySession(
        id: json['id'] as String,
        activity: Activity.fromJson(json['activity'] as Map<String, Object?>),
        startedAt: DateTime.parse(json['startedAt'] as String),
        ranMs: json['ranMs'] as int,
        runningSince: _time(json['runningSince']),
        exercises: [
          for (final e in json['exercises'] as List<Object?>)
            ExerciseSets.fromJson(e as Map<String, Object?>),
        ],
        rest: switch (json['rest']) {
          null => null,
          final rest => SetTimer.fromJson(rest as Map<String, Object?>),
        },
      );

  final String id;

  /// Its own copy, so later edits don't change it.
  final Activity activity;
  final DateTime startedAt;

  /// Milliseconds on the clock before the last pause.
  final int ranMs;

  /// Null while paused.
  final DateTime? runningSince;
  final List<ExerciseSets> exercises;
  final SetTimer? rest;

  bool get paused => runningSince == null;

  int get setsDone => exercises.fold(0, (sum, e) => sum + e.done);

  int secondsAt(DateTime now) {
    final since = runningSince;
    // Never less than zero, also if the phone's clock was set back.
    final running = since == null ? 0 : now.difference(since).inMilliseconds;
    return (ranMs + (running < 0 ? 0 : running)) ~/ 1000;
  }

  ActivitySession pausedAt(DateTime now) => paused
      ? this
      : _with(
          ranMs: ranMs + now.difference(runningSince!).inMilliseconds.clamp(0, 1 << 40),
          runningSince: () => null,
        );

  ActivitySession resumedAt(DateTime now) =>
      paused ? _with(runningSince: () => now) : this;

  ActivitySession withRest(SetTimer? rest) => _with(rest: () => rest);

  ActivitySession withExercises(List<ExerciseSets> exercises) =>
      _with(exercises: exercises);

  /// Changes the sets of one exercise.
  ActivitySession withSets(
    int exercise,
    List<SetEntry> Function(List<SetEntry>) change,
  ) =>
      withExercises([
        for (final (i, e) in exercises.indexed)
          i == exercise ? ExerciseSets(e.name, change(e.sets)) : e,
      ]);

  ActivitySession _with({
    int? ranMs,
    DateTime? Function()? runningSince,
    List<ExerciseSets>? exercises,
    SetTimer? Function()? rest,
  }) =>
      ActivitySession(
        id: id,
        activity: activity,
        startedAt: startedAt,
        ranMs: ranMs ?? this.ranMs,
        runningSince:
            runningSince == null ? this.runningSince : runningSince(),
        exercises: exercises ?? this.exercises,
        rest: rest == null ? this.rest : rest(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'activity': activity.toJson(),
        'startedAt': startedAt.toUtc().toIso8601String(),
        'ranMs': ranMs,
        'runningSince': ?runningSince?.toUtc().toIso8601String(),
        'exercises': [for (final e in exercises) e.toJson()],
        'rest': ?rest?.toJson(),
      };
}

/// The reps of each finished set of one exercise.
class ExerciseLog {
  ExerciseLog(this.name, List<int> reps) : reps = List.unmodifiable(reps);

  factory ExerciseLog.fromJson(Map<String, Object?> json) => ExerciseLog(
        json['name'] as String,
        [for (final r in json['reps'] as List<Object?>) r as int],
      );

  final String name;
  final List<int> reps;

  Map<String, Object?> toJson() => {'name': name, 'reps': reps};
}

/// A finished workout. It is kept for good and never changes.
class ActivityLog {
  const ActivityLog({
    required this.id,
    required this.activity,
    required this.day,
    required this.startedAt,
    required this.seconds,
    required this.award,
    this.jumps,
    this.exercises = const [],
  });

  factory ActivityLog.fromJson(Map<String, Object?> json) => ActivityLog(
        id: json['id'] as String,
        activity: Activity.fromJson(json['activity'] as Map<String, Object?>),
        day: Day.parse(json['day'] as String),
        startedAt: DateTime.parse(json['startedAt'] as String),
        seconds: json['seconds'] as int,
        award: XpAward.fromJson(json['award'] as Map<String, Object?>),
        jumps: json['jumps'] as int?,
        exercises: [
          for (final e in json['exercises'] as List<Object?>)
            ExerciseLog.fromJson(e as Map<String, Object?>),
        ],
      );

  final String id;

  /// As it was then, so renaming or removing it keeps the history right.
  final Activity activity;

  /// The day it was started.
  final Day day;
  final DateTime startedAt;

  /// Without pauses.
  final int seconds;
  final XpAward award;
  final int? jumps;
  final List<ExerciseLog> exercises;

  Map<String, Object?> toJson() => {
        'id': id,
        'activity': activity.toJson(),
        'day': '$day',
        'startedAt': startedAt.toUtc().toIso8601String(),
        'seconds': seconds,
        'award': award.toJson(),
        'jumps': ?jumps,
        'exercises': [for (final e in exercises) e.toJson()],
      };
}

DateTime? _time(Object? json) =>
    json == null ? null : DateTime.parse(json as String);

/// What the user set up: their own workouts, exercises and rest times.
class ActivitySetup {
  const ActivitySetup({
    this.custom = const [],
    this.exercises = const {},
    this.rest = const {},
  });

  factory ActivitySetup.fromJson(Map<String, Object?> json) => ActivitySetup(
        custom: [
          for (final a in json['custom'] as List<Object?>)
            Activity.fromJson(a as Map<String, Object?>),
        ],
        exercises: {
          for (final MapEntry(:key, :value)
              in (json['exercises'] as Map<String, Object?>).entries)
            key: [for (final name in value as List<Object?>) name as String],
        },
        rest: {
          for (final MapEntry(:key, :value)
              in (json['rest'] as Map<String, Object?>).entries)
            key: value as int,
        },
      );

  static const defaultRest = 60;

  final List<Activity> custom;

  /// Names, by the id of the workout.
  final Map<String, List<String>> exercises;

  /// Seconds between sets, by the id of the workout. 0 is no rest timer.
  final Map<String, int> rest;

  List<Activity> get all => [...Activity.defaults, ...custom];

  Activity? activity(String id) => all.where((a) => a.id == id).firstOrNull;

  List<String> exercisesOf(String id) => exercises[id] ?? const [];

  int restOf(String id) => rest[id] ?? defaultRest;

  /// Adds one, or replaces the one with the same id.
  ActivitySetup withCustom(Activity activity) => _with(
        custom: custom.any((a) => a.id == activity.id)
            ? [for (final a in custom) a.id == activity.id ? activity : a]
            : [...custom, activity],
      );

  ActivitySetup withoutCustom(String id) =>
      _with(custom: [for (final a in custom) if (a.id != id) a]);

  ActivitySetup withExercises(String id, List<String> names) =>
      _with(exercises: {...exercises, id: names});

  ActivitySetup withRest(String id, int seconds) =>
      _with(rest: {...rest, id: seconds});

  ActivitySetup _with({
    List<Activity>? custom,
    Map<String, List<String>>? exercises,
    Map<String, int>? rest,
  }) =>
      ActivitySetup(
        custom: custom ?? this.custom,
        exercises: exercises ?? this.exercises,
        rest: rest ?? this.rest,
      );

  Map<String, Object?> toJson() => {
        'custom': [for (final a in custom) a.toJson()],
        'exercises': exercises,
        'rest': rest,
      };
}

bool sameExercise(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// Everything saved about workouts that are started without a plan.
class ActivityData {
  const ActivityData({
    this.setup = const ActivitySetup(),
    this.session,
    this.logs = const [],
  });

  final ActivitySetup setup;

  /// Started, and not finished yet.
  final ActivitySession? session;

  /// Newest first.
  final List<ActivityLog> logs;

  ActivityLog? lastOf(String activityId) =>
      logs.where((l) => l.activity.id == activityId).firstOrNull;

  /// The reps of each set the last time [exercise] was done in this workout.
  List<int> lastReps(String activityId, String exercise) {
    for (final log in logs) {
      if (log.activity.id != activityId) continue;
      for (final e in log.exercises) {
        if (sameExercise(e.name, exercise)) return e.reps;
      }
    }
    return const [];
  }

  /// Sets to start with: the same as last time, or a single empty one.
  ExerciseSets prefilled(String activityId, String exercise) {
    final last = lastReps(activityId, exercise);
    return ExerciseSets(exercise, [
      for (final reps in last) SetEntry(reps: reps),
      if (last.isEmpty) const SetEntry(),
    ]);
  }
}
