import '../core/zone.dart';
import '../levels/xp.dart';
import 'medicine.dart';

enum DoseAnswer { taken, skipped }

/// What the user said about one dose. A dose without a record is unanswered.
class DoseRecord {
  /// [at] is the moment it was taken or skipped, and [wall] is what the user's
  /// clock showed then.
  const DoseRecord.answered(
    DoseAnswer this.answer, {
    required DateTime this.at,
    required DateTime this.wall,
    this.award,
  }) : snoozedUntil = null;

  const DoseRecord.snoozed(DateTime this.snoozedUntil)
      : answer = null,
        at = null,
        wall = null,
        award = null;

  factory DoseRecord.fromJson(Map<String, Object?> json) =>
      switch (json['answer']) {
        null => DoseRecord.snoozed(DateTime.parse(json['until'] as String)),
        final String answer => DoseRecord.answered(
            DoseAnswer.values.firstWhere(
              (a) => a.name == answer,
              orElse: () => throw FormatException('Unknown answer', answer),
            ),
            at: DateTime.parse(json['at'] as String),
            wall: DateTime.parse(json['wall'] as String),
            award: switch (json['award'] as Map<String, Object?>?) {
              null => null,
              final award => XpAward.fromJson(award),
            },
          ),
        final other => throw FormatException('Unknown answer: $other'),
      };

  final DoseAnswer? answer;
  final DateTime? at;
  final DateTime? wall;
  final DateTime? snoozedUntil;

  /// The XP given for taking it. Null if skipped, or taken before the app had
  /// XP.
  final XpAward? award;

  DoseRecord withAward(XpAward? award) =>
      DoseRecord.answered(answer!, at: at!, wall: wall!, award: award);

  Map<String, Object?> toJson() => answer == null
      ? {'until': snoozedUntil!.toUtc().toIso8601String()}
      : {
          'answer': answer!.name,
          'at': at!.toUtc().toIso8601String(),
          'wall': wall!.toIso8601String(),
          if (award != null) 'award': award!.toJson(),
        };
}

/// How many times a reminder repeats if there is no answer, and how often.
const nudgeCount = 3;
const nudgeEvery = Duration(minutes: 10);
const snoozeFor = Duration(minutes: 10);

enum DoseStatus { upcoming, snoozed, due, notRecorded, taken, skipped }

/// When the first reminder for a dose rings: its planned time, or the end of a
/// snooze.
DateTime reminderStart(DoseKey key, DoseRecord? record, Zone zone) =>
    record?.snoozedUntil ?? zone.instant(key.day, key.time);

DoseStatus doseStatus(
  DoseKey key,
  DoseRecord? record, {
  required DateTime now,
  required Zone zone,
}) {
  switch (record?.answer) {
    case DoseAnswer.taken:
      return DoseStatus.taken;
    case DoseAnswer.skipped:
      return DoseStatus.skipped;
    case null:
      final start = reminderStart(key, record, zone);
      if (now.isBefore(start)) {
        return record == null ? DoseStatus.upcoming : DoseStatus.snoozed;
      }
      // Stays due until one more interval after the last nudge.
      return now.isBefore(start.add(nudgeEvery * (nudgeCount + 1)))
          ? DoseStatus.due
          : DoseStatus.notRecorded;
  }
}
