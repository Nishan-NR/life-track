import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock_time.dart';
import '../core/day.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../levels/xp.dart';
import '../levels/xp_repository.dart';
import '../reminders/dose_service.dart';
import '../reminders/reminder_platform.dart';
import 'dose_record.dart';
import 'medicine.dart';
import 'medicine_data.dart';
import 'medicine_repository.dart';

/// Overridden on Android in main().
final reminderPlatformProvider =
    Provider<ReminderPlatform>((ref) => const NoReminders());

final doseServiceProvider = Provider(
  (ref) => DoseService(
    repository: ref.watch(medicineRepositoryProvider),
    xp: ref.watch(xpRepositoryProvider),
    platform: ref.watch(reminderPlatformProvider),
    clock: ref.watch(clockProvider),
    zone: ref.watch(zoneProvider),
  ),
);

/// Whether reminders will ring. Null while unknown, or if setting them failed.
final reminderHealthProvider =
    NotifierProvider<ReminderHealthNotifier, ReminderHealth?>(
  ReminderHealthNotifier.new,
);

class ReminderHealthNotifier extends Notifier<ReminderHealth?> {
  @override
  ReminderHealth? build() => ReminderHealth.ok;

  void set(ReminderHealth? health) => state = health;
}

final medicineProvider =
    AsyncNotifierProvider<MedicineController, MedicineData>(
  MedicineController.new,
);

/// All changes to medicines and doses made in the app go through here.
///
/// As with tasks, a change shows only once it is saved.
class MedicineController extends AsyncNotifier<MedicineData> {
  Future<void> _lastChange = Future.value();
  Future<void> _lastSync = Future.value();

  MedicineRepository get _repository => ref.read(medicineRepositoryProvider);
  DoseService get _doses => ref.read(doseServiceProvider);
  DateTime get _wallNow => _doses.zone.wall(_doses.clock());

  @override
  Future<MedicineData> build() async {
    final lifecycle = AppLifecycleListener(onResume: refreshQuietly);
    ref.onDispose(lifecycle.dispose);
    final data = await ref.watch(medicineRepositoryProvider).load();
    await _doses.startXp(data);
    _sync(rearm: true);
    return data;
  }

  /// Picks up answers given on reminders, and checks permission again.
  Future<void> refresh() => _queue(() async {
        final data = await _repository.load();
        if (!ref.mounted) return;
        state = AsyncData(data);
        ref.read(nowProvider.notifier).refresh();
        _sync();
      });

  /// Like [refresh], for when nobody is waiting for the result. If reading
  /// fails, what is on screen stays.
  void refreshQuietly() => refresh().catchError(
        (Object e) => debugPrint('Refreshing medicines failed: $e'),
      );

  Future<void> add(MedicineDetails details) => _changeMedicines(
        (all) => [
          ...all,
          Medicine(
            id: _newId(),
            plans: [MedicinePlan(from: _wallNow, details: details)],
          ),
        ],
      );

  /// Doses before now never change. With [fromTomorrow], nor do today's.
  Future<void> edit(
    String id,
    MedicineDetails details, {
    required bool fromTomorrow,
  }) {
    final now = _wallNow;
    final from = fromTomorrow
        ? Day.of(now).addDays(1).at(const ClockTime(0, 0))
        : now;
    return _changeMedicine(
      id,
      (m) => m.withPlan(
        MedicinePlan(from: from, details: details, paused: m.latest.paused),
      ),
    );
  }

  Future<void> setPaused(String id, bool paused) => _changeMedicine(
        id,
        (m) => m.withPlan(
          MedicinePlan(
            from: _wallNow,
            details: m.latest.details,
            paused: paused,
          ),
        ),
      );

