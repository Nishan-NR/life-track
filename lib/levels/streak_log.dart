import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../data/json_store.dart';
import '../forge/forge_controller.dart';
import '../forge/forge_data.dart';

/// Since when mission days count, and which past days had a workout planned.
///
/// The Forge only knows what is planned from today on, so past days are written
/// down here before the plan can change.
class StreakLog {
  const StreakLog({
    required this.start,
    required this.through,
    this.workouts = const {},
  });

  factory StreakLog.fromJson(Object json) {
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return StreakLog(
        start: Day.parse(data['start'] as String),
        through: Day.parse(data['through'] as String),
        workouts: {
          for (final d in data['workouts'] as List<Object?>)
            Day.parse(d as String),
        },
      );
    } on TypeError catch (e) {
      throw FormatException('The saved streak has an unexpected shape: $e');
    }
  }

  static const _collection = 'streak_log';
  static const _version = 1;

  final Day start;

  /// The last day that is written down.
  final Day through;

  /// Days up to [through] with a workout planned and not finished.
  final Set<Day> workouts;

  /// Written down up to the day before [today].
  StreakLog upTo(Day today, ForgeData forge) {
    if (!through.isBefore(today.addDays(-1))) return this;
    return StreakLog(
      start: start,
      through: today.addDays(-1),
      workouts: {
        ...workouts,
        for (var d = through.addDays(1); d.isBefore(today); d = d.addDays(1))
          if (_hadWorkout(d, forge)) d,
      },
    );
  }

  bool hadWorkout(Day day, ForgeData forge) =>
      day.isAfter(through) ? _hadWorkout(day, forge) : workouts.contains(day);

  static bool _hadWorkout(Day day, ForgeData forge) =>
      forge.plannedOn(day, day).isNotEmpty;

  /// Null before the first start with this feature. Throws a [FormatException]
  /// if it cannot be read.
  static Future<StreakLog?> load(JsonStore store) async {
    final json = await store.read(_collection);
    return json == null ? null : StreakLog.fromJson(json);
  }

  Future<void> save(JsonStore store) => store.write(_collection, {
        'version': _version,
        'start': '$start',
        'through': '$through',
        'workouts': [for (final d in workouts) '$d'],
      });
}

/// Keeps the log up to date, and starts it on the day of the update.
final streakLogProvider = FutureProvider<StreakLog>((ref) async {
  final store = ref.watch(jsonStoreProvider);
  final today = ref.watch(todayProvider);
  final forge = await ref.watch(forgeProvider.future);
  final saved = await StreakLog.load(store);
  final log = (saved ?? StreakLog(start: today, through: today.addDays(-1)))
      .upTo(today, forge);
  if (!identical(log, saved)) {
    try {
      await log.save(store);
    } catch (e) {
      // It is worked out again next time.
      debugPrint('Saving the streak log failed: $e');
    }
  }
  return log;
});
