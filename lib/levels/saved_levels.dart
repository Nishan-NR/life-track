import '../data/json_store.dart';
import 'level_progress.dart';
import 'xp.dart';

/// Beaten bosses and ticked checklist steps, by level id.
class SavedLevels {
  const SavedLevels({
    this.challenges = const {},
    this.steps = const {},
    this.stepAwards = const {},
    this.oldSteps = const {},
    this.checklists = const {},
  });

  factory SavedLevels.fromJson(Object json) {
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return SavedLevels(
        challenges: _awards(data['challenges'] as Map<String, Object?>),
        steps: _ids(data['steps'] as Map<String, Object?>),
        stepAwards: {
          for (final MapEntry(:key, :value)
              in (data['stepAwards'] as Map<String, Object?>? ?? const {})
                  .entries)
            key: _awards(value as Map<String, Object?>),
        },
        oldSteps: _ids(data['oldSteps'] as Map<String, Object?>? ?? const {}),
        checklists: {
          for (final id in data['checklists'] as List<Object?>? ?? const [])
            id as String,
        },
      );
    } on TypeError catch (e) {
      throw FormatException('Saved levels have an unexpected shape: $e');
    }
  }

  static const _collection = 'levels';
  static const _version = 1;

  /// The XP for each beaten boss.
  final Map<String, XpAward> challenges;

  /// Ids of ticked steps.
  final Map<String, Set<String>> steps;

  /// The XP for each ticked step, by level id and then step id. Steps ticked
  /// before they gave XP have none.
  final Map<String, Map<String, XpAward>> stepAwards;

  /// Steps first ticked before they gave XP. They never give any, even if they
  /// are ticked again.
  final Map<String, Set<String>> oldSteps;

  /// Levels whose whole checklist was finished. Kept so that adding a step to
  /// a level later doesn't take the badge away.
  final Set<String> checklists;

  /// Whether [level] has a checklist and all of it is ticked.
  bool hasAllSteps(Level level) =>
      level.steps.isNotEmpty &&
      level.steps.every((s) => steps[level.id]?.contains(s.id) ?? false);

  /// Throws a [FormatException] if the saved data cannot be read.
  static Future<SavedLevels> load(JsonStore store) async {
    final json = await store.read(_collection);
    return json == null ? const SavedLevels() : SavedLevels.fromJson(json);
  }

  Future<void> save(JsonStore store) => store.write(_collection, {
        'version': _version,
        'challenges': _awardsJson(challenges),
        'steps': _idsJson(steps),
        'stepAwards': {
          for (final MapEntry(:key, :value) in stepAwards.entries)
            key: _awardsJson(value),
        },
        'oldSteps': _idsJson(oldSteps),
        'checklists': checklists.toList(),
      });

  SavedLevels withBoss(String levelId, XpAward? award) => SavedLevels(
        challenges: award == null
            ? ({...challenges}..remove(levelId))
            : {...challenges, levelId: award},
        steps: steps,
        stepAwards: stepAwards,
        oldSteps: oldSteps,
        checklists: checklists,
      );

  /// Remembers which of [levels] have their whole checklist ticked.
  SavedLevels withFinishedChecklists(List<Level> levels) => SavedLevels(
        challenges: challenges,
        steps: steps,
        stepAwards: stepAwards,
        oldSteps: oldSteps,
        checklists: {
          ...checklists,
          for (final l in levels)
            if (hasAllSteps(l)) l.id,
        },
      );

  SavedLevels withStep(String levelId, String stepId, XpAward? award) =>
      SavedLevels(
        checklists: checklists,
        challenges: challenges,
        steps: {
          ...steps,
          levelId: {...?steps[levelId], stepId},
        },
        stepAwards: {
          ...stepAwards,
          levelId: {...?stepAwards[levelId], stepId: ?award},
        },
        oldSteps: oldSteps,
      );

  SavedLevels withoutStep(String levelId, String stepId) {
    final isOld = (steps[levelId]?.contains(stepId) ?? false) &&
        stepAwards[levelId]?[stepId] == null;
    return SavedLevels(
      challenges: challenges,
      checklists: {...checklists}..remove(levelId),
      steps: {
        ...steps,
        levelId: {...?steps[levelId]}..remove(stepId),
      },
      stepAwards: {
        ...stepAwards,
        levelId: {...?stepAwards[levelId]}..remove(stepId),
      },
      oldSteps: isOld
          ? {
              ...oldSteps,
              levelId: {...?oldSteps[levelId], stepId},
            }
          : oldSteps,
    );
  }

  static Map<String, XpAward> _awards(Map<String, Object?> json) => {
        for (final MapEntry(:key, :value) in json.entries)
          key: XpAward.fromJson(value as Map<String, Object?>),
      };

  static Map<String, Object?> _awardsJson(Map<String, XpAward> awards) => {
        for (final MapEntry(:key, :value) in awards.entries)
          key: value.toJson(),
      };

  static Map<String, Set<String>> _ids(Map<String, Object?> json) => {
        for (final MapEntry(:key, :value) in json.entries)
          key: {for (final id in value as List<Object?>) id as String},
      };

  static Map<String, Object?> _idsJson(Map<String, Set<String>> ids) => {
        for (final MapEntry(:key, :value) in ids.entries) key: value.toList(),
      };
}
