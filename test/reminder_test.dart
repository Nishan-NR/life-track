import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_data.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/reminders/dose_service.dart';
import 'package:flutter_application_1/reminders/reminder_planner.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), nine = ClockTime(21, 0);

Medicine medicine(String id, List<ClockTime> times, {String note = ''}) =>
    Medicine(id: id, plans: [
      MedicinePlan(
        from: Day(2020, 1, 1).at(const ClockTime(0, 0)),
        details: MedicineDetails(
            name: 'Name$id',
            note: note,
            times: times,
            weekdays: const [1, 2, 3, 4, 5, 6, 7]),
      ),
    ]);

void main() {
  final day = Day(2026, 12, 22);

  group('time zones', () {
    /// First reminders only, without nudges or the closing note.
    List<DateTime> firsts(MedicineData data, DateTime now, Zone zone) => [
          for (final r in planReminders(data, now: now, zone: zone).upcoming)
            if (r.doses.isNotEmpty && (r.id - 1000) % 4 == 0) r.at,
        ];

    test('rings at 8:00 local time in Kathmandu', () {
      final zone = NamedZone('Asia/Kathmandu');
      final now = zone.instant(day, const ClockTime(7, 0));
      final at = firsts(MedicineData(medicines: [medicine('a', [eight])]), now, zone);
      expect(at.first, DateTime.utc(2026, 12, 22, 2, 15));
      expect(at, hasLength(daysAhead + 1));
    });

    test('stays at 8:00 when the clocks change', () {
      final zone = NamedZone('America/New_York');
      final data = MedicineData(medicines: [medicine('a', [eight])]);
      // Clocks went forward on 8 March 2026 and back on 1 November 2026.
      for (final start in [Day(2026, 3, 6), Day(2026, 10, 30)]) {
        final at = firsts(data, zone.instant(start, const ClockTime(0, 0)), zone);
        expect({for (final t in at) clockTimeOf(zone.wall(t))}, {eight});
        expect({for (final t in at) Day.of(zone.wall(t))}, hasLength(at.length));
      }
    });

    test('a time skipped by a clock change still rings once that day', () {
      final zone = NamedZone('America/New_York');
      final data =
          MedicineData(medicines: [medicine('a', [const ClockTime(2, 30)])]);
      final start = Day(2026, 3, 8);
      final at = firsts(data, zone.instant(start, const ClockTime(0, 0)), zone);
      expect(at.where((t) => Day.of(zone.wall(t)) == start), hasLength(1));
    });

    test('follows the local clock after travelling', () {
      final data = MedicineData(medicines: [medicine('a', [eight])]);
      final now = DateTime.utc(2026, 12, 22);
      for (final name in ['Asia/Kathmandu', 'Europe/London', 'Asia/Tokyo']) {
        final zone = NamedZone(name);
        expect(clockTimeOf(zone.wall(firsts(data, now, zone).first)), eight);
      }
    });
  });

  group('text', () {
    final zone = NamedZone('Asia/Kathmandu');
    final now = zone.instant(day, const ClockTime(7, 0));
    final medicines = [
      medicine('A', [eight], note: 'my note'),
      medicine('B', [eight]),
    ];

    test('leaves out names and notes by default', () {
      final plan =
          planReminders(MedicineData(medicines: medicines), now: now, zone: zone);
      for (final r in plan.upcoming) {
        expect('${r.title} ${r.body}', isNot(contains('Name')));
        expect('${r.title} ${r.body}', isNot(contains('note')));
      }
      expect(plan.upcoming.first.body, '2 medicines. Planned for 8:00 AM');
    });

    test('shows names if the user turned them on', () {
      final r = planReminders(MedicineData(medicines: medicines, showNames: true),
              now: now, zone: zone)
          .upcoming
          .first;
      expect(r.title, 'NameA, NameB');
      expect(r.body, 'NameA: my note. Planned for 8:00 AM');
    });
  });

  test('stays within the limit and ends with a note to open the app', () {
    final zone = NamedZone('Asia/Kathmandu');
    final data = MedicineData(medicines: [
      medicine('a', [for (var h = 0; h < 24; h++) ClockTime(h, 0)]),
    ]);
    final plan = planReminders(data, now: zone.instant(day, eight), zone: zone);
    expect(plan.upcoming, hasLength(maxReminders + 1));
    expect(plan.upcoming.last.id, keepGoingId);
    expect({for (final r in plan.upcoming) r.id}, hasLength(maxReminders + 1));
    expect(planReminders(const MedicineData(), now: DateTime.now(), zone: zone).upcoming,
        isEmpty);
  });

  test('ids fit in 32 bits for many years', () {
    expect(reminderId(DateTime.utc(2100), nudgeCount), lessThan(0x7fffffff));
  });

  group('on the phone', () {
    final zone = NamedZone('Asia/Kathmandu');
    late DateTime now;
    late FakeStore store;
    late FakePhone phone;
    late DoseService service;

    void clockTo(int hour, int minute) {
      now = zone.instant(day, ClockTime(hour, minute));
      phone.ringUntil(now);
    }

    Iterable<Reminder> alarmsFor(ClockTime time) => phone.medicineAlarms
        .where((r) => r.doses.any((d) => d.day == day && d.time == time));
    DoseKey dose(String id, ClockTime time) => DoseKey(id, day, time);
    Future<Map<DoseKey, DoseRecord>> records() async =>
        (await MedicineRepository(store).load()).records;

    setUp(() async {
      store = FakeStore();
      phone = FakePhone();
      service = DoseService(
        repository: MedicineRepository(store),
        xp: XpRepository(store),
        platform: phone,
        clock: () => now,
        zone: zone,
      );
      clockTo(7, 0);
      await service.repository.saveMedicines([
        medicine('a', [eight, nine]),
        medicine('b', [eight]),
      ]);
      await service.syncReminders();
    });

    test('one reminder and three nudges per time', () {
      expect(
        [for (final r in alarmsFor(eight)) clockTimeOf(zone.wall(r.at)).label],
        ['8:00 AM', '8:10 AM', '8:20 AM', '8:30 AM'],
      );
      expect([for (final r in alarmsFor(eight)) r.isLast],
          [false, false, false, true]);
    });

    test('Taken records the time, and removes the reminder and its nudges',
        () async {
      clockTo(8, 12);
      expect(phone.onScreen, hasLength(2));
      await service.answerFromReminder(phone.onScreen.values.first.doses,
          () => service.answered(DoseAnswer.taken));

      final saved = await records();
      expect(saved.keys, {dose('a', eight), dose('b', eight)});
      expect(saved[dose('a', eight)]!.at, now);
      expect(saved[dose('a', eight)]!.wall, day.at(const ClockTime(8, 12)));
      expect(phone.onScreen, isEmpty);
      expect(alarmsFor(eight), isEmpty);
      expect(alarmsFor(nine), hasLength(4), reason: 'the evening is untouched');
    });

    test('Skip also stops the nudges', () async {
      clockTo(8, 1);
      await service.answerFromReminder(phone.onScreen.values.first.doses,
          () => service.answered(DoseAnswer.skipped));
      expect(alarmsFor(eight), isEmpty);
      expect((await records())[dose('b', eight)]!.answer, DoseAnswer.skipped);
    });

    test('Snooze replaces the nudges with new ones from the later time',
        () async {
      clockTo(8, 5);
      await service.answerFromReminder(
          phone.onScreen.values.first.doses, service.snoozed);
      expect(phone.onScreen, isEmpty);
      expect(
        [for (final r in alarmsFor(eight)) clockTimeOf(zone.wall(r.at)).label],
        ['8:15 AM', '8:25 AM', '8:35 AM', '8:45 AM'],
      );
    });

    test('a tap on an old reminder never changes an answer', () async {
      clockTo(8, 1);
      final doses = phone.onScreen.values.first.doses;
      await service.answerFromReminder(
          doses, () => service.answered(DoseAnswer.taken));
      clockTo(8, 30);
      await service.answerFromReminder(
          doses, () => service.answered(DoseAnswer.skipped));
      await service.answerFromReminder(doses, service.snoozed);
      final record = (await records())[dose('a', eight)]!;
      expect(record.answer, DoseAnswer.taken);
      expect(record.wall, day.at(const ClockTime(8, 1)));
    });

    test('answering one of two medicines keeps reminding about the other',
        () async {
      clockTo(8, 1);
      await service.repository.saveRecord(
          dose('a', eight), service.answered(DoseAnswer.taken));
      await service.syncReminders();
      expect(phone.onScreen, hasLength(1));
      expect({for (final r in alarmsFor(eight)) ...r.doses}, {dose('b', eight)});
    });

    test('undo brings back the nudges that are still to come', () async {
      clockTo(8, 12);
      await service.answerFromReminder(phone.onScreen.values.first.doses,
          () => service.answered(DoseAnswer.taken));
      await service.repository.saveRecord(dose('a', eight), null);
      await service.syncReminders();
      expect(alarmsFor(eight), hasLength(2));
    });

    test('if saving fails, the reminder and nudges stay', () async {
      clockTo(8, 1);
      store.failWrites = true;
      await expectLater(
          service.answerFromReminder(phone.onScreen.values.first.doses,
              () => service.answered(DoseAnswer.taken)),
          throwsException);
      expect(phone.onScreen, hasLength(1));
      expect(alarmsFor(eight), hasLength(3));
    });

    test('syncing again changes nothing, but rearming sets everything',
        () async {
      final calls = phone.scheduleCalls;
      await service.syncReminders();
      expect(phone.scheduleCalls, calls);
      await service.syncReminders(rearm: true);
      expect(phone.scheduleCalls, calls * 2);
    });

    test('pausing and deleting remove the reminders', () async {
      final a = medicine('a', [eight, nine]);
      await service.repository.saveMedicines([
        a.withPlan(MedicinePlan(
            from: zone.wall(now), details: a.latest.details, paused: true)),
        medicine('b', [eight]).asDeleted(zone.wall(now)),
      ]);
      await service.syncReminders();
      expect(phone.alarms, isEmpty);
    });
  });
}