  Future<void> delete(String id, {required bool withHistory}) async {
    if (!withHistory) {
      return _changeMedicine(id, (m) => m.asDeleted(_wallNow));
    }
    await _queue(() async {
      // Read again, in case a reminder was answered in the background.
      final data = await _repository.load();
      final left = [
        for (final m in data.medicines)
          if (m.id != id) m,
      ];
      await ref.read(xpRepositoryProvider).keepMedicine(id, data);
      await _repository.saveMedicines(left);
      final records = {...data.records};
      for (final key in data.records.keys.where((k) => k.medicineId == id)) {
        await _repository.saveRecord(key, null);
        records.remove(key);
      }
      _show(
        MedicineData(
          medicines: left,
          records: records,
          showNames: data.showNames,
        ),
      );
    });
  }

  /// Records an answer, at [at] if the user chose a time, or else now.
  /// Returns the XP this gave, or null if it gave none.
  ///
  /// With [onlyIfOpen], a dose that already has an answer keeps it, so a second
  /// tap can't change what was recorded.
  Future<XpAward?> answer(
    DoseKey key,
    DoseAnswer answer, {
    DateTime? at,
    bool onlyIfOpen = false,
  }) async {
    XpAward? given;
    await _record(key, (data) async {
      final old = data.records[key];
      if (onlyIfOpen && old?.answer != null) return old;
      final record =
          await _doses.withXp(key, _doses.answered(answer, at: at), data);
      if (old?.award == null) given = record.award;
      return record;
    });
    return given;
  }

  /// Does nothing if the dose already has an answer.
  Future<void> snooze(DoseKey key) => _record(key, (data) {
        final old = data.records[key];
        return old?.answer == null ? _doses.snoozed() : old;
      });

  /// Undoes an answer or a snooze.
  Future<void> clear(DoseKey key) => _record(key, (_) => null);

  Future<void> setShowNames(bool showNames) => _queue(() async {
        final data = await future;
        await _repository.saveShowNames(showNames);
        _show(
          MedicineData(
            medicines: data.medicines,
            records: data.records,
            showNames: showNames,
          ),
        );
      });

  Future<void> askPermission() async {
    await ref.read(reminderPlatformProvider).askPermission();
    await _sync(rearm: true);
  }

  Future<void> testReminder() => ref
      .read(reminderPlatformProvider)
      .scheduleTest(_doses.clock().add(const Duration(minutes: 1)));

  Future<void> _record(
    DoseKey key,
    FutureOr<DoseRecord?> Function(MedicineData) record,
  ) =>
      _queue(() async {
        await future;
        // Read again, in case a reminder was answered in the background.
        final data = await _repository.load();
        final next = await record(data);
        await _repository.saveRecord(key, next);
        final records = {...data.records};
        next == null ? records.remove(key) : records[key] = next;
        _show(
          MedicineData(
            medicines: data.medicines,
            records: records,
            showNames: data.showNames,
          ),
        );
      });

  Future<void> _changeMedicine(String id, Medicine Function(Medicine) change) =>
      _changeMedicines(
        (all) => [for (final m in all) m.id == id ? change(m) : m],
      );

  Future<void> _changeMedicines(
    List<Medicine> Function(List<Medicine>) change,
  ) =>
      _queue(() async {
        final data = await future;
        final next = change(data.medicines);
        await _repository.saveMedicines(next);
        _show(
          MedicineData(
            medicines: next,
            records: data.records,
            showNames: data.showNames,
          ),
        );
      });

  void _show(MedicineData data) {
    if (!ref.mounted) return;
    state = AsyncData(data);
    ref.read(nowProvider.notifier).refresh();
    _sync();
  }

  /// Runs changes one after another.
  Future<void> _queue(Future<void> Function() change) {
    final result = _lastChange.then((_) => change());
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Updates the phone's reminders. A failure here does not undo what was
  /// saved, but it does show a warning.
  Future<void> _sync({bool rearm = false}) {
    final service = _doses;
    return _lastSync = _lastSync.then((_) async {
      ReminderHealth? health;
      try {
        await service.syncReminders(rearm: rearm);
        health = await service.platform.health();
      } catch (e, stack) {
        debugPrint('Setting reminders failed: $e\n$stack');
      }
      if (ref.mounted) ref.read(reminderHealthProvider.notifier).set(health);
    });
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0x7fffffff)}';
}
