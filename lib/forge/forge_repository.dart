import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/json_store.dart';
import 'forge_data.dart';
import 'session.dart';
import 'workout.dart';
import 'workout_loop.dart';

/// Saves the plan, the started workout and each finished one on their own, so
/// ticking a set never rewrites the history.
class ForgeRepository {
  const ForgeRepository(this._store);

  static const _plan = 'forge';
  static const _session = 'forge_session';
  static const _history = 'forge_history/';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<ForgeData> load() async {
    final plan = await _store.read(_plan);
    final session = await _store.read(_session);
    final history = await _loadHistory();
    return _checked(() => ForgeData(
          plan: plan == null ? const ForgePlan() : _planFrom(plan),
          session: session == null
              ? null
              : WorkoutSession.fromJson(_versioned(session)),
          history: history,
        ));
  }

  Future<List<FinishedWorkout>> _loadHistory() async {
    final saved = await _store.readAll(_history);
    return _checked(() => [
          for (final h in saved.values) FinishedWorkout.fromJson(_versioned(h)),
        ]..sort((a, b) {
            final byDay = b.day.compareTo(a.day);
            return byDay != 0
                ? byDay
                : b.session.startedAt.compareTo(a.session.startedAt);
          }));
  }

  static ForgePlan _planFrom(Object json) {
    final data = _versioned(json);
    return ForgePlan(
      workouts: [
        for (final w in data['workouts'] as List<Object?>)
          Workout.fromJson(w as Map<String, Object?>),
      ],
      loop: switch (data['loop']) {
        null => null,
        final loop => WorkoutLoop.fromJson(loop as Map<String, Object?>),
      },
      once: [
        for (final o in data['once'] as List<Object?>)
          OneOff.fromJson(o as Map<String, Object?>),
      ],
    );
  }

  static Map<String, Object?> _versioned(Object? json) {
    final data = json as Map<String, Object?>;
    if (data['version'] != _version) {
      throw FormatException('Unknown version: ${data['version']}');
    }
    return data;
  }

  static T _checked<T>(T Function() read) {
    try {
      return read();
    } on TypeError catch (e) {
      throw FormatException('Saved workouts have an unexpected shape: $e');
    }
  }

  Future<void> savePlan(ForgePlan plan) => _store.write(_plan, {
        'version': _version,
        'workouts': [for (final w in plan.workouts) w.toJson()],
        'loop': ?plan.loop?.toJson(),
        'once': [for (final o in plan.once) o.toJson()],
      });

  Future<void> saveSession(WorkoutSession? session) => session == null
      ? _store.remove(_session)
      : _store.write(_session, {'version': _version, ...session.toJson()});

  Future<void> saveFinished(FinishedWorkout finished) => _store.write(
        '$_history${finished.session.id}',
        {'version': _version, ...finished.toJson()},
      );

  Future<void> removeFinished(String id) => _store.remove('$_history$id');
}

final forgeRepositoryProvider =
    Provider((ref) => ForgeRepository(ref.watch(jsonStoreProvider)));
