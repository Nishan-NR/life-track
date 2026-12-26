import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/xp.dart';
import '../levels/xp_repository.dart';
import 'repeat.dart';
import 'task.dart';
import 'task_book.dart';
import 'task_repository.dart';

final tasksProvider =
    AsyncNotifierProvider<TasksController, TaskBook>(TasksController.new);

/// All changes to tasks go through here.
///
/// A change shows on screen only once it is saved. If saving fails, the
/// returned future fails and the tasks stay as they were.
class TasksController extends AsyncNotifier<TaskBook> {
  Future<void> _lastChange = Future.value();

  @override
  Future<TaskBook> build() => ref.watch(taskRepositoryProvider).load();

  /// With an [until], it comes back every day up to and including that day.
  Future<void> add(
    String title,
    Day day, {
    Difficulty difficulty = Difficulty.medium,
    Day? until,
  }) {
    if (until != null) {
      final rule = RepeatRule(
        id: _newId(),
        until: until,
        versions: [RepeatVersion(day, title.trim(), difficulty)],
      );
      return _change(
        (book) => book.copy(repeats: [...book.repeats, rule]),
      );
    }
    final task = Task(
      id: _newId(),
      title: title.trim(),
      day: day,
      difficulty: difficulty,
    );
    return _change((book) => book.withTask(task));
  }

  /// Ticks or unticks a task. Does nothing if it already is as asked, so a
  /// second tap is harmless. Returns the XP this gave, or null if it gave none.
  Future<XpAward?> setDone(String id, {required bool done}) async {
    final today = ref.read(todayProvider);
    XpAward? award;
    await _change((book) async {
      final task = book.find(id);
      if (task == null || task.isDone == done) return book;
      if (done && !task.doneBeforeXp) {
        final ledger = await ref.read(xpRepositoryProvider).loadReadable();
        award = ledger.forTask(task.difficulty, today);
      }
      return book.withTask(done ? task.asDone(today, award) : task.asOpen());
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

  /// Makes an open task come back every day from [from] until [until]. If it is
  /// planned for [from], that day keeps its star.
  Future<void> repeat(
    String id, {
    required String title,
    required Difficulty difficulty,
    required Day from,
    required Day until,
  }) {
    String? renamed;
    return _change((book) {
        final task = book.find(id);
        if (task == null || task.isDone || task.isRepeat) return book;
        final rule = RepeatRule(
          id: _newId(),
          until: until,
          versions: [RepeatVersion(from, title.trim(), difficulty)],
        );
        final next =
            book.without(task).copy(repeats: [...book.repeats, rule]);
        if (task.day != from) return next;
        // The task is still there today, only under another id.
        renamed = task.id;
        return next.withTask(rule.on(from).withHighlight(task.highlighted));
      }, except: () => renamed);
  }

  /// Changes one day of a repeating to-do and all later ones.
  Future<void> editLater(
    String id, {
    required String title,
    required Difficulty difficulty,
    required Day until,
  }) =>
      _change((book) {
        final task = book.find(id);
        if (task == null || !task.isRepeat || until.isBefore(task.day)) {
          return book;
        }
        return book.withLater(
          task,
          title: title.trim(),
          difficulty: difficulty,
          until: until,
        );
      });

  /// Drops one day of a repeating to-do and all later ones. Days that are done
  /// stay. Returns what to pass to [undoStop].
  Future<StoppedRepeat?> stopRepeat(String id) async {
    StoppedRepeat? stopped;
    await _change((book) {
      final task = book.find(id);
      if (task == null || !task.isRepeat) return book;
      final next = book.stoppedAt(task);
      stopped = StoppedRepeat._(
        book.ruleOf(task)!,
        [
          for (final t in book)
            if (!next.any((n) => n.id == t.id)) t,
        ],
      );
      return next;
    });
    return stopped;
  }

  Future<void> undoStop(StoppedRepeat stopped) => _change((book) {
        final rule = stopped._rule;
        var next = book.copy(repeats: [
          for (final r in book.repeats)
            if (r.id == rule.id) rule else r,
          if (!book.repeats.any((r) => r.id == rule.id)) rule,
        ]);
        for (final t in stopped._tasks) {
          if (!next.any((n) => n.id == t.id)) next = next.withRestored(t);
        }
        return next;
      });

  /// Drops a task, or one day of a repeating to-do. XP it gave is kept.
  Future<void> drop(String id) => _change((book) async {
        final task = book.find(id);
        if (task == null) return book;
        await ref.read(xpRepositoryProvider).keepTask(task);
        return book.without(task);
      });

  /// Puts back a dropped task.
  Future<void> restore(Task task) => _change((book) => book.withRestored(task));

  Future<void> _update(String id, Task Function(Task, TaskBook) update) =>
      _change((book) {
        final task = book.find(id);
        return task == null ? book : book.withTask(update(task, book));
      });

  /// Runs changes one after another, so quick taps cannot overwrite each other.
  ///
  /// The task with the id from [except] isn't remembered as gone.
  Future<void> _change(
    FutureOr<TaskBook> Function(TaskBook) change, {
    String? Function()? except,
  }) {
    final result = _lastChange.then((_) async {
      final before = await future;
      final changed = await change(before);
      final today = ref.read(todayProvider);
      var next = changed.rememberingGone(before, today, except: except?.call());
      final added = next.newFor(today, before);
      if (added.isNotEmpty) {
        final ledger = await ref.read(xpRepositoryProvider).loadReadable();
        if (ledger.days?.isMissionDay(today) ?? false) {
          next = next.withExtras(added);
        }
      }
      await ref.read(taskRepositoryProvider).save(next);
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0x7fffffff)}';
}

/// A repeating to-do as it was before it was stopped.
class StoppedRepeat {
  const StoppedRepeat._(this._rule, this._tasks);

  final RepeatRule _rule;

  /// Later days that had something of their own, such as a star.
  final List<Task> _tasks;
}
