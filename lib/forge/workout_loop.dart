import '../core/day.dart';

/// One place in an ordered loop. Its [id] stays the same when the loop is
/// reordered, so the loop can go on from where it was.
class LoopSlot {
  const LoopSlot(this.id, this.workoutId);

  final String id;

  /// Null for a rest day.
  final String? workoutId;

  bool get isRest => workoutId == null;
}

/// Workouts that repeat, in one of two ways.
///
/// In order: the workout at [index] waits until it is done or skipped, however
/// many days that takes. A rest day passes by itself. By weekday: each weekday
/// has its own workout or is a rest day, and a missed day is simply left.
class WorkoutLoop {
  WorkoutLoop._({
    required this.slots,
    required this.weekdays,
    required this.index,
    required this.since,
    this.paused = false,
    this.skippedOn,
  });

  /// Starts at the first slot on [start].
  factory WorkoutLoop.ordered(List<LoopSlot> slots, Day start) => WorkoutLoop._(
        slots: List.unmodifiable(slots),
        weekdays: null,
        index: 0,
        since: start,
      );

  /// [weekdays] maps [DateTime.monday] to [DateTime.sunday] to workout ids.
  /// Days left out are rest days.
  factory WorkoutLoop.weekly(Map<int, String> weekdays, Day start) =>
      WorkoutLoop._(
        slots: const [],
        weekdays: Map.unmodifiable(weekdays),
        index: 0,
        since: start,
      );

  factory WorkoutLoop.fromJson(Map<String, Object?> json) {
    final weekdays = json['weekdays'] as Map<String, Object?>?;
    final loop = WorkoutLoop._(
      slots: [
        for (final s in json['slots'] as List<Object?>? ?? const [])
          if (s case final Map<String, Object?> slot)
            LoopSlot(slot['id'] as String, slot['workout'] as String?)
          else
            throw FormatException('Not a loop slot', '$s'),
      ],
      weekdays: weekdays == null
          ? null
          : {
              for (final MapEntry(:key, :value) in weekdays.entries)
                int.parse(key): value as String,
            },
      index: json['index'] as int? ?? 0,
      since: Day.parse(json['since'] as String),
      paused: json['paused'] as bool? ?? false,
      skippedOn: switch (json['skippedOn'] as String?) {
        null => null,
        final day => Day.parse(day),
      },
    );
    final fits = loop.isWeekly ||
        loop.index >= 0 && loop.index < loop.slots.length;
    if (!loop.hasWorkouts || !fits) {
      throw const FormatException('The saved loop makes no sense');
    }
    return loop;
  }

  final List<LoopSlot> slots;

  /// Null in an ordered loop.
  final Map<int, String>? weekdays;

  /// The current slot.
  final int index;

  /// The first day of the current slot. It can be tomorrow, once today's
  /// workout is done.
  final Day since;
  final bool paused;

  /// In a weekday plan, the day that was skipped last.
  final Day? skippedOn;

  bool get isWeekly => weekdays != null;

  bool get hasWorkouts => isWeekly
      ? weekdays!.isNotEmpty
      : slots.any((s) => !s.isRest);

  Iterable<String> get workoutIds =>
      isWeekly ? weekdays!.values : [for (final s in slots) ?s.workoutId];

  /// The same loop, with rest days before [today] behind it.
  WorkoutLoop at(Day today) {
    if (isWeekly || paused) return this;
    var i = index, day = since;
    while (slots[i].isRest && day.isBefore(today)) {
      i = (i + 1) % slots.length;
      day = day.addDays(1);
    }
    return i == index && day == since ? this : _with(index: i, since: day);
  }

  /// What is planned for [day], which is [today] or later. It assumes that each
  /// workout before it gets done on its day. Null if there is no plan, not even
  /// to rest.
  LoopSlot? slotOn(Day day, Day today) {
    if (paused) return null;
    if (weekdays case final weekdays?) {
      return day == skippedOn ? null : LoopSlot('', weekdays[day.weekday]);
    }
    final now = at(today);
    final start = now.since.isBefore(today) ? today : now.since;
    return day.isBefore(start)
        ? null
        : slots[(now.index + start.daysUntil(day)) % slots.length];
  }

