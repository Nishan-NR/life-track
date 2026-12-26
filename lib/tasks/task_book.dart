import 'dart:collection';

import '../core/day.dart';
import 'repeat.dart';
import 'task.dart';

const maxHighlights = 3;

/// All to-dos, and which of them belong where on a given date.
///
/// As a list, it has the to-dos that are saved one by one. Days of a repeating
/// to-do that nothing was done to yet are only found through the methods here.
class TaskBook extends UnmodifiableListView<Task> {
  TaskBook(
    super.source, [
    this.repeats = const [],
    this.gone = const [],
    this.extras = const {},
  ]);

  final List<RepeatRule> repeats;

  /// What was dropped or moved off a day once that day had come.
  final List<GoneTask> gone;

  /// To-dos that were added to a day that already was a mission day. They can
  /// add to it, but leaving them never takes the mission day away.
  final Set<String> extras;

  static String _extra(String id, Day day) => '$id|$day';

  bool isExtra(String id, Day day) => extras.contains(_extra(id, day));

  /// The open tasks for [day] that [before] didn't have there.
  List<Task> newFor(Day day, TaskBook before) {
    final known = {for (final t in before.plannedFor(day)) t.id};
    return [
      for (final t in plannedFor(day))
        if (!t.isDone && !known.contains(t.id)) t,
    ];
  }

  TaskBook withExtras(List<Task> tasks) => TaskBook(
        this,
        repeats,
        gone,
        {...extras, for (final t in tasks) _extra(t.id, t.day)},
      );

  TaskBook copy({List<Task>? tasks, List<RepeatRule>? repeats}) =>
      TaskBook(tasks ?? this, repeats ?? this.repeats, gone, extras);

  /// Remembers what [before] had for [today] or an earlier day and this no
  /// longer has, so that dropping or moving a to-do doesn't count as doing it.
  TaskBook rememberingGone(TaskBook before, Day today, {String? except}) {
    final left = {
      for (final t in [...before, ...before.plannedFor(today)])
        if (t.id != except &&
            !t.day.isAfter(today) &&
            find(t.id)?.day != t.day)
          (t.id, t.day): GoneTask(t.id, t.day, t.doneOn),
    };
    final stillGone = [
      for (final g in gone)
        if (!left.containsKey((g.id, g.day)) && find(g.id)?.day != g.day) g,
    ];
    return left.isEmpty && stillGone.length == gone.length
        ? this
        : TaskBook(this, repeats, [...stillGone, ...left.values], extras);
  }

  RepeatRule? ruleOf(Task task) =>
      repeats.where((r) => r.id == task.repeat?.id).firstOrNull;

  Task? find(String id) {
    for (final t in this) {
      if (t.id == id) return t;
    }
    final at = id.lastIndexOf('@');
    if (at < 0) return null;
    final rule =
        repeats.where((r) => r.id == id.substring(0, at)).firstOrNull;
    if (rule == null) return null;
    final day = Day.parse(id.substring(at + 1));
    return rule.covers(day) ? rule.on(day) : null;
  }

  /// Everything planned for [day], done or not.
  List<Task> plannedFor(Day day) {
    final own = {
      for (final t in this)
        if (t.isRepeat) t.id: t,
    };
    return [
      for (final t in this)
        if (t.day == day && !t.isRepeat) t,
      for (final r in repeats)
        if (r.covers(day) && !_isMovedAway(r, day))
          own['${r.id}@$day'] ?? r.on(day)
        // Still shown if it was done before the repeat was stopped.
        else
          ?own['${r.id}@$day'],
    ];
  }

  bool _isMovedAway(RepeatRule rule, Day day) =>
      any((t) => t.repeat == (id: rule.id, day: day) && !t.isRepeat);

  /// Open tasks picked as today's focus.
  List<Task> focusOn(Day today) => [
        for (final t in plannedFor(today))
          if (!t.isDone && t.highlighted) t,
      ];

  /// Other open tasks for today.
  List<Task> openOn(Day today) => [
        for (final t in plannedFor(today))
          if (!t.isDone && !t.highlighted) t,
      ];

