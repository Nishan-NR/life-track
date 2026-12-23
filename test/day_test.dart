import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ignores the time of day', () {
    expect(Day.of(DateTime(2026, 12, 22)),
        Day.of(DateTime(2026, 12, 22, 23, 59, 59)));
  });

  test('adds days across months, years and leap days', () {
    expect(Day(2026, 12, 31).addDays(1), Day(2027, 1, 1));
    expect(Day(2028, 2, 28).addDays(1), Day(2028, 2, 29));
    expect(Day(2027, 2, 28).addDays(1), Day(2027, 3, 1));
    expect(Day(2027, 1, 1).addDays(-1), Day(2026, 12, 31));
  });

  test('stepping through two years never skips or repeats a date', () {
    var day = Day(2026, 1, 1);
    for (var i = 0; i < 730; i++) {
      final next = day.addDays(1);
      expect(next.isAfter(day), isTrue);
      expect(Day.of(next.toDateTime()), next);
      day = next;
    }
    expect(day, Day(2028, 1, 1));
  });

  test('text form round-trips and sorts by date', () {
    expect(Day(2027, 3, 5).toString(), '2027-03-05');
    expect(Day.parse('2027-03-05'), Day(2027, 3, 5));
    expect([Day(2027, 1, 1), Day(2026, 1, 2)]..sort(),
        [Day(2026, 1, 2), Day(2027, 1, 1)]);
  });

  test('rejects dates that do not exist', () {
    for (final text in ['2027-02-30', '2027-13-01', '2027-3-5', 'soon', '']) {
      expect(() => Day.parse(text), throwsFormatException, reason: text);
    }
  });
}