  /// Call when the workout in [slotId] is finished on [day]. The next slot
  /// starts the day after. Calling it again changes nothing.
  WorkoutLoop finished(String slotId, Day day) =>
      isWeekly || slots[index].id != slotId || since.isAfter(day)
          ? this
          : _with(index: (index + 1) % slots.length, since: day.addDays(1));

  /// Undoes [finished], if nothing changed since.
  WorkoutLoop unfinished(String slotId, Day day) {
    if (isWeekly) return this;
    final before = (index - 1) % slots.length;
    return slots[before].id == slotId && since == day.addDays(1)
        ? _with(index: before, since: day)
        : this;
  }

  /// Goes past today's workout. In an ordered loop the next slot takes its
  /// place today.
  WorkoutLoop skipped(Day today) {
    if (isWeekly) return _with(skippedOn: today);
    final now = at(today);
    return now._with(index: (now.index + 1) % slots.length, since: today);
  }

  WorkoutLoop asPaused(Day today) => at(today)._with(paused: true);

  WorkoutLoop asResumed(Day today) {
    final now = _with(paused: false);
    return !isWeekly && slots[index].isRest && since.isBefore(today)
        ? now._with(since: today)
        : now;
  }

  /// An ordered loop with other [slots]. It goes on from the current slot, or
  /// from the next one that is still there.
  WorkoutLoop withSlots(List<LoopSlot> slots, Day today) {
    final now = at(today);
    for (var k = 0; k < now.slots.length; k++) {
      final id = now.slots[(now.index + k) % now.slots.length].id;
      final i = slots.indexWhere((s) => s.id == id);
      if (i < 0) continue;
      return WorkoutLoop._(
        slots: List.unmodifiable(slots),
        weekdays: null,
        index: i,
        since: k == 0 || now.since.isAfter(today) ? now.since : today,
        paused: paused,
      );
    }
    final start = now.since.isAfter(today) ? now.since : today;
    final fresh = WorkoutLoop.ordered(slots, start);
    return paused ? fresh._with(paused: true) : fresh;
  }

  WorkoutLoop withWeekdays(Map<int, String> weekdays) => WorkoutLoop._(
        slots: const [],
        weekdays: Map.unmodifiable(weekdays),
        index: 0,
        since: since,
        paused: paused,
        skippedOn: skippedOn,
      );

  /// Without a deleted workout, or null if none is left.
  WorkoutLoop? withoutWorkout(String id, Day today) {
    if (!workoutIds.contains(id)) return this;
    if (workoutIds.every((w) => w == id)) return null;
    return isWeekly
        ? withWeekdays({
            for (final MapEntry(:key, :value) in weekdays!.entries)
              if (value != id) key: value,
          })
        : withSlots([
            for (final s in slots)
              if (s.workoutId != id) s,
          ], today);
  }

  WorkoutLoop _with({int? index, Day? since, bool? paused, Day? skippedOn}) =>
      WorkoutLoop._(
        slots: slots,
        weekdays: weekdays,
        index: index ?? this.index,
        since: since ?? this.since,
        paused: paused ?? this.paused,
        skippedOn: skippedOn ?? this.skippedOn,
      );

  Map<String, Object?> toJson() => {
        if (weekdays case final weekdays?)
          'weekdays': {
            for (final MapEntry(:key, :value) in weekdays.entries) '$key': value,
          }
        else
          'slots': [
            for (final s in slots) {'id': s.id, 'workout': ?s.workoutId},
          ],
        'index': index,
        'since': '$since',
        if (paused) 'paused': true,
        if (skippedOn != null) 'skippedOn': '$skippedOn',
      };
}