  /// Finished tasks to show today: planned for today, or ticked off today.
  List<Task> finishedOn(Day today) => [
        for (final t in this)
          if (t.isDone && (t.day == today || t.doneOn == today)) t,
      ];

  /// Open tasks from earlier days, oldest first. A day of a repeating to-do is
  /// never here, since the next one is already waiting.
  List<Task> toMoveOrDrop(Day today) => [
        for (final t in this)
          if (!t.isDone && !t.isRepeat && t.day.isBefore(today)) t,
      ]..sort((a, b) => a.day.compareTo(b.day));

  bool hasOpenOn(Day day) => plannedFor(day).any((t) => !t.isDone);

  /// Finished highlights count too, so a day never has more than
  /// [maxHighlights] in total.
  bool canHighlightOn(Day day) =>
      where((t) => t.day == day && t.highlighted).length < maxHighlights;

  /// On how many days a repeating to-do was done.
  int daysDone(RepeatRule rule) =>
      where((t) => t.repeat?.id == rule.id && t.isDone).length;

  /// With [task] added, or in place of the one with its id. A day that is just
  /// as its repeat has it doesn't need saving.
  TaskBook withTask(Task task) {
    final plain = ruleOf(task)?.on(task.repeat!.day);
    final isPlain = plain != null &&
        ruleOf(task)!.covers(task.day) &&
        '${plain.toJson()}' == '${task.toJson()}';
    final known = any((t) => t.id == task.id);
    return copy(
      tasks: [
        for (final t in this)
          if (t.id != task.id) t else if (!isPlain) task,
        if (!known && !isPlain) task,
      ],
    );
  }

  TaskBook without(Task task) => copy(
        tasks: [
          for (final t in this)
            if (t.id != task.id) t,
        ],
        repeats: [
          for (final r in repeats)
            r.id == task.repeat?.id
                ? r.withDropped(task.repeat!.day, dropped: true)
                : r,
        ],
      );

  /// Puts back a task that was dropped.
  TaskBook withRestored(Task task) => copy(
        repeats: [
          for (final r in repeats)
            r.id == task.repeat?.id
                ? r.withDropped(task.repeat!.day, dropped: false)
                : r,
        ],
      ).withTask(
        task.highlighted && !canHighlightOn(task.day)
            ? task.withHighlight(false)
            : task,
      );

  /// Changes the repeat of [task] from its day on. Days that are done, and
  /// days that were moved elsewhere, stay as they are.
  TaskBook withLater(
    Task task, {
    required String title,
    required Difficulty difficulty,
    required Day until,
  }) {
    final from = task.repeat!.day;
    final rule = ruleOf(task)!.changedFrom(
      from,
      title: title,
      difficulty: difficulty,
      until: until,
    );
    var next = copy(
      tasks: [
        for (final t in this)
          if (!_isOpenLater(t, rule.id, from) || !t.day.isAfter(until)) t,
      ],
      repeats: [for (final r in repeats) r.id == rule.id ? rule : r],
    );
    for (final t in next.toList()) {
      if (!_isOpenLater(t, rule.id, from)) continue;
      next = next.withTask(
        t.edited(title: title, day: t.day, difficulty: difficulty),
      );
    }
    return next;
  }

  /// Without the day of [task] and later days, except for those already done.
  TaskBook stoppedAt(Task task) {
    final from = task.repeat!.day;
    final kept = [
      for (final t in this)
        if (!_isOpenLater(t, task.repeat!.id, from)) t,
    ];
    return copy(tasks: kept, repeats: [
      for (final r in repeats)
        if (r.id != task.repeat!.id)
          r
        // Kept for as long as there is something to show about it.
        else if (r.start.isBefore(from) ||
            kept.any((t) => t.repeat?.id == r.id))
          r.stoppedBefore(from),
    ]);
  }

  static bool _isOpenLater(Task t, String rule, Day from) =>
      t.isRepeat && t.repeat!.id == rule && !t.isDone && !t.day.isBefore(from);
}
