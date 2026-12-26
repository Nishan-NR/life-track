import '../core/day.dart';
import '../core/zone.dart';
import 'dose_record.dart';
import 'medicine.dart';

/// Everything saved about medicines.
class MedicineData {
  const MedicineData({
    this.medicines = const [],
    this.records = const {},
    this.showNames = false,
  });

  /// Includes deleted medicines, for the history.
  final List<Medicine> medicines;
  final Map<DoseKey, DoseRecord> records;

  /// Whether reminders may show medicine names.
  final bool showNames;

  List<Medicine> get current => [
        for (final m in medicines)
          if (!m.deleted) m,
      ];

  /// Doses planned for [day], in time order.
  List<Dose> dosesOn(Day day) => [
        for (final m in medicines) ...m.dosesOn(day),
      ]..sort((a, b) {
          final byTime = a.key.time.compareTo(b.key.time);
          return byTime != 0 ? byTime : a.details.name.compareTo(b.details.name);
        });

  /// Doses to show on the Today screen. This includes late doses from
  /// yesterday that are still waiting for an answer just after midnight.
  List<Dose> dosesForToday(DateTime now, Zone zone) {
    final today = Day.of(zone.wall(now));
    return [
      for (final d in dosesOn(today.addDays(-1)))
        if (const {DoseStatus.due, DoseStatus.snoozed}.contains(
          doseStatus(d.key, records[d.key], now: now, zone: zone),
        ))
          d,
      ...dosesOn(today),
    ];
  }

  /// The first dose in the week after [today], or null if there is none.
  Dose? nextDoseAfter(Day today) {
    for (var i = 1; i <= 7; i++) {
      final doses = dosesOn(today.addDays(i));
      if (doses.isNotEmpty) return doses.first;
    }
    return null;
  }

  /// The first day with any plan, or null if there are no medicines.
  Day? get firstDay {
    Day? first;
    for (final m in medicines) {
      final day = Day.of(m.plans.first.from);
      if (first == null || day.isBefore(first)) first = day;
    }
    return first;
  }
}
