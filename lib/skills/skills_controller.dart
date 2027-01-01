import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/today.dart';
import '../data/json_store.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart';
import 'skill.dart';
import 'skill_repository.dart';

final skillsProvider =
    AsyncNotifierProvider<SkillsController, SavedSkills>(SkillsController.new);

/// A step in the form of a skill. The [id] is null for a new one.
typedef SkillStep = ({String? id, String text});

/// All changes to the user's own skills go through here. As with tasks, a
/// change shows only once it is saved.
class SkillsController extends AsyncNotifier<SavedSkills> {
  Future<void> _lastChange = Future.value();

  @override
  Future<SavedSkills> build() => SavedSkills.load(ref.watch(jsonStoreProvider));

  /// Adds [planned], or updates the skill with the same name. An update keeps
  /// the ticks of everything that is still in it, and the XP of the rest.
  /// Returns the id of the skill.
  Future<String> add(Skill planned) async {
    late String id;
    await _change((saved) {
      final old = saved.named(planned.name);
      id = old?.id ?? _newId();
      final merged = old == null ? planned : keepTicks(old, planned);
      final skill = merged.copy(id: id);
      if (old == null) {
        return SavedSkills(skills: [...saved.skills, skill], kept: saved.kept);
      }
      final still = {
        for (final i in skill.items)
          if (i.isDone) _key(i),
      };
      return SavedSkills(
        skills: [for (final s in saved.skills) s.id == id ? skill : s],
        kept: _keep(saved, id, [
          for (final i in old.items)
            if (!still.contains(_key(i))) ?i.award,
        ]),
      );
    });
    return id;
  }

  /// Saves a skill as it was typed: its name, and the steps of each level. A step
  /// with an id is one that the skill already had, and keeps its tick even if its
  /// text changed. Steps without an id are new. Without an [id], this adds a new
  /// skill. Returns its id.
  Future<String> save(String? id, String name, List<List<SkillStep>> levels) async {
    final skillId = id ?? _newId();
    await _change((saved) {
      final old = saved.find(skillId);
      if (id != null && old == null) return null; // it was removed
      final before = {for (final i in old?.items ?? <SkillItem>[]) i.id: i};
      var next = 0;
      String newItemId() {
        while (before.containsKey('$next')) {
          next++;
        }
        return '${next++}';
      }

      final skill = Skill(
        id: skillId,
        name: name.trim(),
        resources: old?.resources ?? const [],
        levels: [
          for (final level in levels)
            if (level.isNotEmpty)
              SkillLevel([
                for (final step in level)
                  before[step.id]?.withText(step.text.trim()) ??
                      SkillItem(
                        id: newItemId(),
                        text: step.text.trim(),
                        isChallenge: false,
                      ),
              ]),
        ],
      );
      if (skill.levels.isEmpty) return null;
      final still = {for (final i in skill.items) i.id};
      return SavedSkills(
        skills: old == null
            ? [...saved.skills, skill]
            : [for (final s in saved.skills) s.id == skillId ? skill : s],
        kept: _keep(saved, skillId, [
          for (final i in before.values)
            if (!still.contains(i.id)) ?i.award,
        ]),
      );
    });
    return skillId;
  }

  /// [planned] with the ticks that [old] has for the same texts.
  static Skill keepTicks(Skill old, Skill planned) {
    final awards = {for (final i in old.items) _key(i): i.award};
    return planned.copy(levels: [
      for (final level in planned.levels)
        SkillLevel([for (final i in level.items) i.withAward(awards[_key(i)])]),
    ]);
  }

  static String _key(SkillItem item) =>
      '${item.isChallenge}/${plainText(item.text)}';

  /// Ticks or unticks an item. Items in levels that aren't open yet can't be
  /// ticked. Returns the XP this gave, or null if it gave none.
  Future<XpAward?> setDone(
    String skillId,
    String itemId, {
    required bool done,
  }) async {
    XpAward? award;
    await _change((saved) {
      final skill = saved.find(skillId);
      if (skill == null) return null;
      final item = skill.levels
          .take(done ? skill.index + 1 : skill.levels.length)
          .expand((l) => l.items)
          .where((i) => i.id == itemId)
          .firstOrNull;
      if (item == null || item.isDone == done) return null;
      if (done) {
        award = XpAward(
          ref.read(todayProvider),
          item.isChallenge ? skillChallengeXp : skillTopicXp,
        );
      }
      final changed = skill.withItem(item.withAward(award));
      return SavedSkills(
        skills: [for (final s in saved.skills) s.id == skillId ? changed : s],
        kept: saved.kept,
      );
    });
    return award;
  }

  /// Removes a skill. Its XP stays. Returns a way to undo this.
  Future<Future<void> Function()> remove(String id) async {
    Skill? removed;
    var position = 0;
    List<XpAward>? keptBefore;
    await _change((saved) {
      final skill = removed = saved.find(id);
      if (skill == null) return null;
      position = saved.skills.indexOf(skill);
      keptBefore = saved.kept[id];
      return SavedSkills(
        skills: [for (final s in saved.skills) if (s.id != id) s],
        kept: _keep(saved, id, [for (final i in skill.items) ?i.award]),
      );
    });
    return () async {
      await _change((saved) {
        final skill = removed;
        if (skill == null || saved.find(id) != null) return null;
        return SavedSkills(
          skills: [...saved.skills]
            ..insert(min(position, saved.skills.length), skill),
          kept: {...saved.kept}
            ..remove(id)
            ..addAll({id: ?keptBefore}),
        );
      });
    };
  }

  static Map<String, List<XpAward>> _keep(
    SavedSkills saved,
    String id,
    List<XpAward> awards,
  ) =>
      awards.isEmpty
          ? saved.kept
          : {
              ...saved.kept,
              id: [...?saved.kept[id], ...awards],
            };

  /// Runs changes one after another.
  Future<void> _change(SavedSkills? Function(SavedSkills) change) {
    final result = _lastChange.then((_) async {
      final next = change(await future);
      if (next == null) return;
      await next.save(ref.read(jsonStoreProvider));
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }

  static String _newId() => '${DateTime.now().microsecondsSinceEpoch}'
      '-${Random().nextInt(1 << 32)}';
}
