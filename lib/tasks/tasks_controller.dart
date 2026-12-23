import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/xp.dart';
import '../levels/xp_repository.dart';
import 'task.dart';
import 'task_repository.dart';
import 'task_rules.dart';

final tasksProvider =
    AsyncNotifierProvider<TasksController, List<Task>>(TasksController.new);

/// All changes to tasks go through here.
///
/// A change shows on screen only once it is saved. If saving fails, the
/// returned future fails and the tasks stay as they were.
class TasksController extends AsyncNotifier<List<Task>> {
  Future<void> _lastChange = Future.value();

  @override
  Future<List<Task>> build() => ref.watch(taskRepositoryProvider).load();

  Future<void> add(
    String title,
    Day day, {
    Difficulty difficulty = Difficulty.medium,
  }) {
    final task = Task(
      id: _newId(),
      title: title.trim(),
      day: day,
      difficulty: difficulty,
    );
    return _change((tasks) => [...tasks, task]);
  }

  /// Returns the XP this gave, or null if it gave none, such as when unticking.
  Future<XpAward?> toggleDone(String id) async {
    final today = ref.read(todayProvider);
    XpAward? award;
    await _change((tasks) async {
      final task = tasks.where((t) => t.id == id).firstOrNull;
      if (task == null) return tasks;
      if (!task.isDone && !task.doneBeforeXp) {
        final ledger = await ref.read(xpRepositoryProvider).loadReadable();
        award = ledger.forTask(task.difficulty, today);
      }
      final next = task.isDone ? task.asOpen() : task.asDone(today, award);
      return [for (final t in tasks) t.id == id ? next : t];
    });
    return award;
  }

  /// Does nothing if the day already has [maxHighlights] highlights.
  Future<void> toggleHighlight(String id) => _update(
        id,
        (t, tasks) => t.highlighted || tasks.canHighlightOn(t.day)
            ? t.withHighlight(!t.highlighted)
            : t,
      );

  /// Without a [difficulty], it stays as it is.
  Future<void> edit(
    String id, {
    required String title,
    required Day day,
    Difficulty? difficulty,
  }) =>
      _update(
        id,
        (t, _) => t.edited(
          title: title.trim(),
          day: day,
          difficulty: difficulty,
        ),
      );

  /// XP the task gave is kept.
  Future<void> drop(String id) => _change((tasks) async {
        for (final t in tasks.where((t) => t.id == id)) {
          await ref.read(xpRepositoryProvider).keepTask(t);
        }
        return [
          for (final t in tasks)
            if (t.id != id) t,
        ];
      });

  /// Puts back a dropped task.
  Future<void> restore(Task task) => _change(
        (tasks) => [
          ...tasks,
          task.highlighted && !tasks.canHighlightOn(task.day)
              ? task.withHighlight(false)
              : task,
        ],
      );

  Future<void> _update(String id, Task Function(Task, List<Task>) update) =>
      _change(
        (tasks) => [
          for (final t in tasks) t.id == id ? update(t, tasks) : t,
        ],
      );

  /// Runs changes one after another, so quick taps cannot overwrite each other.
  Future<void> _change(FutureOr<List<Task>> Function(List<Task>) change) {
    final result = _lastChange.then((_) async {
      final next = await change(await future);
      await ref.read(taskRepositoryProvider).save(next);
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0x7fffffff)}';
}
