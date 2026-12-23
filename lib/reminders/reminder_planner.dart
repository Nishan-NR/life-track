import 'dart:convert';

import '../core/day.dart';
import '../core/zone.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_data.dart';

/// Reminders are set this many days ahead, and topped up each time the app is
/// opened or a reminder is answered.
const daysAhead = 30;

/// Nudges are set for fewer days, to stay well below Android's alarm limit.
const nudgeDaysAhead = 3;
const maxReminders = 200;

const keepGoingId = 2;

/// One notification to show at one moment.
class Reminder {
  const Reminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    this.doses = const [],
    this.isLast = true,
  });

  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// The doses its buttons answer.
  final List<DoseKey> doses;

  /// Whether no further nudge follows this one.
  final bool isLast;

  /// Identifies this exact reminder, so a changed one can be told apart.
  String get payload => jsonEncode({
        'at': at.toUtc().toIso8601String(),
        'text': '$title\n$body',
        'last': isLast,
        'doses': [for (final d in doses) '$d'],
      });

  static List<DoseKey> dosesIn(String? payload) {
    if (payload == null) return const [];
    final json = jsonDecode(payload) as Map<String, Object?>;
    return [
      for (final d in json['doses'] as List<Object?>? ?? const [])
        DoseKey.parse(d as String),
    ];
  }
}

class ReminderPlan {
  const ReminderPlan(this.upcoming, this.stillOpen);

  /// What should be set from now on, soonest first.
  final List<Reminder> upcoming;

  /// Ids that may still be showing, because a dose behind them is unanswered.
  final Set<int> stillOpen;
}

/// Works out every reminder that should exist, from the saved data alone.
///
/// Doses that ring at the same minute share one reminder. Otherwise, with names
/// hidden, there would be two identical reminders and no way to tell which
/// medicine a tap on "Taken" was for.
ReminderPlan planReminders(
  MedicineData data, {
  required DateTime now,
  required Zone zone,
}) {
  final today = Day.of(zone.wall(now));
  final groups = <DateTime, List<Dose>>{};
  for (var i = -1; i <= daysAhead; i++) {
    for (final dose in data.dosesOn(today.addDays(i))) {
      final record = data.records[dose.key];
      if (record?.answer != null) continue;
      final start = reminderStart(dose.key, record, zone).toUtc();
      groups.putIfAbsent(start, () => []).add(dose);
    }
  }

  final reminders = <Reminder>[];
  final stillOpen = <int>{};
  final nudgeLimit = now.add(const Duration(days: nudgeDaysAhead));
  for (final MapEntry(key: start, value: doses) in groups.entries) {
    final nudges = start.isBefore(nudgeLimit) ? nudgeCount : 0;
    final (title, body) = _text(doses, showNames: data.showNames);
    for (var n = 0; n <= nudges; n++) {
      final id = reminderId(start, n);
      final at = start.add(nudgeEvery * n);
      stillOpen.add(id);
      if (!at.isAfter(now)) continue;
      reminders.add(
        Reminder(
          id: id,
          at: at,
          title: title,
          body: body,
          doses: [for (final d in doses) d.key],
          isLast: n == nudges,
        ),
      );
    }
  }
  reminders.sort((a, b) => a.at.compareTo(b.at));
  final upcoming = reminders.take(maxReminders).toList();

  // If the app is not touched for weeks, say so instead of going quiet.
  if (upcoming.isNotEmpty) {
    upcoming.add(
      Reminder(
        id: keepGoingId,
        at: upcoming.last.at.add(const Duration(hours: 1)),
        title: 'Open Life_Track to keep reminders on',
        body: 'Reminders are set a few weeks at a time.',
      ),
    );
    stillOpen.add(keepGoingId);
  }
  return ReminderPlan(upcoming, stillOpen);
}

(String, String) _text(List<Dose> doses, {required bool showNames}) {
  final times = {for (final d in doses) d.key.time}.toList()..sort();
  final planned = 'Planned for ${times.map((t) => t.label).join(' and ')}';
  if (!showNames) {
    return (
      'Medicine reminder',
      doses.length == 1 ? planned : '${doses.length} medicines. $planned',
    );
  }
  return (
    doses.map((d) => d.details.name).join(', '),
    [
      for (final d in doses)
        if (d.details.note.isNotEmpty)
          doses.length == 1
              ? d.details.note
              : '${d.details.name}: ${d.details.note}',
      planned,
    ].join('. '),
  );
}

/// A stable id for nudge [n] of the reminders starting at [start].
///
/// Android ids are 32-bit. Minutes since 2020, times 4, are unique until 2500.
int reminderId(DateTime start, int n) {
  assert(n >= 0 && n <= nudgeCount && nudgeCount < 4);
  final minutes = start.toUtc().difference(DateTime.utc(2020)).inMinutes;
  return 1000 + minutes * 4 + n;
}
