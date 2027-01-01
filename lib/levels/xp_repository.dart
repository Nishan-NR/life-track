import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../data/json_store.dart';
import '../forge/activity.dart';
import '../forge/activity_repository.dart';
import '../forge/forge_data.dart';
import '../forge/forge_repository.dart';
import '../forge/pushup_controller.dart';
import '../forge/pushups.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_data.dart';
import '../medicine/medicine_repository.dart';
import '../quests/quests.dart';
import '../skills/skill_repository.dart';
import '../tasks/task.dart';
import '../tasks/task_book.dart';
import '../tasks/task_repository.dart';
import 'mission_days.dart';
import 'saved_levels.dart';
import 'streak_log.dart';
import 'xp.dart';

/// Reads the XP ledger.
///
/// Each award is saved inside the task, dose or workout it belongs to, in one write. So
/// the two can never disagree, and the app and the background code for reminder
/// buttons cannot overwrite each other's XP. When an item is deleted, its XP is
/// first copied to a "kept" entry, which counts only once the item is gone.
class XpRepository {
  const XpRepository(this._store);

  static const _keptTask = 'xp_kept/task/';
  static const _keptMedicine = 'xp_kept/medicine/';
  static const _keptTaken = 'taken_kept/';
  static const _start = 'xp_start';

  final JsonStore _store;

  /// Throws a [FormatException] if any saved data cannot be read, so that a
  /// wrong total is never shown.
  Future<XpLedger> load() => _load(readableOnly: false);

  /// For working out a new award. Damaged tasks must not stop a dose from being
  /// recorded, or the other way round, so what cannot be read is left out.
  Future<XpLedger> loadReadable() => _load(readableOnly: true);

  Future<XpLedger> _load({required bool readableOnly}) async {
    Future<T> read<T>(Future<T> Function() read, T none) async {
      try {
        return await read();
      } on FormatException {
        if (readableOnly) return none;
        rethrow;
      }
    }

    final book = await read(TaskRepository(_store).load, TaskBook([]));
    final medicine =
        await read(MedicineRepository(_store).load, const MedicineData());
    final forge = await read(ForgeRepository(_store).load, const ForgeData());
    final activities =
        await read(ActivityRepository(_store).load, const ActivityData());
    final pushups = await read(PushupRepository(_store).load, Pushups());
    final log = await read(() => StreakLog.load(_store), null);
    final taken = await read(() => _taken(medicine), const <Day, int>{});
    return XpLedger(
      tasks: await read(() => _tasks(book), const []),
      doses: await read(() => _doses(medicine), const []),
      workouts: [
        for (final h in forge.history) h.award,
        for (final l in activities.logs) l.award,
      ],
      quests: await read(_quests, const []),
      pushups: [for (final d in pushups.days.values) ?d.award],
      steps: await read(_steps, const []),
      bosses: await read(_bosses, const []),
      days: log == null
          ? null
          : MissionDays(
              start: log.start,
              book: book,
              taken: taken,
              workoutOn: (day) => log.hadWorkout(day, forge),
            ),
    );
  }

  Future<List<XpAward>> _quests() async => [
        for (final day in (await QuestRepository(_store).load()).done.values)
          ...day.values,
      ];

  Future<List<XpAward>> _steps() async => [
        for (final level in (await SavedLevels.load(_store)).stepAwards.values)
          ...level.values,
        ...(await SavedSkills.load(_store)).awards,
      ];

  Future<List<XpAward>> _bosses() async =>
      [...(await SavedLevels.load(_store)).challenges.values];

  Future<List<XpAward>> _tasks(TaskBook tasks) async {
    final kept = await _store.readAll(_keptTask);
    final ids = {for (final t in tasks) t.id};
    return _checked(() => [
          for (final t in tasks) ?t.award,
          for (final MapEntry(:key, :value) in kept.entries)
            if (!ids.contains(key.substring(_keptTask.length)))
              XpAward.fromJson(value as Map<String, Object?>),
        ]);
  }

