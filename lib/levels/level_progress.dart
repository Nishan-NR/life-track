import 'xp_config.dart' as config;

/// One line of a level's checklist.
class LevelStep {
  const LevelStep(this.id, this.text);

  /// How its tick is saved. Unique within its level.
  final String id;
  final String text;
}

/// A link to learn from.
class Resource {
  const Resource(this.label, this.url);

  final String label;
  final String url;
}

class Level {
  const Level({
    required this.id,
    required this.name,
    required this.xp,
    required this.challenge,
    this.steps = const [],
    this.resources = const [],
  });

  final String id;
  final String name;

  /// XP to collect in this level.
  final int xp;

  final String challenge;
  final List<LevelStep> steps;
  final List<Resource> resources;
}

/// Where the user is in [levels].
///
/// A level is finished by its challenge, which only opens once its XP is
/// reached. So unticking a task later lowers the XP but never takes a level
/// away.
class LevelProgress {
  LevelProgress({
    required this.levels,
    required Set<String> finished,
    required this.tickedSteps,
    required this.totalXp,
    this.checklistRequired = config.checklistRequired,
  }) : index = switch (levels.indexWhere((l) => !finished.contains(l.id))) {
          -1 => levels.length,
          final first => first,
        };

  final List<Level> levels;

  /// Step ids by level id.
  final Map<String, Set<String>> tickedSteps;
  final int totalXp;
  final bool checklistRequired;

  /// The position of the current level, or the number of levels once all are
  /// finished.
  final int index;

  Level? get current => index < levels.length ? levels[index] : null;

  /// The level finished last. Only its challenge can be undone.
  Level? get previous => index > 0 ? levels[index - 1] : null;

  List<Level> get upcoming => levels.skip(index + 1).toList();

  /// XP collected in the current level, including any extra. Never below zero,
  /// even if finished work was undone.
  int get xpInLevel {
    final before = levels.take(index).fold(0, (sum, l) => sum + l.xp);
    return totalXp > before ? totalXp - before : 0;
  }

  int get xpToGo {
    final need = levels.take(index + 1).fold(0, (sum, l) => sum + l.xp);
    return totalXp < need ? need - totalXp : 0;
  }

  bool isTicked(Level level, LevelStep step) =>
      tickedSteps[level.id]?.contains(step.id) ?? false;

  bool get checklistMissing =>
      checklistRequired &&
      (current?.steps.any((s) => !isTicked(current!, s)) ?? false);

  bool get challengeOpen =>
      current != null && xpToGo == 0 && !checklistMissing;
}
