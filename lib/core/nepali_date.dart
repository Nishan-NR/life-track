import 'package:nepali_utils/nepali_utils.dart';

import 'day.dart';

const _months = [
  'Baisakh', 'Jestha', 'Asar', 'Shrawan', 'Bhadra', 'Ashwin', //
  'Kartik', 'Mangsir', 'Poush', 'Magh', 'Falgun', 'Chaitra',
];

/// The Bikram Sambat date, such as `8 Poush 2083 BS`. Works offline.
String nepaliDateLabel(Day day) {
  // UTC, so that the time zone can never shift it to another date.
  final date = DateTime.utc(day.year, day.month, day.day).toNepaliDateTime();
  return '${date.day} ${_months[date.month - 1]} ${date.year} BS';
}
