import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/json_store.dart';
import 'activity.dart';

/// Saves the setup, the started workout and each finished one on their own.
/// A finished one is removed only to undo Finish right away.
class ActivityRepository {
  const ActivityRepository(this._store);

  static const _setup = 'activities';
  static const _session = 'activity_session';
  static const _logs = 'activity_log/';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<ActivityData> load() async {
    final setup = await _store.read(_setup);
    final session = await _store.read(_session);
    final logs = await _store.readAll(_logs);
    try {
      return ActivityData(
        setup: setup == null
            ? const ActivitySetup()
            : ActivitySetup.fromJson(_versioned(setup)),
        session: session == null
            ? null
            : ActivitySession.fromJson(_versioned(session)),
        logs: [
          for (final log in logs.values) ActivityLog.fromJson(_versioned(log)),
        ]..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      );
    } on TypeError catch (e) {
      throw FormatException('Saved workouts have an unexpected shape: $e');
    }
  }

  static Map<String, Object?> _versioned(Object? json) {
    final data = json as Map<String, Object?>;
    if (data['version'] != _version) {
      throw FormatException('Unknown version: ${data['version']}');
    }
    return data;
  }

  Future<void> saveSetup(ActivitySetup setup) =>
      _store.write(_setup, {'version': _version, ...setup.toJson()});

  Future<void> saveSession(ActivitySession? session) => session == null
      ? _store.remove(_session)
      : _store.write(_session, {'version': _version, ...session.toJson()});

  Future<void> saveLog(ActivityLog log) =>
      _store.write('$_logs${log.id}', {'version': _version, ...log.toJson()});

  Future<void> removeLog(String id) => _store.remove('$_logs$id');
}

final activityRepositoryProvider =
    Provider((ref) => ActivityRepository(ref.watch(jsonStoreProvider)));
