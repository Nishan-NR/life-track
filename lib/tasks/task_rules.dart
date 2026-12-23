import '../core/day.dart';
import 'task.dart';

const maxHighlights = 3;

/// Which tasks belong where on a given date.
extension TaskRules on List<Task> {
  /// Open tasks picked as today's focus.
  List<Task> focusOn(Day today) => [
        for (final t in this)
          if (!t.isDone && t.day == today && t.highlighted) t,
      ];

  /// Other open tasks for today.
  List<Task> openOn(Day today) => [
        for (final t in this)
          if (!t.isDone && t.day == today && !t.highlighted) t,
      ];

  /// Finished tasks to show today: planned for today, or ticked off today.
  List<Task> finishedOn(Day today) => [
        for (final t in this)
          if (t.isDone && (t.day == today || t.doneOn == today)) t,
      ];

  /// Open tasks from earlier days, oldest first.
  List<Task> toMoveOrDrop(Day today) => [
        for (final t in this)
          if (!t.isDone && t.day.isBefore(today)) t,
      ]..sort((a, b) => a.day.compareTo(b.day));

  /// Everything planned for [day], for the calendar.
  List<Task> plannedFor(Day day) => [
        for (final t in this)
          if (t.day == day) t,
      ];

  Set<Day> get daysWithOpenTasks => {
        for (final t in this)
          if (!t.isDone) t.day,
      };

  /// Finished highlights count too, so a day never has more than
  /// [maxHighlights] in total.
  bool canHighlightOn(Day day) =>
      where((t) => t.day == day && t.highlighted).length < maxHighlights;
}
