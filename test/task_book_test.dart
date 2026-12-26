import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = Day(2026, 12, 22);
  Task task(String id, int offset, {bool star = false, int? done}) => Task(
        id: id,
        title: id,
        day: today.addDays(offset),
        highlighted: star,
        doneOn: done == null ? null : today.addDays(done),
      );
  List<String> ids(List<Task> tasks) => [for (final t in tasks) t.id];

  test('sorts tasks into the right place for today', () {
    final tasks = TaskBook([
      task('yesterday', -1),
      task('last week', -7),
      task('focus', 0, star: true),
      task('today', 0),
      task('done today', 0, done: 0),
      task('old, finished today', -3, done: 0),
      task('old, finished then', -3, done: -3),
      task('tomorrow', 1),
    ]);
    expect(ids(tasks.focusOn(today)), ['focus']);
    expect(ids(tasks.openOn(today)), ['today']);
    expect(ids(tasks.finishedOn(today)), ['done today', 'old, finished today']);
    expect(ids(tasks.toMoveOrDrop(today)), ['last week', 'yesterday']);
  });

  test('a future task appears only when its date comes', () {
    final tasks = TaskBook([task('dentist', 10)]);
    final before = today.addDays(9), on = today.addDays(10);
    expect(tasks.openOn(before), isEmpty);
    expect(tasks.toMoveOrDrop(before), isEmpty);
    expect(ids(tasks.plannedFor(on)), ['dentist']);
    expect(ids(tasks.openOn(on)), ['dentist']);
    expect(tasks.openOn(on.addDays(1)), isEmpty);
    expect(ids(tasks.toMoveOrDrop(on.addDays(1))), ['dentist']);
  });

  test('allows three highlights a day, counting finished ones', () {
    final two = TaskBook([task('a', 0, star: true), task('b', 0, star: true, done: 0)]);
    expect(two.canHighlightOn(today), isTrue);
    final three = TaskBook([...two, task('c', 0, star: true)]);
    expect(three.canHighlightOn(today), isFalse);
    expect(three.canHighlightOn(today.addDays(1)), isTrue);
  });

  test('moving a task clears its highlight, renaming keeps it', () {
    final t = task('a', 0, star: true);
    expect(t.edited(title: 'b', day: today).highlighted, isTrue);
    expect(t.edited(title: 'a', day: today.addDays(1)).highlighted, isFalse);
  });
}
