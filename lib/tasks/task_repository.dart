import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/json_store.dart';
import 'repeat.dart';
import 'task.dart';
import 'task_book.dart';

class TaskRepository {
  const TaskRepository(this._store);

  static const _collection = 'tasks';
  static const _version = 1;

  /// Used once there is a repeating to-do, so that an older version of the app
  /// can't open the tasks and lose it.
  static const _versionWithRepeats = 2;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read, so that
  /// callers never mistake damaged data for an empty list and overwrite it.
  Future<TaskBook> load() async {
    final json = await _store.read(_collection);
    if (json == null) return TaskBook([]);
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version &&
          data['version'] != _versionWithRepeats) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return TaskBook(
        [
          for (final item in data['items'] as List<Object?>)
            Task.fromJson(item as Map<String, Object?>),
        ],
        [
          for (final item in data['repeats'] as List<Object?>? ?? const [])
            RepeatRule.fromJson(item as Map<String, Object?>),
        ],
        [
          for (final item in data['gone'] as List<Object?>? ?? const [])
            GoneTask.fromJson(item as Map<String, Object?>),
        ],
        {
          for (final e in data['extras'] as List<Object?>? ?? const [])
            e as String,
        },
      );
    } on TypeError catch (e) {
      throw FormatException('Saved tasks have an unexpected shape: $e');
    }
  }

  Future<void> save(List<Task> tasks) {
    final TaskBook(:repeats, :gone, :extras) =
        tasks is TaskBook ? tasks : TaskBook(tasks);
    return _store.write(_collection, {
      'version': repeats.isEmpty ? _version : _versionWithRepeats,
      'items': [for (final t in tasks) t.toJson()],
      if (repeats.isNotEmpty)
        'repeats': [for (final r in repeats) r.toJson()],
      if (gone.isNotEmpty) 'gone': [for (final g in gone) g.toJson()],
      if (extras.isNotEmpty) 'extras': extras.toList(),
    });
  }
}

final taskRepositoryProvider =
    Provider((ref) => TaskRepository(ref.watch(jsonStoreProvider)));
