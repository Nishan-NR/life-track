import '../core/day.dart';
import 'weight.dart';

class Exercise {
  const Exercise({
    required this.name,
    required this.sets,
    required this.amount,
    this.timed = false,
    this.weight = '',
    this.weighted,
    this.rest,
  });

  factory Exercise.fromJson(Map<String, Object?> json) {
    final exercise = Exercise(
      name: json['name'] as String,
      sets: json['sets'] as int,
      amount: json['amount'] as int,
      timed: json['timed'] as bool? ?? false,
      weight: json['weight'] as String? ?? '',
      weighted: json['weighted'] as bool?,
      rest: json['rest'] as int?,
    );
    if (exercise.sets < 1 || exercise.sets > mostSets) {
      throw FormatException('Not a number of sets', '${exercise.sets}');
    }
    return exercise;
  }

  static const mostSets = 20;

  final String name;
  final int sets;

  /// Reps in each set, or seconds if [timed].
  final int amount;
  final bool timed;

  /// A note in the user's own words, such as "20 kg" or "the blue band".
  final String weight;

  /// Whether each set has a weight to type. Null if that was never chosen, as in
  /// workouts saved before weights were added.
  final bool? weighted;

  /// The weight in the note, if it can only mean one thing.
  Weight? get noteWeight => Weight.fromNote(weight);

  /// Sets that are measured in seconds have no weight to type.
  bool get usesWeight => !timed && (weighted ?? noteWeight != null);

  /// Seconds to rest after a set, if any.
  final int? rest;

  String get summary => [
        '$sets x $amount ${timed ? 's' : 'reps'}',
        if (weight.isNotEmpty) weight,
        if (rest != null) '$rest s rest',
      ].join(', ');

  Map<String, Object?> toJson() => {
        'name': name,
        'sets': sets,
        'amount': amount,
        if (timed) 'timed': true,
        if (weight.isNotEmpty) 'weight': weight,
        'weighted': ?weighted,
        'rest': ?rest,
      };
}

class Workout {
  Workout({
    required this.id,
    required this.name,
    required List<Exercise> exercises,
  }) : exercises = List.unmodifiable(exercises);

  factory Workout.fromJson(Map<String, Object?> json) => Workout(
        id: json['id'] as String,
        name: json['name'] as String,
        exercises: [
          for (final e in json['exercises'] as List<Object?>)
            Exercise.fromJson(e as Map<String, Object?>),
        ],
      );

  final String id;
  final String name;
  final List<Exercise> exercises;

  String get size =>
      exercises.length == 1 ? '1 exercise' : '${exercises.length} exercises';

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'exercises': [for (final e in exercises) e.toJson()],
      };
}

/// A workout planned once, for one date.
class OneOff {
  const OneOff({required this.id, required this.workoutId, required this.day});

  factory OneOff.fromJson(Map<String, Object?> json) => OneOff(
        id: json['id'] as String,
        workoutId: json['workout'] as String,
        day: Day.parse(json['day'] as String),
      );

  final String id;
  final String workoutId;
  final Day day;

  Map<String, Object?> toJson() =>
      {'id': id, 'workout': workoutId, 'day': '$day'};
}

/// Where a started workout came from. All null if it was started by itself.
class WorkoutSource {
  const WorkoutSource.free()
      : once = null,
        loopDay = null,
        slotId = null;
  const WorkoutSource.once(OneOff this.once)
      : loopDay = null,
        slotId = null;
  const WorkoutSource.loop(Day this.loopDay, {this.slotId}) : once = null;

  factory WorkoutSource.fromJson(Map<String, Object?> json) {
    if (json['once'] case final Map<String, Object?> once) {
      return WorkoutSource.once(OneOff.fromJson(once));
    }
    if (json['loopDay'] case final String day) {
      return WorkoutSource.loop(Day.parse(day), slotId: json['slot'] as String?);
    }
    return const WorkoutSource.free();
  }

  final OneOff? once;

  /// The day the loop offered it.
  final Day? loopDay;

  /// Its place in an ordered loop.
  final String? slotId;

  Map<String, Object?> toJson() => {
        'once': ?once?.toJson(),
        if (loopDay != null) 'loopDay': '$loopDay',
        'slot': ?slotId,
      };
}

class PlannedWorkout {
  const PlannedWorkout(this.workout, this.source);

  final Workout workout;
  final WorkoutSource source;
}
