import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock_time.dart';
import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../data/json_store.dart';
import 'health.dart';

/// Saves what was read from Health Connect, one entry for each day and run, so
/// that it stays after Health Connect forgets it.
class HealthRepository {
  const HealthRepository(this._store);

  static const _state = 'health';
  static const _days = 'health_day/';
  static const _runs = 'health_run/';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<HealthData> load() async {
    final state = await _store.read(_state);
    final days = await _store.readAll(_days);
    final runs = await _store.readAll(_runs);
    try {
      final saved = state as Map<String, Object?>?;
      if (saved != null && saved['version'] != _version) {
        throw FormatException('Unknown version: ${saved['version']}');
      }
      return HealthData(
        connected: saved?['connected'] as bool? ?? false,
        through: switch (saved?['through']) {
          null => null,
          final day => Day.parse(day as String),
        },
        days: {
          for (final MapEntry(:key, :value) in days.entries)
            Day.parse(key.substring(_days.length)):
                HealthDay.fromJson(value as Map<String, Object?>),
        },
        runs: [
          for (final run in runs.values)
            HealthRun.fromJson(run as Map<String, Object?>),
        ],
      );
    } on TypeError catch (e) {
      throw FormatException('Saved health data has an unexpected shape: $e');
    }
  }

  Future<void> saveState(HealthData data) => _store.write(_state, {
        'version': _version,
        'connected': data.connected,
        if (data.through != null) 'through': '${data.through}',
      });

  Future<void> saveDay(Day day, HealthDay value) =>
      _store.write('$_days$day', value.toJson());

  Future<void> saveRun(HealthRun run) =>
      _store.write('$_runs${run.id}', run.toJson());
}

final healthRepositoryProvider =
    Provider((ref) => HealthRepository(ref.watch(jsonStoreProvider)));

final healthProvider =
    AsyncNotifierProvider<HealthController, HealthData>(HealthController.new);

/// Reads steps, distance and runs from Health Connect: when the app opens or
/// comes back, and when asked. It never writes to Health Connect.
class HealthController extends AsyncNotifier<HealthData> {
  /// How far back the first time reads, today included. Health Connect gives
  /// no older data.
  static const firstDays = 30;

  /// Days read again each time, since a watch may add to them later.
  static const _again = 2;

  Future<void>? _syncing;

  HealthRepository get _repository => ref.read(healthRepositoryProvider);
  HealthPlatform get _platform => ref.read(healthPlatformProvider);

  @override
  Future<HealthData> build() async {
    final platform = ref.watch(healthPlatformProvider);
    final repository = ref.watch(healthRepositoryProvider);
    final lifecycle = AppLifecycleListener(onResume: sync);
    ref.onDispose(lifecycle.dispose);
    final data = await repository.load();
    if (data.connected) Timer.run(sync);
    HealthStatus status;
    try {
      status = await platform.availability();
    } catch (e) {
      debugPrint('Health Connect is not available: $e');
      status = HealthStatus.unsupported;
    }
    return data.copyWith(
      // Shown as connected until the first read says otherwise.
      status: status == HealthStatus.off && data.connected
          ? HealthStatus.on
          : status,
    );
  }

  Future<void> install() => _platform.install();

  /// Asks for access, then reads the last [firstDays] days. Returns whether
  /// anything was allowed.
  Future<bool> connect() async {
    await future;
    await _platform.askPermission();
    final access = await _platform.access();
    if (!_any(access)) return false;
    await _syncing;
    // From the start, in case something is allowed that wasn't before.
    final data = (await future).copyWith(connected: true, through: () => null);
    await _repository.saveState(data);
    if (!ref.mounted) return true;
    state = AsyncData(data.copyWith(status: HealthStatus.on));
    await sync();
    return true;
  }

  /// Reads what is new. Problems are shown, never thrown.
  Future<void> sync() {
    if (!ref.mounted) return Future.value();
    return _syncing ??= _sync().whenComplete(() => _syncing = null);
  }

  static bool _any(HealthAccess a) => a.steps || a.distance || a.runs;

  Future<void> _sync() async {
    var data = const HealthData();
    try {
      data = await future;
      final status = await _platform.availability();
      if (!ref.mounted) return;
      if (status != HealthStatus.off || !data.connected) {
        return _show(data.copyWith(status: status));
      }
      final access = await _platform.access();
      if (!ref.mounted) return;
      if (!_any(access)) return _show(data.copyWith(status: HealthStatus.off));
      data = data.copyWith(status: HealthStatus.on, problem: false);

      final zone = ref.read(zoneProvider);
      final now = ref.read(clockProvider)();
      final today = Day.of(zone.wall(now));
      DateTime start(Day day) => zone.instant(day, const ClockTime(0, 0));
      final through = data.through;
      final from = through == null || through.isAfter(today)
          ? today.addDays(1 - firstDays)
          : through.addDays(-_again);

      if (access.runs) {
        final found = await _platform.runs(
          start(from),
          now,
          distance: access.distance,
        );
        for (final run in found) {
          await _repository.saveRun(run);
        }
        final ids = {for (final r in found) r.id};
        data = data.copyWith(runs: [
          for (final r in data.runs)
            if (!ids.contains(r.id)) r,
          ...found,
        ]);
        if (!ref.mounted) return;
        _show(data);
      }
      for (var day = from; !day.isAfter(today); day = day.addDays(1)) {
        final end = day == today ? now : start(day.addDays(1));
        final steps =
            access.steps ? await _platform.steps(start(day), end) : 0;
        final meters =
            access.distance ? await _platform.meters(start(day), end) : 0;
        final old = data.days[day] ?? const HealthDay();
        // Nothing found never wipes what was saved before.
        final next = HealthDay(
          steps: steps > 0 ? steps : old.steps,
          meters: meters > 0 ? meters : old.meters,
        );
        if (next.steps > 0 || next.meters > 0) {
          await _repository.saveDay(day, next);
          data = data.copyWith(days: {...data.days, day: next});
        }
        // Kept day by day, so a problem halfway loses nothing.
        data = data.copyWith(through: () => day);
        if (!ref.mounted) return;
      }
      await _repository.saveState(data);
      _show(data);
    } catch (e, stack) {
      debugPrint('Reading Health Connect failed: $e\n$stack');
      if (!ref.mounted || state.hasError) return;
      if (data.connected) {
        try {
          await _repository.saveState(data);
        } catch (_) {
          // It is read again next time.
        }
      }
      _show(data.copyWith(problem: true));
    }
  }

  void _show(HealthData data) {
    if (ref.mounted) state = AsyncData(data);
  }
}
