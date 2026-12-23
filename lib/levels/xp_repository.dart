import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../data/json_store.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_data.dart';
import '../medicine/medicine_repository.dart';
import '../tasks/task.dart';
import '../tasks/task_repository.dart';
import 'xp.dart';

/// Reads the XP ledger.
///
/// Each award is saved inside the task or dose it belongs to, in one write. So
/// the two can never disagree, and the app and the background code for reminder
/// buttons cannot overwrite each other's XP. When an item is deleted, its XP is
/// first copied to a "kept" entry, which counts only once the item is gone.
class XpRepository {
  const XpRepository(this._store);

  static const _keptTask = 'xp_kept/task/';
  static const _keptMedicine = 'xp_kept/medicine/';
  static const _start = 'xp_start';

  final JsonStore _store;

  /// Throws a [FormatException] if any saved data cannot be read, so that a
  /// wrong total is never shown.
  Future<XpLedger> load() async =>
      XpLedger(tasks: await _tasks(), doses: await _doses());

  /// For working out a new award. Damaged tasks must not stop a dose from being
  /// recorded, or the other way round, so what cannot be read is left out.
  Future<XpLedger> loadReadable() async => XpLedger(
        tasks: await _orNone(_tasks),
        doses: await _orNone(_doses),
      );

  static Future<List<XpAward>> _orNone(
    Future<List<XpAward>> Function() read,
  ) async {
    try {
      return await read();
    } on FormatException {
      return const [];
    }
  }

  Future<List<XpAward>> _tasks() async {
    final tasks = await TaskRepository(_store).load();
    final kept = await _store.readAll(_keptTask);
    final ids = {for (final t in tasks) t.id};
    return _checked(() => [
          for (final t in tasks) ?t.award,
          for (final MapEntry(:key, :value) in kept.entries)
            if (!ids.contains(key.substring(_keptTask.length)))
              XpAward.fromJson(value as Map<String, Object?>),
        ]);
  }

  Future<List<XpAward>> _doses() async {
    final data = await MedicineRepository(_store).load();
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

  static List<XpAward> _checked(List<XpAward> Function() read) {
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

  /// Call before deleting a medicine with its history. Only a total for each
  /// day is kept, not the doses.
  Future<void> keepMedicine(String id, MedicineData data) async {
    final days = <String, int>{};
    for (final MapEntry(:key, :value) in data.records.entries) {
      final award = value.award;
      if (key.medicineId != id || award == null) continue;
      days.update('${award.day}', (xp) => xp + award.xp,
          ifAbsent: () => award.xp);
    }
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
