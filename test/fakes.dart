import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/reminders/reminder_planner.dart';
import 'package:flutter_application_1/reminders/reminder_platform.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Keeps the encoded text, so it goes through real JSON like the device store.
class FakeStore implements JsonStore {
  final saved = <String, String>{};
  bool failWrites = false;

  @override
  Future<Object?> read(String collection) async {
    final text = saved[collection];
    return text == null ? null : jsonDecode(text);
  }

  @override
  Future<Map<String, Object?>> readAll(String prefix) async => {
        for (final MapEntry(:key, :value) in saved.entries)
          if (key.startsWith(prefix)) key: jsonDecode(value),
      };

  @override
  Future<void> write(String collection, Object json) async {
    if (failWrites) throw Exception('disk full');
    saved[collection] = jsonEncode(json);
  }

  @override
  Future<void> remove(String collection) async {
    if (failWrites) throw Exception('disk full');
    saved.remove(collection);
  }
}

/// A named time zone, so tests do not depend on this computer's.
class NamedZone implements Zone {
  NamedZone(String name) : _location = _find(name);

  static tz.Location _find(String name) {
    tzdata.initializeTimeZones();
    return tz.getLocation(name);
  }

  final tz.Location _location;

  @override
  DateTime instant(Day day, ClockTime time) => DateTime.fromMillisecondsSinceEpoch(
        tz.TZDateTime(_location, day.year, day.month, day.day, time.hour,
                time.minute)
            .millisecondsSinceEpoch,
        isUtc: true,
      );

  @override
  DateTime wall(DateTime instant) {
    final t = tz.TZDateTime.from(instant, _location);
    return DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second);
  }
}

/// Behaves like the phone: alarms that are due move to the screen.
class FakePhone implements ReminderPlatform {
  final alarms = <int, Reminder>{};
  final onScreen = <int, Reminder>{};
  ReminderHealth healthNow = ReminderHealth.ok;
  bool failing = false;
  int scheduleCalls = 0;

  List<Reminder> get medicineAlarms => [
        for (final r in alarms.values)
          if (r.doses.isNotEmpty) r,
      ]..sort((a, b) => a.at.compareTo(b.at));

  void ringUntil(DateTime now) {
    for (final r in alarms.values.toList()) {
      if (r.at.isAfter(now)) continue;
      alarms.remove(r.id);
      onScreen[r.id] = r;
    }
  }

  @override
  Future<Map<int, String?>> pending() async {
    if (failing) throw Exception('no alarms for you');
    return {for (final r in alarms.values) r.id: r.payload};
  }

  @override
  Future<Set<int>> showing() async => onScreen.keys.toSet();

  @override
  Future<void> schedule(Reminder reminder) async {
    scheduleCalls++;
    alarms[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async {
    alarms.remove(id);
    onScreen.remove(id);
  }

  @override
  Future<ReminderHealth> health() async => healthNow;

  @override
  Future<void> askPermission() async => healthNow = ReminderHealth.ok;

  @override
  Future<void> scheduleTest(DateTime at) async {}
}

/// Uses the phone's own font, for checks of what fits on a screen. The normal
/// test font is much wider.
Future<void> loadPhoneFont() async {
  final folder = '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final name in ['Regular', 'Medium', 'Bold', 'Black']) {
    final bytes = File('$folder/Roboto-$name.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
