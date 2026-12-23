import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), noon = ClockTime(12, 0), nine = ClockTime(21, 0);
const daily = [1, 2, 3, 4, 5, 6, 7];

void main() {
  final tuesday = Day(2026, 12, 22);

  MedicineDetails details({
    List<ClockTime> times = const [nine, eight],
    List<int> days = daily,
    String name = 'A',
  }) =>
      MedicineDetails(name: name, times: times, weekdays: days);
  List<String> times(Medicine m, Day day) =>
      [for (final d in m.dosesOn(day)) '${d.key.time}'];

  test('clock times read, sort and label correctly', () {
    expect(ClockTime.parse('08:05').label, '8:05 AM');
    expect(const ClockTime(0, 0).label, '12:00 AM');
    expect(const ClockTime(12, 0).label, '12:00 PM');
    expect(const ClockTime(23, 59).label, '11:59 PM');
    for (final text in ['24:00', '8:00', '08:60', '']) {
      expect(() => ClockTime.parse(text), throwsFormatException);
    }
    expect(details(times: [nine, eight, nine]).times, [eight, nine]);
  });

  test('every day and chosen weekdays', () {
    final from = tuesday.at(const ClockTime(0, 0));
    final every = Medicine(
        id: 'a', plans: [MedicinePlan(from: from, details: details())]);
    final some = Medicine(id: 'b', plans: [
      MedicinePlan(
          from: from,
          details: details(days: [DateTime.tuesday, DateTime.friday])),
    ]);
    for (var i = 0; i < 14; i++) {
      final day = tuesday.addDays(i);
      expect(times(every, day), ['08:00', '21:00']);
      expect(some.dosesOn(day).isNotEmpty,
          day.weekday == DateTime.tuesday || day.weekday == DateTime.friday);
    }
    expect(every.dosesOn(tuesday.addDays(-1)), isEmpty);
  });

  test('a new medicine has no doses before it was added', () {
    final m = Medicine(
        id: 'a', plans: [MedicinePlan(from: tuesday.at(noon), details: details())]);
    expect(times(m, tuesday), ['21:00']);
  });

  test('a change starting now keeps doses that have passed', () {
    final m = Medicine(id: 'a', plans: [
      MedicinePlan(from: tuesday.addDays(-5).at(noon), details: details()),
    ]).withPlan(MedicinePlan(
      from: tuesday.at(noon),
      details: details(name: 'B', times: [const ClockTime(22, 0)]),
    ));
    final today = m.dosesOn(tuesday).toList();
    expect([for (final d in today) '${d.key.time} ${d.details.name}'],
        ['08:00 A', '22:00 B']);
    expect(times(m, tuesday.addDays(-1)), ['08:00', '21:00']);
    expect(times(m, tuesday.addDays(1)), ['22:00']);
  });

  test('a second change replaces one that has not started', () {
    final m = Medicine(id: 'a', plans: [
      MedicinePlan(from: tuesday.addDays(-5).at(noon), details: details()),
    ])
        .withPlan(MedicinePlan(
            from: tuesday.addDays(1).at(const ClockTime(0, 0)),
            details: details(times: [noon])))
        .withPlan(MedicinePlan(
            from: tuesday.at(noon), details: details(times: [nine])));
    expect(m.plans, hasLength(2));
    expect(times(m, tuesday.addDays(1)), ['21:00']);
  });

  test('pausing, resuming and deleting only affect later doses', () {
    var m = Medicine(id: 'a', plans: [
      MedicinePlan(from: tuesday.addDays(-5).at(noon), details: details()),
    ]);
    m = m.withPlan(
        MedicinePlan(from: tuesday.at(noon), details: details(), paused: true));
    expect(times(m, tuesday), ['08:00']);
    expect(times(m, tuesday.addDays(1)), isEmpty);

    m = m.withPlan(
        MedicinePlan(from: tuesday.addDays(2).at(noon), details: details()));
    expect(times(m, tuesday.addDays(1)), isEmpty);
    expect(times(m, tuesday.addDays(2)), ['21:00']);

    m = m.asDeleted(tuesday.addDays(3).at(noon));
    expect(times(m, tuesday.addDays(3)), ['08:00']);
    expect(times(m, tuesday.addDays(4)), isEmpty);
    expect(MedicineData(medicines: [m]).current, isEmpty);
  });

  test('status goes from upcoming to due to not recorded', () {
    final zone = NamedZone('Asia/Kathmandu');
    final key = DoseKey('a', tuesday, eight);
    final due = zone.instant(tuesday, eight);
    DoseStatus at(int minutes, [DoseRecord? record]) => doseStatus(key, record,
        now: due.add(Duration(minutes: minutes)), zone: zone);

    expect(at(-1), DoseStatus.upcoming);
    expect(at(0), DoseStatus.due);
    expect(at(39), DoseStatus.due);
    expect(at(40), DoseStatus.notRecorded);
    final snoozed = DoseRecord.snoozed(due.add(const Duration(minutes: 60)));
    expect(at(59, snoozed), DoseStatus.snoozed);
    expect(at(60, snoozed), DoseStatus.due);
    expect(at(100, snoozed), DoseStatus.notRecorded);
  });

  test('a late dose from yesterday stays on Today just after midnight', () {
    final zone = NamedZone('Asia/Kathmandu');
    final data = MedicineData(medicines: [
      Medicine(id: 'a', plans: [
        MedicinePlan(
            from: tuesday.addDays(-5).at(noon),
            details: details(times: [const ClockTime(23, 50)])),
      ]),
    ]);
    List<Day> daysAt(ClockTime time) => [
          for (final d
              in data.dosesForToday(zone.instant(tuesday, time), zone))
            d.key.day,
        ];
    expect(daysAt(const ClockTime(0, 5)), [tuesday.addDays(-1), tuesday]);
    expect(daysAt(const ClockTime(1, 0)), [tuesday]);
  });
}