  Future<List<XpAward>> _doses(MedicineData data) async {
    final kept = await _store.readAll(_keptMedicine);
    final ids = {for (final m in data.medicines) m.id};
    bool isGone(String id) =>
        !ids.contains(id) && kept.containsKey('$_keptMedicine$id');
    return _checked(() => [
          for (final MapEntry(:key, :value) in data.records.entries)
            if (!isGone(key.medicineId)) ?value.award,
          for (final MapEntry(:key, :value) in kept.entries)
            if (isGone(key.substring(_keptMedicine.length)))
              for (final day in (value as Map<String, Object?>).entries)
                XpAward(Day.parse(day.key), day.value as int),
        ]);
  }

  /// How many doses were taken on each day.
  Future<Map<Day, int>> _taken(MedicineData data) async {
    final kept = await _store.readAll(_keptTaken);
    final ids = {for (final m in data.medicines) m.id};
    final taken = <Day, int>{};
    void add(Day day, int count) =>
        taken.update(day, (n) => n + count, ifAbsent: () => count);
    return _checked(() {
      bool isGone(String id) =>
          !ids.contains(id) && kept.containsKey('$_keptTaken$id');
      for (final MapEntry(:key, :value) in data.records.entries) {
        if (value.answer == DoseAnswer.taken && !isGone(key.medicineId)) {
          add(key.day, 1);
        }
      }
      for (final MapEntry(:key, :value) in kept.entries) {
        if (!isGone(key.substring(_keptTaken.length))) continue;
        for (final day in (value as Map<String, Object?>).entries) {
          add(Day.parse(day.key), day.value as int);
        }
      }
      return taken;
    });
  }

  static T _checked<T>(T Function() read) {
    try {
      return read();
    } on TypeError catch (e) {
      throw FormatException('Saved XP has an unexpected shape: $e');
    }
  }

  /// Call before deleting [task].
  Future<void> keepTask(Task task) => task.award == null
      ? _store.remove('$_keptTask${task.id}')
      : _store.write('$_keptTask${task.id}', task.award!.toJson());

  /// Call before deleting a medicine with its history. Only the XP and the
  /// number of taken doses of each day are kept, not the doses.
  Future<void> keepMedicine(String id, MedicineData data) async {
    final days = <String, int>{};
    final taken = <String, int>{};
    for (final MapEntry(:key, :value) in data.records.entries) {
      if (key.medicineId == id && value.answer == DoseAnswer.taken) {
        taken.update('${key.day}', (n) => n + 1, ifAbsent: () => 1);
      }
      final award = value.award;
      if (key.medicineId != id || award == null) continue;
      days.update('${award.day}', (xp) => xp + award.xp,
          ifAbsent: () => award.xp);
    }
    if (taken.isNotEmpty) await _store.write('$_keptTaken$id', taken);
    if (days.isNotEmpty) await _store.write('$_keptMedicine$id', days);
  }

  /// Remembers when XP began and which doses were already taken, so those never
  /// give XP. Only the first call saves anything.
  Future<XpStart> start(MedicineData data, Day today) async {
    final json = await _store.read(_start);
    if (json != null) {
      try {
        final saved = json as Map<String, Object?>;
        return XpStart(
          Day.parse(saved['day'] as String),
          {for (final d in saved['taken'] as List<Object?>) d as String},
        );
      } on TypeError catch (e) {
        throw FormatException('The saved XP start has an unexpected shape: $e');
      }
    }
    final start = XpStart(today, {
      for (final MapEntry(:key, :value) in data.records.entries)
        if (value.answer == DoseAnswer.taken && !key.day.isBefore(today))
          '$key',
    });
    await _store.write(
      _start,
      {'day': '${start.day}', 'taken': start.taken.toList()},
    );
    return start;
  }
}

class XpStart {
  const XpStart(this.day, this.taken);

  final Day day;
  final Set<String> taken;

  bool counts(DoseKey key) => !key.day.isBefore(day) && !taken.contains('$key');
}

final xpRepositoryProvider =
    Provider((ref) => XpRepository(ref.watch(jsonStoreProvider)));
