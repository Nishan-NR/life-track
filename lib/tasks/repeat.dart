import '../core/day.dart';
import 'task.dart';

/// A to-do that comes back every day until a last day.
///
/// Only the rule is saved. A day is worked out from it when needed, and is
/// saved as a [Task] of its own once something about that day differs, such as
/// being done.
class RepeatRule {
  RepeatRule({
    required this.id,
    required this.until,
    required this.versions,
    this.dropped = const {},
  }) {
    if (versions.isEmpty) throw const FormatException('A repeat has no start');
    for (var i = 1; i < versions.length; i++) {
      if (!versions[i - 1].from.isBefore(versions[i].from)) {
        throw const FormatException('The versions of a repeat are out of order');
      }
    }
  }

  factory RepeatRule.fromJson(Map<String, Object?> json) => RepeatRule(
        id: json['id'] as String,
        until: Day.parse(json['until'] as String),
        versions: [
          for (final v in json['versions'] as List<Object?>)
            RepeatVersion.fromJson(v as Map<String, Object?>),
        ],
        dropped: {
          for (final d in json['dropped'] as List<Object?>? ?? const [])
            Day.parse(d as String),
        },
      );

  final String id;

  /// The last day, which is included.
  final Day until;

  /// What the to-do is called from which day on, oldest first. Changing "this
  /// and later days" adds one, so that earlier days stay as they were.
  final List<RepeatVersion> versions;

  /// Days that were dropped one by one.
  final Set<Day> dropped;

  Day get start => versions.first.from;

  bool covers(Day day) =>
      !day.isBefore(start) && !day.isAfter(until) && !dropped.contains(day);

  /// The to-do on [day] as the rule has it, before anything was done to it.
  Task on(Day day) {
    final version = versions.lastWhere(
      (v) => !v.from.isAfter(day),
      orElse: () => versions.first,
    );
    return Task(
      id: '$id@$day',
      title: version.title,
      difficulty: version.difficulty,
      day: day,
      repeat: (id: id, day: day),
    );
  }

  /// With new details from [day] on, and a new last day.
  RepeatRule changedFrom(
    Day day, {
    required String title,
    required Difficulty difficulty,
    required Day until,
  }) =>
      RepeatRule(
        id: id,
        until: until,
        versions: [
          for (final v in versions)
            if (v.from.isBefore(day)) v,
          RepeatVersion(day, title, difficulty),
        ],
        dropped: dropped,
      );

  /// Without [day] and everything after it.
  RepeatRule stoppedBefore(Day day) => RepeatRule(
        id: id,
        until: day.addDays(-1),
        versions: versions,
        dropped: dropped,
      );

  RepeatRule withDropped(Day day, {required bool dropped}) => RepeatRule(
        id: id,
        until: until,
        versions: versions,
        dropped: dropped ? {...this.dropped, day} : ({...this.dropped}..remove(day)),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'until': '$until',
        'versions': [for (final v in versions) v.toJson()],
        if (dropped.isNotEmpty) 'dropped': [for (final d in dropped) '$d'],
      };
}

class RepeatVersion {
  const RepeatVersion(this.from, this.title, this.difficulty);

  factory RepeatVersion.fromJson(Map<String, Object?> json) => RepeatVersion(
        Day.parse(json['from'] as String),
        json['title'] as String,
        difficultyFrom(json['difficulty'] as String?),
      );

  final Day from;
  final String title;
  final Difficulty difficulty;

  Map<String, Object?> toJson() => {
        'from': '$from',
        'title': title,
        if (difficulty != Difficulty.medium) 'difficulty': difficulty.name,
      };
}
