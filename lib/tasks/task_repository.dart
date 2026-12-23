import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/json_store.dart';
import 'task.dart';

class TaskRepository {
  const TaskRepository(this._store);

  static const _collection = 'tasks';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read, so that
  /// callers never mistake damaged data for an empty list and overwrite it.
  Future<List<Task>> load() async {
    final json = await _store.read(_collection);
    if (json == null) return [];
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return [
        for (final item in data['items'] as List<Object?>)
          Task.fromJson(item as Map<String, Object?>),
      ];
    } on TypeError catch (e) {
      throw FormatException('Saved tasks have an unexpected shape: $e');
    }
  }

  Future<void> save(List<Task> tasks) => _store.write(_collection, {
        'version': _version,
        'items': [for (final t in tasks) t.toJson()],
      });
}

final taskRepositoryProvider =
    Provider((ref) => TaskRepository(ref.watch(jsonStoreProvider)));
