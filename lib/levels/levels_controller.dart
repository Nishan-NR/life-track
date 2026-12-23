import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/today.dart';
import '../data/json_store.dart';
import '../medicine/medicine_controller.dart';
import '../tasks/tasks_controller.dart';
import 'level_progress.dart';
import 'levels.dart';
import 'xp.dart';
import 'xp_config.dart';
import 'xp_repository.dart';

/// Finished challenges and ids of ticked checklist steps, by level id.
class SavedLevels {
  const SavedLevels({this.challenges = const {}, this.steps = const {}});

  factory SavedLevels.fromJson(Object json) {
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return SavedLevels(
        challenges: {
          for (final MapEntry(:key, :value)
              in (data['challenges'] as Map<String, Object?>).entries)
            key: XpAward.fromJson(value as Map<String, Object?>),
        },
        steps: {
          for (final MapEntry(:key, :value)
              in (data['steps'] as Map<String, Object?>).entries)
            key: {for (final s in value as List<Object?>) s as String},
        },
      );
    } on TypeError catch (e) {
      throw FormatException('Saved levels have an unexpected shape: $e');
    }
  }

  static const _version = 1;

  final Map<String, XpAward> challenges;
  final Map<String, Set<String>> steps;

  int get xp => challenges.values.fold(0, (sum, a) => sum + a.xp);

  Map<String, Object?> toJson() => {
        'version': _version,
        'challenges': {
          for (final MapEntry(:key, :value) in challenges.entries)
            key: value.toJson(),
        },
        'steps': {
          for (final MapEntry(:key, :value) in steps.entries)
            key: value.toList(),
        },
      };
}

/// The levels in use. Tests override this.
final levelListProvider = Provider<List<Level>>((ref) => levels);

final savedLevelsProvider =
    AsyncNotifierProvider<LevelsController, SavedLevels>(LevelsController.new);

/// XP from tasks and doses. Read again whenever either changes.
final xpLedgerProvider = FutureProvider<XpLedger>((ref) async {
  final repository = ref.watch(xpRepositoryProvider);
  await Future.wait([
    ref.watch(tasksProvider.future),
    ref.watch(medicineProvider.future),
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
      totalXp: ledger.total + saved.xp,
    );

/// All changes to challenges and checklists go through here. As with tasks, a
/// change shows only once it is saved.
class LevelsController extends AsyncNotifier<SavedLevels> {
  static const _collection = 'levels';

  Future<void> _lastChange = Future.value();

  @override
  Future<SavedLevels> build() async {
    final json = await ref.watch(jsonStoreProvider).read(_collection);
    return json == null ? const SavedLevels() : SavedLevels.fromJson(json);
  }

  /// Returns false, and changes nothing, if this level's challenge isn't open.
  Future<bool> finishChallenge(String levelId) => _change((saved) async {
        final ledger = await ref.read(xpRepositoryProvider).load();
        final progress = _progress(ref.read(levelListProvider), ledger, saved);
        if (progress.current?.id != levelId || !progress.challengeOpen) {
          return null;
        }
        return SavedLevels(
          challenges: {
            ...saved.challenges,
            levelId: XpAward(ref.read(todayProvider), challengeXp),
          },
          steps: saved.steps,
        );
      });

  /// Goes back to [levelId] and takes away its challenge XP. All other XP stays.
  /// Returns false if a later level is already finished.
  Future<bool> undoChallenge(String levelId) => _change((saved) async {
        final list = ref.read(levelListProvider);
        final progress = _progress(
          list,
          const XpLedger(tasks: [], doses: []),
          saved,
        );
        if (progress.previous?.id != levelId) return null;
        return SavedLevels(
          challenges: {...saved.challenges}..remove(levelId),
          steps: saved.steps,
        );
      });

  Future<bool> setStep(String levelId, String stepId, {required bool ticked}) =>
      _change((saved) async {
        final steps = {...?saved.steps[levelId]};
        ticked ? steps.add(stepId) : steps.remove(stepId);
        return SavedLevels(
          challenges: saved.challenges,
          steps: {...saved.steps, levelId: steps},
        );
      });

  /// Runs changes one after another.
  Future<bool> _change(Future<SavedLevels?> Function(SavedLevels) change) {
    final result = _lastChange.then((_) async {
      final next = await change(await future);
      if (next == null) return false;
      await ref.read(jsonStoreProvider).write(_collection, next.toJson());
      if (ref.mounted) state = AsyncData(next);
      return true;
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
