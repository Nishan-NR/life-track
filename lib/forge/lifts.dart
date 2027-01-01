import '../core/day.dart';
import 'weight.dart';

/// The same exercise in any workout has the same key.
String liftKey(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// The finished sets of one exercise in one workout.
class LiftLog {
  const LiftLog({
    required this.id,
    required this.name,
    required this.day,
    required this.at,
    required this.sets,
    this.plan,
    this.start,
    this.quick = const {},
  });

  /// Of the workout.
  final String id;
  final String name;
  final Day day;

  /// When the workout was finished.
  final DateTime at;
  final List<LiftSet> sets;

  /// The planned reps of each set at that time, if there were any.
  final int? plan;

  /// The weight planned at that time, such as from a note. Used only if nothing
  /// else is known about the exercise.
  final Weight? start;

  /// Sets that were ticked with the whole exercise, with the planned numbers.
  /// Nobody typed or checked those, so they never make a new best.
  final Set<int> quick;
}

/// Something chosen by hand for one exercise.
class LiftChange {
  const LiftChange({
    required this.key,
    required this.at,
    this.weight,
    this.reps,
  });

  factory LiftChange.fromJson(Map<String, Object?> json) => LiftChange(
        key: json['key'] as String,
        at: DateTime.parse(json['at'] as String),
        weight: weightFromJson(json['weight']),
        reps: json['reps'] as int?,
      );

  final String key;
  final DateTime at;

  /// The weight to work with from then on.
  final Weight? weight;

  /// The planned reps from then on, for workouts without a plan.
  final int? reps;

  Map<String, Object?> toJson() => {
        'key': key,
        'at': at.toUtc().toIso8601String(),
        'weight': ?weight?.toJson(),
        'reps': ?reps,
      };
}

/// What the user chose about weights. The rest comes from the history.
class LiftSetup {
  const LiftSetup({
    this.unit = WeightUnit.kg,
    this.changes = const [],
    this.same = const {},
    this.left = const {},
    this.units = const {},
  });

  factory LiftSetup.fromJson(Map<String, Object?> json) => LiftSetup(
        unit: WeightUnit.values.asNameMap()[json['unit']] ??
            (throw FormatException('Unknown unit', json['unit'])),
        changes: [
          for (final c in json['changes'] as List<Object?>)
            LiftChange.fromJson(c as Map<String, Object?>),
        ],
        same: {
          for (final e in (json['same'] as Map<String, Object?>).entries)
            e.key: e.value as String,
        },
        left: {for (final l in json['left'] as List<Object?>) l as String},
        units: {
          for (final e
              in (json['units'] as Map<String, Object?>? ?? const {}).entries)
            e.key: e.value == _none
                ? null
                : WeightUnit.values.asNameMap()[e.value] ??
                    (throw FormatException('Unknown unit', e.value)),
        },
      );

  static const _none = 'none';

  /// The unit for exercises without a choice of their own in [units].
  final WeightUnit unit;
  final List<LiftChange> changes;

  /// Renamed exercises: the new key, and the key its history has.
  final Map<String, String> same;

  /// Workouts that don't count for the best of an exercise, such as after a
  /// typing mistake. See [leftId].
  final Set<String> left;

  /// The unit chosen for an exercise, or null for none. Its weights and best are
  /// kept either way.
  final Map<String, WeightUnit?> units;

  static String leftId(String logId, String key) => '$logId $key';

  /// The key that has the history of [name].
  String keyOf(String name) {
    var key = liftKey(name);
    final seen = {key};
    while (same[key] != null && seen.add(same[key]!)) {
      key = same[key]!;
    }
    return key;
  }

  LiftSetup withUnit(String key, WeightUnit? unit) =>
      _with(units: {...units, keyOf(key): unit});

  LiftSetup withChange(LiftChange change) =>
      _with(changes: [...changes, change]);

  LiftSetup withSame(String newName, String oldName) {
    final to = keyOf(oldName);
    return keyOf(newName) == to
        ? this
        : _with(same: {...same, liftKey(newName): to});
  }

  LiftSetup withLeft(String logId, String key, {required bool left}) => _with(
        left: left
            ? {...this.left, leftId(logId, key)}
            : ({...this.left}..remove(leftId(logId, key))),
      );

  LiftSetup _with({
    Map<String, WeightUnit?>? units,
    List<LiftChange>? changes,
    Map<String, String>? same,
    Set<String>? left,
  }) =>
      LiftSetup(
        unit: unit,
        units: units ?? this.units,
        changes: changes ?? this.changes,
        same: same ?? this.same,
        left: left ?? this.left,
      );

  Map<String, Object?> toJson() => {
        'unit': unit.name,
        'changes': [for (final c in changes) c.toJson()],
        'same': same,
        'left': left.toList(),
        if (units.isNotEmpty)
          'units': {for (final e in units.entries) e.key: e.value?.name ?? _none},
      };
}

/// A new best, and what it did to the working weight.
typedef LiftRecord = ({Weight best, Weight from, Weight to});

/// What is known about one exercise.
class Lift {
  Lift(this.key, this.name);

  final String key;

  /// As it was last written.
  String name;

  /// The weight for the next workout.
  Weight? working;

  /// The heaviest weight with at least the planned reps in one set.
  Weight? best;
  int bestReps = 0;
  Day? bestDay;

  /// The workout the best is from.
  String? bestLog;

  /// What counts as a full set in a workout without a plan: the reps of the
  /// very first set, until it is changed by hand.
  int? plan;

  /// The record that raised [working], until the next change.
  LiftRecord? raise;

  final logs = <LiftLog>[];
}

/// The bests and working weights of all exercises. Nothing here is saved. It is
/// worked out from the history and from what was chosen by hand, in the order
/// it happened, so undoing a workout always gives exactly the right numbers.
class LiftBook {
  LiftBook({this.setup = const LiftSetup(), List<LiftLog> logs = const []}) {
    // An exercise can be in a workout twice, such as once to warm up. That is
    // still one workout.
    final workouts = <String, List<LiftLog>>{};
    for (final log in logs) {
      if (log.sets.isEmpty) continue;
      workouts
          .putIfAbsent(LiftSetup.leftId(log.id, setup.keyOf(log.name)), () => [])
          .add(log);
    }
    // At the same time, a change by hand comes after a workout.
    final events = <(DateTime, int, Object)>[
      for (final w in workouts.values) (w.first.at, 0, w),
      for (final (i, c) in setup.changes.indexed) (c.at, i + 1, c),
    ]..sort((a, b) {
        final byTime = a.$1.compareTo(b.$1);
        return byTime != 0 ? byTime : a.$2.compareTo(b.$2);
      });
    for (final (_, _, event) in events) {
      switch (event) {
        case final List<LiftLog> logs:
          _workout(logs);
        case final LiftChange change:
          _change(change);
      }
    }
  }

  final LiftSetup setup;
  final _lifts = <String, Lift>{};
  final _records = <String, LiftRecord>{};

  /// The unit to show the weights of an exercise in.
  WeightUnit unitOf(String name) =>
      setup.units[setup.keyOf(name)] ?? setup.unit;

  bool hasChoice(String name) => setup.units.containsKey(setup.keyOf(name));

  /// What was chosen for an exercise: a unit, or null for no weight. Without a
  /// choice, it has a weight if it ever had one.
  WeightUnit? choiceOf(String name) {
    final key = setup.keyOf(name);
    return setup.units.containsKey(key)
        ? setup.units[key]
        : _lifts[key]?.working == null
            ? null
            : setup.unit;
  }

  Lift? lift(String name) => _lifts[setup.keyOf(name)];

  /// Exercises done or set up with a weight, by name.
  List<Lift> get all => [
        for (final l in _lifts.values)
          if (l.working != null) l,
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// The new best that the workout [logId] gave, if any.
  LiftRecord? recordOf(String logId, String name) =>
      _records[LiftSetup.leftId(logId, setup.keyOf(name))];

  Lift _lift(String key, String name) =>
      _lifts.putIfAbsent(key, () => Lift(key, name));

  void _change(LiftChange change) {
    final key = setup.keyOf(change.key);
    final lift = _lift(key, change.key);
    if (change.reps case final reps?) lift.plan = reps;
    if (change.weight case final weight?) {
      lift
        ..working = weight
        ..raise = null;
    }
  }

  /// One exercise in one workout.
  void _workout(List<LiftLog> logs) {
    final log = logs.first;
    final key = setup.keyOf(log.name);
    final lift = _lift(key, log.name)
      ..name = log.name
      ..logs.addAll(logs);
    LiftSet? top;
    for (final l in logs) {
      // Sets done without a number of reps say nothing about a best.
      final sets = [
        for (final (i, s) in l.sets.indexed)
          if (!l.quick.contains(i) && s.reps > 0) s,
      ];
      lift.working ??= l.start;
      if (sets.isEmpty) continue;
      final plan = l.plan ?? (lift.plan ??= sets.first.reps);
      for (final set in sets) {
        if (set.weight == null || set.reps < plan) continue;
        if (top == null || set.weight!.isHeavierThan(top.weight!)) top = set;
      }
    }
    if (setup.left.contains(LiftSetup.leftId(log.id, key))) return;
    final weight = top?.weight;
    if (weight == null) return;
    final old = lift.best, working = lift.working;
    if (old != null && !weight.isHeavierThan(old)) return;
    lift
      ..best = weight
      ..bestReps = top!.reps
      ..bestDay = log.day
      ..bestLog = log.id;
    // The very first weight is where to start from.
    if (working == null) {
      lift.working = weight;
      return;
    }
    final raises = weight.isHeavierThan(working);
    // Until there is a best, the working weight is the one to beat.
    if (old == null && !raises) return;
    final record = (
      best: weight,
      from: working,
      to: raises ? working.halfwayTo(weight) : working,
    );
    _records[LiftSetup.leftId(log.id, key)] = record;
    if (raises) {
      lift
        ..working = record.to
        ..raise = record;
    }
  }
}
