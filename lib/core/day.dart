import 'clock_time.dart';

/// A calendar date with no time or time zone.
///
/// Everything that is scheduled should use [Day] and not [DateTime], so that
/// daylight saving and time zone changes can never shift it to another date.
class Day implements Comparable<Day> {
  /// Out-of-range values roll over, as in [DateTime]: 32 January is 1 February.
  factory Day(int year, int month, int day) =>
      Day._(DateTime.utc(year, month, day));

  /// The local calendar date of [time].
  factory Day.of(DateTime time) => Day(time.year, time.month, time.day);

  /// Reads the `yyyy-MM-dd` form written by [toString].
  factory Day.parse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (match != null) {
      final day = Day(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
      if (day.toString() == text) return day;
    }
    throw FormatException('Not a valid date', text);
  }

  const Day._(this._utc);

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// [DateTime.monday] to [DateTime.sunday].
  int get weekday => _utc.weekday;

  /// Local midnight, for date pickers and date formatting.
  DateTime toDateTime() => DateTime(year, month, day);

  /// The wall time [time] on this date. See `Zone`.
  DateTime at(ClockTime time) =>
      DateTime.utc(year, month, day, time.hour, time.minute);

  /// The Sunday on or before this day, on which its week starts.
  Day get sunday => addDays(-(weekday % 7));

  int daysUntil(Day other) => other._utc.difference(_utc).inDays;

  Day addDays(int days) => Day(year, month, day + days);

  bool isBefore(Day other) => _utc.isBefore(other._utc);
  bool isAfter(Day other) => _utc.isAfter(other._utc);

  @override
  int compareTo(Day other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is Day && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() =>
      '${'$year'.padLeft(4, '0')}-${'$month'.padLeft(2, '0')}-'
      '${'$day'.padLeft(2, '0')}';
}
