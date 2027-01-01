import '../levels/level_progress.dart' show Resource;
import '../levels/xp.dart';

/// How hard the user said a challenge is.
enum ChallengeSize {
  easy('Easy'),
  medium('Medium'),
  hard('Hard');

  const ChallengeSize(this.label);

  final String label;
}

/// A topic to learn or a challenge to beat, in one level of a skill.
class SkillItem {
  const SkillItem({
    required this.id,
    required this.text,
    required this.isChallenge,
    this.size,
    this.award,
  });

  factory SkillItem.fromJson(Map<String, Object?> json) => SkillItem(
        id: json['id'] as String,
        text: json['text'] as String,
        isChallenge: json['challenge'] as bool,
        size: switch (json['size']) {
          null => null,
          final name => ChallengeSize.values.byName(name as String),
        },
        award: switch (json['award']) {
          null => null,
          final award => XpAward.fromJson(award as Map<String, Object?>),
        },
      );

  /// Unique within its skill.
  final String id;
  final String text;
  final bool isChallenge;

  /// Null if the user didn't say.
  final ChallengeSize? size;

  /// The XP it gave. Null until it is ticked.
  final XpAward? award;

  bool get isDone => award != null;

  SkillItem withText(String text) => SkillItem(
        id: id,
        text: text,
        isChallenge: isChallenge,
        size: size,
        award: award,
      );

  SkillItem withAward(XpAward? award) => SkillItem(
        id: id,
        text: text,
        isChallenge: isChallenge,
        size: size,
        award: award,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'text': text,
        'challenge': isChallenge,
        if (size != null) 'size': size!.name,
        if (award != null) 'award': award!.toJson(),
      };
}

class SkillLevel {
  const SkillLevel(this.items);

  /// Topics first, then challenges.
  final List<SkillItem> items;

  Iterable<SkillItem> get topics => items.where((i) => !i.isChallenge);
  Iterable<SkillItem> get challenges => items.where((i) => i.isChallenge);
  int get done => items.where((i) => i.isDone).length;
  bool get isDone => items.every((i) => i.isDone);
}

/// A skill that the user added. Its next level opens once everything in the
/// current one is ticked.
class Skill {
  const Skill({
    required this.id,
    required this.name,
    required this.levels,
    this.resources = const [],
  });

  factory Skill.fromJson(Map<String, Object?> json) => Skill(
        id: json['id'] as String,
        name: json['name'] as String,
        levels: [
          for (final level in json['levels'] as List<Object?>)
            SkillLevel([
              for (final item in level as List<Object?>)
                SkillItem.fromJson(item as Map<String, Object?>),
            ]),
        ],
        resources: [
          for (final r in json['resources'] as List<Object?>)
            if (r case {'label': final String label, 'url': final String url})
              Resource(label, url),
        ],
      );

  final String id;
  final String name;
  final List<SkillLevel> levels;
  final List<Resource> resources;

  Iterable<SkillItem> get items => levels.expand((l) => l.items);
  int get done => items.where((i) => i.isDone).length;
  int get total => items.length;

  /// The position of the current level, or the number of levels once all are
  /// done.
  int get index => switch (levels.indexWhere((l) => !l.isDone)) {
        -1 => levels.length,
        final first => first,
      };

  bool get isDone => index == levels.length;

  Skill withItem(SkillItem changed) => copy(levels: [
        for (final level in levels)
          SkillLevel([
            for (final i in level.items) i.id == changed.id ? changed : i,
          ]),
      ]);

  Skill copy({String? id, String? name, List<SkillLevel>? levels}) => Skill(
        id: id ?? this.id,
        name: name ?? this.name,
        levels: levels ?? this.levels,
        resources: resources,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'levels': [
          for (final l in levels) [for (final i in l.items) i.toJson()],
        ],
        'resources': [
          for (final r in resources) {'label': r.label, 'url': r.url},
        ],
      };
}

/// Two names or texts that only differ in capitals, spaces or punctuation are
/// the same. Signs such as the ones in "C++" and "C#" do count.
String plainText(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'''[\s.,;:!?'"()\[\]-]+'''), ' ')
    .trim();
