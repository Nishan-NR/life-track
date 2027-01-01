import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/today.dart';
import '../data/json_store.dart';
import 'activity_controller.dart';
import 'forge_controller.dart';
import 'lifts.dart';
import 'weight.dart';

final liftSetupProvider =
    AsyncNotifierProvider<LiftController, LiftSetup>(LiftController.new);

/// The bests and working weights. What can't be read is left out, and its own
/// screen says so.
final liftBookProvider = Provider<LiftBook>((ref) => LiftBook(
      setup: ref.watch(liftSetupProvider).value ?? const LiftSetup(),
      logs: [
        for (final h in ref.watch(
          forgeProvider.select((f) => f.value?.history ?? const []),
        ))
          ...h.lifts,
        for (final l in ref.watch(
          activityProvider.select((a) => a.value?.logs ?? const []),
        ))
          ...l.lifts,
      ],
    ));

/// All changes by hand to weights go through here. As with tasks, a change
/// shows only once it is saved.
class LiftController extends AsyncNotifier<LiftSetup> {
  static const _collection = 'lifts';
  static const _version = 1;

  Future<void> _lastChange = Future.value();

  @override
  Future<LiftSetup> build() async {
    final json = await ref.watch(jsonStoreProvider).read(_collection);
    if (json == null) return const LiftSetup();
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return LiftSetup.fromJson(data);
    } on TypeError catch (e) {
      throw FormatException('Saved weights have an unexpected shape: $e');
    }
  }

  /// Chooses the unit of an exercise, or null for no weight.
  Future<void> setUnit(String name, WeightUnit? unit) =>
      _change((s) => s.withUnit(liftKey(name), unit));

  /// Chooses the working weight, the planned reps, or both.
  Future<void> choose(String name, {Weight? weight, int? reps}) =>
      _change((s) => s.withChange(LiftChange(
            key: liftKey(name),
            at: ref.read(clockProvider)(),
            weight: weight,
            reps: reps,
          )));

  /// Gives [newName] the history of [oldName].
  Future<void> rename(String oldName, String newName) =>
      _change((s) => s.withSame(newName, oldName));

  /// Leaves one workout out when working out the best, or counts it again.
  Future<void> leaveOut(String logId, String key, {bool left = true}) =>
      _change((s) => s.withLeft(logId, key, left: left));

  /// Runs changes one after another. If the saved ones can't be read, this
  /// fails and nothing is written.
  Future<void> _change(LiftSetup Function(LiftSetup) change) {
    final result = _lastChange.then((_) async {
      final old = await future;
      final next = change(old);
      if (identical(next, old)) return;
      await ref
          .read(jsonStoreProvider)
          .write(_collection, {'version': _version, ...next.toJson()});
      if (ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
