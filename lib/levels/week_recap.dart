import '../core/day.dart';
import 'xp.dart';

/// One week, Sunday to Saturday. Everything comes from the ledger, so it always
/// agrees with the total XP, also after an undo.
///
/// With [things], the days count finished things and not XP.
class WeekRecap {
  WeekRecap(XpLedger ledger, Day day, {Map<Day, DayActivity>? things})
      : start = day.sunday,
        _xpByDay = things == null
            ? ledger.xpByDay
            : {for (final e in things.entries) e.key: e.value.total},
        workouts = _count(ledger.workouts, day.sunday),
        bosses = _count(ledger.bosses, day.sunday);

  /// A Sunday.
  final Day start;

  /// XP, or the number of finished things.
  final Map<Day, int> _xpByDay;

  /// Workouts finished, also those that gave no XP.
  final int workouts;

  /// Bosses beaten.
  final int bosses;

  Day get end => start.addDays(6);
  List<Day> get days => [for (var i = 0; i < 7; i++) start.addDays(i)];

  int xpOn(Day day) => _xpByDay[day] ?? 0;
  int get xp => days.fold(0, (sum, d) => sum + xpOn(d));

  static int _count(List<XpAward> awards, Day sunday) => awards
      .where((a) => a.day.sunday == sunday)
      .length;

  /// The Sunday of the first week with anything in it, or of [today].
  static Day firstWeek(XpLedger ledger, Day today) => ledger.xpByDay.keys
      .fold(today, (first, d) => d.isBefore(first) ? d : first)
      .sunday;
}
