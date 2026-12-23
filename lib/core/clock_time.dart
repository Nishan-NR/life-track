/// A time of day, to the minute.
class ClockTime implements Comparable<ClockTime> {
  const ClockTime(this.hour, this.minute)
      : assert(hour >= 0 && hour < 24 && minute >= 0 && minute < 60);

  /// Reads the `HH:mm` form written by [toString].
  factory ClockTime.parse(String text) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(text);
    if (match == null) throw FormatException('Not a valid time', text);
    return ClockTime(int.parse(match[1]!), int.parse(match[2]!));
  }

  final int hour;
  final int minute;

  int get _minutes => hour * 60 + minute;

  /// For example `8:05 PM`.
  String get label {
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$hour12:${'$minute'.padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  int compareTo(ClockTime other) => _minutes.compareTo(other._minutes);

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other._minutes == _minutes;

  @override
  int get hashCode => _minutes;

  @override
  String toString() =>
      '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
}
