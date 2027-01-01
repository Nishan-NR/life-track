import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../data/json_store.dart';
import 'forge_config.dart';
import 'pushups.dart';

/// Saves pushups in a place of their own.
class PushupRepository {
  const PushupRepository(this._store);

  static const _collection = 'pushups';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<Pushups> load() async {
    final json = await _store.read(_collection);
    if (json == null) return Pushups();
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return Pushups.fromJson(data);
    } on TypeError catch (e) {
      throw FormatException('Saved pushups have an unexpected shape: $e');
    }
  }

  Future<void> save(Pushups pushups) =>
      _store.write(_collection, {'version': _version, ...pushups.toJson()});
}

final pushupProvider =
    AsyncNotifierProvider<PushupController, Pushups>(PushupController.new);

/// All changes to pushups go through here. As with tasks, a change shows only
/// once it is saved.
class PushupController extends AsyncNotifier<Pushups> {
  Future<void> _lastChange = Future.value();

  PushupRepository get _repository =>
      PushupRepository(ref.read(jsonStoreProvider));
  Day get _today => ref.read(todayProvider);

  @override
  Future<Pushups> build() =>
      PushupRepository(ref.watch(jsonStoreProvider)).load();

  /// Sets it up, or brings it back after it was removed.
  Future<Pushups> begin(int count) => _change((p) => p
      .copy(active: true, paused: false)
      .withCount(_countDay(p), _valid(count)));

  Future<void> setPaused(bool paused) => _change((p) => p.copy(paused: paused));

  /// Takes it off The Forge and Today. The history and the best stay.
  Future<Pushups> remove() => _change((p) => p.copy(active: false));

  Future<void> add(int pushups) => _change((p) {
        final day = _today, total = p.totalOn(day);
        final adds = pushups.clamp(0, mostPushups - total);
        return adds == 0
            ? p
            : p.withAdds(day, [...?p.days[day]?.adds, adds]);
      });

  /// Adds what is missing for today's count.
  Future<void> complete() => _change((p) {
        final day = _today, missing = p.countOn(day) - p.totalOn(day);
        return missing <= 0
            ? p
            : p.withAdds(day, [...?p.days[day]?.adds, missing]);
      });

  /// Takes back the last go of today.
  Future<void> undo() => _change((p) {
        final adds = p.days[_today]?.adds ?? const [];
        return adds.isEmpty
            ? p
            : p.withAdds(_today, adds.sublist(0, adds.length - 1));
      });

  /// Corrects the number of a day.
  Future<Pushups> setTotal(Day day, int total) => _change((p) {
        final change = total.clamp(0, mostPushups) - p.totalOn(day);
        return change == 0 || day.isAfter(_today)
            ? p
            : p.withAdds(day, [...?p.days[day]?.adds, change]);
      });

  /// Chooses the count by hand: for today, or from tomorrow if today's is
  /// already reached.
  Future<Pushups> setCount(int count) =>
      _change((p) => p.withCount(_countDay(p), _valid(count)));

  /// Goes on with the count from before the record of [day].
  Future<Pushups> keepCount(Day day) => _change((p) {
        final raise = p.raiseAfter(day);
        return raise == null ? p : p.withCount(day.addDays(1), raise.from);
      });

  /// Goes back to how it was. Fails if it has changed since [after].
  Future<void> restore(Pushups before, Pushups after) => _change((p) {
        if (!identical(p, after)) throw StateError('Pushups have changed');
        return before;
      });

  Day _countDay(Pushups p) =>
      p.days[_today]?.done ?? false ? _today.addDays(1) : _today;

  static int _valid(int count) => count.clamp(1, mostPushups);

  /// Runs changes one after another, so quick taps cannot overwrite each other.
  Future<Pushups> _change(Pushups Function(Pushups) change) {
    final result = _lastChange.then((_) async {
      final old = await future;
      final next = change(old);
      if (identical(next, old)) return old;
      await _repository.save(next);
      if (ref.mounted) state = AsyncData(next);
      return next;
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
