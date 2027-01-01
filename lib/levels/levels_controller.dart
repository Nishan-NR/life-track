import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../data/json_store.dart';
import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../forge/pushup_controller.dart';
import '../medicine/medicine_controller.dart';
import '../quests/quests.dart';
import '../skills/skills_controller.dart';
import '../tasks/tasks_controller.dart';
import 'level_progress.dart';
import 'levels.dart';
import 'saved_levels.dart';
import 'streak_log.dart';
import 'xp.dart';
import 'xp_config.dart';
import 'xp_repository.dart';

/// Whether XP, levels, bosses and the built-in courses are shown. Tests override
/// this.
final xpOnProvider = Provider((ref) => xpAndBossesOn);

/// What was finished on each day. Without bosses while they are switched off.
final dayActivityProvider = Provider<AsyncValue<Map<Day, DayActivity>>>((ref) {
  final xpOn = ref.watch(xpOnProvider);
  return ref.watch(xpLedgerProvider).whenData(
        (l) => xpOn ? l.activityByDay : l.activityWithoutBosses,
      );
});

/// The levels in use. Tests override this.
final levelListProvider = Provider<List<Level>>((ref) => levels);

final savedLevelsProvider =
    AsyncNotifierProvider<LevelsController, SavedLevels>(LevelsController.new);

/// All XP. Read again whenever anything it comes from changes.
final xpLedgerProvider = FutureProvider<XpLedger>((ref) async {
  final repository = ref.watch(xpRepositoryProvider);
  await Future.wait([
    ref.watch(tasksProvider.future),
    ref.watch(medicineProvider.future),
    ref.watch(forgeProvider.future),
    ref.watch(activityProvider.future),
    ref.watch(pushupProvider.future),
    ref.watch(savedLevelsProvider.future),
    ref.watch(skillsProvider.future),
    ref.watch(questsProvider.future),
    ref.watch(streakLogProvider.future),
  ]);
  return repository.load();
});

final levelProgressProvider = FutureProvider<LevelProgress>((ref) async {
  final list = ref.watch(levelListProvider);
  final (ledger, saved) = await (
    ref.watch(xpLedgerProvider.future),
    ref.watch(savedLevelsProvider.future),
  ).wait;
  return _progress(list, ledger, saved);
});

LevelProgress _progress(
  List<Level> levels,
  XpLedger ledger,
  SavedLevels saved,
) =>
    LevelProgress(
      levels: levels,
      finished: saved.challenges.keys.toSet(),
      tickedSteps: saved.steps,
      totalXp: ledger.total,
    );

/// All changes to bosses and checklists go through here. As with tasks, a
/// change shows only once it is saved.
class LevelsController extends AsyncNotifier<SavedLevels> {
  Future<void> _lastChange = Future.value();

  @override
  Future<SavedLevels> build() => SavedLevels.load(ref.watch(jsonStoreProvider));

  /// Returns the XP this gave, or null if this level's boss isn't open.
  Future<XpAward?> beatBoss(String levelId) async {
    XpAward? award;
    await _change((saved) async {
      final ledger = await ref.read(xpRepositoryProvider).load();
      final progress = _progress(ref.read(levelListProvider), ledger, saved);
      if (progress.current?.id != levelId || !progress.bossOpen) return null;
      return saved.withBoss(
        levelId,
        award = XpAward(ref.read(todayProvider), challengeXp),
      );
    });
    return award;
  }

  /// Goes back to [levelId] and takes away its boss XP. All other XP stays.
  /// Returns false if a later level is already finished.
  Future<bool> undoBoss(String levelId) => _change(
        (saved) => _position(saved).previous?.id == levelId
            ? saved.withBoss(levelId, null)
            : null,
      );

  /// Ticks or unticks a step of the current level. Other levels can't change.
  /// Returns the XP this gave, or null if it gave none.
  Future<XpAward?> setStep(
    String levelId,
    String stepId, {
    required bool ticked,
  }) async {
    XpAward? award;
    await _change((saved) {
      final isTicked = saved.steps[levelId]?.contains(stepId) ?? false;
      if (_position(saved).current?.id != levelId || isTicked == ticked) {
        return null;
      }
      if (!ticked) return saved.withoutStep(levelId, stepId);
      if (!(saved.oldSteps[levelId]?.contains(stepId) ?? false)) {
        award = XpAward(ref.read(todayProvider), stepXp);
      }
      return saved.withStep(levelId, stepId, award);
    });
    return award;
  }

  /// Progress without XP, which is enough to know the current level.
  LevelProgress _position(SavedLevels saved) =>
      _progress(ref.read(levelListProvider), const XpLedger(), saved);

  /// Runs changes one after another.
  Future<bool> _change(FutureOr<SavedLevels?> Function(SavedLevels) change) {
    final result = _lastChange.then((_) async {
      final changed = await change(await future);
      if (changed == null) return false;
      final next = changed.withFinishedChecklists(ref.read(levelListProvider));
      await next.save(ref.read(jsonStoreProvider));
      if (ref.mounted) state = AsyncData(next);
      return true;
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
