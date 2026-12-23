import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clock_time.dart';
import 'day.dart';

/// Converts between moments in time and what a clock on the wall shows.
///
/// Wall times are held in UTC [DateTime]s, only so that they compare and
/// format predictably. They are not moments in time.
abstract interface class Zone {
  /// The moment at which local clocks show [time] on [day].
  DateTime instant(Day day, ClockTime time);

  /// What local clocks show at [instant].
  DateTime wall(DateTime instant);
}

/// The time zone the device is set to right now.
class DeviceZone implements Zone {
  const DeviceZone();

  @override
  DateTime instant(Day day, ClockTime time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute).toUtc();

  @override
  DateTime wall(DateTime instant) {
    final t = instant.toLocal();
    return DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second);
  }
}

final zoneProvider = Provider<Zone>((ref) => const DeviceZone());

ClockTime clockTimeOf(DateTime wall) => ClockTime(wall.hour, wall.minute);
