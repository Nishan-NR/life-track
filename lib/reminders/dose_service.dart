import 'package:flutter/foundation.dart';

import '../core/day.dart';
import '../core/zone.dart';
import '../levels/xp_repository.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_data.dart';
import '../medicine/medicine_repository.dart';
import 'reminder_planner.dart';
import 'reminder_platform.dart';

/// Records answers and keeps the phone's reminders in step with them.
///
/// Used both by the app and by the background code for reminder buttons, so
/// they always behave the same way.
class DoseService {
  const DoseService({
    required this.repository,
    required this.xp,
    required this.platform,
    required this.clock,
    required this.zone,
  });

  final MedicineRepository repository;
  final XpRepository xp;
  final ReminderPlatform platform;
  final DateTime Function() clock;
  final Zone zone;

  /// The record for an answer given now, or at [at] if the user chose a time.
  DoseRecord answered(DoseAnswer answer, {DateTime? at}) {
    final time = at ?? clock();
    return DoseRecord.answered(answer, at: time, wall: zone.wall(time));
  }

  DoseRecord snoozed() {
    // Whole minutes, so doses snoozed together ring together.
    final until = clock().toUtc().add(snoozeFor + const Duration(seconds: 59));
    return DoseRecord.snoozed(
      DateTime.utc(
          until.year, until.month, until.day, until.hour, until.minute),
    );
  }

  /// Call once saved medicines are loaded, so that doses taken before the app
  /// had XP are remembered as such.
  Future<void> startXp(MedicineData data) async {
    try {
      await xp.start(data, Day.of(zone.wall(clock())));
    } catch (e) {
      debugPrint('Starting XP failed: $e'); // tried again with the next dose
    }
  }

  /// Adds XP to [record] if it says that a planned dose was taken. [data] is
  /// what was saved before.
  ///
  /// A problem with XP never stops a dose from being recorded.
  Future<DoseRecord> withXp(
    DoseKey key,
    DoseRecord record,
    MedicineData data,
  ) async {
    if (record.answer != DoseAnswer.taken) return record;
    final before = data.records[key];
    // Only the time was corrected.
    if (before?.answer == DoseAnswer.taken) {
      return record.withAward(before!.award);
    }
    if (!data.dosesOn(key.day).any((d) => d.key == key)) return record;
    try {
      final start = await xp.start(data, Day.of(zone.wall(clock())));
      if (!start.counts(key)) return record;
      final ledger = await xp.loadReadable();
      return record.withAward(ledger.forDose(Day.of(record.wall!)));
    } catch (e, stack) {
      debugPrint('Adding XP failed: $e\n$stack');
      return record;
    }
  }

  /// Applies a tap on a reminder's button. The tap may be on an old reminder,
  /// so it never changes a dose that already has an answer.
  Future<void> answerFromReminder(
    List<DoseKey> doses,
    DoseRecord Function() record,
  ) async {
    final data = await repository.load();
    final known = {for (final m in data.medicines) m.id};
    for (final key in doses) {
      if (data.records[key]?.answer != null) continue;
      if (!known.contains(key.medicineId)) continue;
      await repository.saveRecord(key, await withXp(key, record(), data));
    }
    // Only after saving. If saving fails, the nudges keep coming.
    await syncReminders();
  }

  /// Makes the phone's reminders match the saved data.
  ///
  /// With [rearm], sets every reminder again even if it seems to be there.
  /// Android silently drops alarms when an app is force-stopped.
  Future<void> syncReminders({bool rearm = false}) async {
    final plan = planReminders(await repository.load(), now: clock(), zone: zone);
    final wanted = {for (final r in plan.upcoming) r.id: r};
    final pending = await platform.pending();

    for (final id in pending.keys) {
      if (id != testReminderId && !wanted.containsKey(id)) {
        await platform.cancel(id);
      }
    }
    for (final id in await platform.showing()) {
      if (id != testReminderId && !plan.stillOpen.contains(id)) {
        await platform.cancel(id);
      }
    }
    for (final reminder in plan.upcoming) {
      if (rearm || pending[reminder.id] != reminder.payload) {
        await platform.schedule(reminder);
      }
    }
  }
}
