import '../core/day.dart';
import '../levels/xp.dart';

enum Difficulty {
  easy('Easy'),
  medium('Medium'),
  hard('Hard');

  const Difficulty(this.label);

  final String label;
}

class Task {
  const Task({
    required this.id,
    required this.title,
    required this.day,
    this.highlighted = false,
    this.difficulty = Difficulty.medium,
    this.doneOn,
    this.award,
    this.doneBeforeXp = false,
  });

  factory Task.fromJson(Map<String, Object?> json) => Task(
        id: json['id'] as String,
        title: json['title'] as String,
        day: Day.parse(json['day'] as String),
        highlighted: json['highlighted'] as bool? ?? false,
        difficulty: switch (json['difficulty'] as String?) {
          null => Difficulty.medium,
          final name => Difficulty.values.firstWhere(
              (d) => d.name == name,
              orElse: () => throw FormatException('Unknown difficulty', name),
            ),
        },
        doneOn: switch (json['doneOn']) {
          final String text => Day.parse(text),
          _ => null,
        },
        award: switch (json['award'] as Map<String, Object?>?) {
          null => null,
          final award => XpAward.fromJson(award),
        },
        doneBeforeXp: json['doneBeforeXp'] as bool? ?? false,
      );

  final String id;
  final String title;

  /// The date the task is planned for.
  final Day day;

  final bool highlighted;
  final Difficulty difficulty;

  /// The date the task was ticked off, or null while it is open.
  final Day? doneOn;

  /// The XP given for ticking it off.
  final XpAward? award;

  /// Whether it was first ticked off before the app had XP. Such a task never
  /// gives XP, even if it is ticked again.
  final bool doneBeforeXp;

  bool get isDone => doneOn != null;

  Task asDone(Day doneOn, XpAward? award) => _with(doneOn: doneOn, award: award);

  Task asOpen() => _with(
        doneOn: null,
        award: null,
        doneBeforeXp: doneBeforeXp || isDone && award == null,
      );

  Task withHighlight(bool highlighted) => _with(
        highlighted: highlighted,
        doneOn: doneOn,
        award: award,
      );

  /// A highlight belongs to one day, so moving the task clears it. XP that was
  /// already given does not change.
  Task edited({
    required String title,
    required Day day,
    Difficulty? difficulty,
  }) =>
      _with(
        title: title,
        day: day,
        difficulty: difficulty,
        highlighted: highlighted && day == this.day,
        doneOn: doneOn,
        award: award,
      );

  Task _with({
    String? title,
    Day? day,
    bool? highlighted,
    Difficulty? difficulty,
    required Day? doneOn,
    required XpAward? award,
    bool? doneBeforeXp,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        day: day ?? this.day,
        highlighted: highlighted ?? this.highlighted,
        difficulty: difficulty ?? this.difficulty,
        doneOn: doneOn,
        award: award,
        doneBeforeXp: doneBeforeXp ?? this.doneBeforeXp,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'day': '$day',
        if (highlighted) 'highlighted': true,
        if (difficulty != Difficulty.medium) 'difficulty': difficulty.name,
        if (doneOn != null) 'doneOn': '$doneOn',
        if (award != null) 'award': award!.toJson(),
        if (doneBeforeXp) 'doneBeforeXp': true,
      };
}
