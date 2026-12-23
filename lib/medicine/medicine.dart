import '../core/clock_time.dart';
import '../core/day.dart';

/// What the user typed about a medicine.
class MedicineDetails {
  MedicineDetails({
    required String name,
    String note = '',
    required Iterable<ClockTime> times,
    required Iterable<int> weekdays,
  })  : name = name.trim(),
        note = note.trim(),
        times = List.unmodifiable(times.toSet().toList()..sort()),
        weekdays = Set.unmodifiable(weekdays.toSet());

  final String name;

  /// An optional dose note, in the user's own words.
  final String note;

  final List<ClockTime> times;

  /// [DateTime.monday] to [DateTime.sunday].
  final Set<int> weekdays;

  bool get isEveryDay => weekdays.length == 7;

  bool sameScheduleAs(MedicineDetails other) =>
      '$times' == '${other.times}' &&
      weekdays.length == other.weekdays.length &&
      weekdays.containsAll(other.weekdays);
}

/// The details that apply from [from] until the next plan starts.
///
/// Changes add a plan instead of altering an old one, so past doses always
/// show what was planned at the time.
class MedicinePlan {
  const MedicinePlan({
    required this.from,
    required this.details,
    this.paused = false,
  });

  factory MedicinePlan.fromJson(Map<String, Object?> json) => MedicinePlan(
        from: DateTime.parse(json['from'] as String),
        paused: json['paused'] as bool? ?? false,
        details: MedicineDetails(
          name: json['name'] as String,
          note: json['note'] as String? ?? '',
          times: [
            for (final t in json['times'] as List<Object?>)
              ClockTime.parse(t as String),
          ],
          weekdays: [
            for (final d in json['weekdays'] as List<Object?>) d as int,
          ],
        ),
      );

  /// A wall time, so that travelling does not move it. See `Zone`.
  final DateTime from;
  final MedicineDetails details;
  final bool paused;

  Map<String, Object?> toJson() => {
        'from': from.toIso8601String(),
        if (paused) 'paused': true,
        'name': details.name,
        if (details.note.isNotEmpty) 'note': details.note,
        'times': [for (final t in details.times) '$t'],
        'weekdays': details.weekdays.toList()..sort(),
      };
}

class Medicine {
  Medicine({
    required this.id,
    required List<MedicinePlan> plans,
    this.deleted = false,
  })  : assert(plans.isNotEmpty),
        plans = List.unmodifiable(plans);

  factory Medicine.fromJson(Map<String, Object?> json) => Medicine(
        id: json['id'] as String,
        deleted: json['deleted'] as bool? ?? false,
        plans: [
          for (final p in json['plans'] as List<Object?>)
            MedicinePlan.fromJson(p as Map<String, Object?>),
        ],
      );

  final String id;

  /// Oldest first.
  final List<MedicinePlan> plans;

  /// A deleted medicine has no more doses, but its history is kept.
  final bool deleted;

  MedicinePlan get latest => plans.last;

  /// Whether the latest plan has yet to start.
  bool startsLater(DateTime wallNow) => latest.from.isAfter(wallNow);

  /// The plan in force at [wall], or null before the first one starts.
  MedicinePlan? planAt(DateTime wall) {
    for (final plan in plans.reversed) {
      if (!plan.from.isAfter(wall)) return plan;
    }
    return null;
  }

  /// Replaces everything planned from [plan] onwards.
  Medicine withPlan(MedicinePlan plan, {bool deleted = false}) => Medicine(
        id: id,
        deleted: deleted,
        plans: [
          for (final p in plans)
            if (p.from.isBefore(plan.from)) p,
          plan,
        ],
      );

  /// Stops all doses after [wall].
  Medicine asDeleted(DateTime wall) => withPlan(
        MedicinePlan(
          from: wall,
          details: (planAt(wall) ?? latest).details,
          paused: true,
        ),
        deleted: true,
      );

  Iterable<Dose> dosesOn(Day day) sync* {
    for (final (i, plan) in plans.indexed) {
      if (plan.paused || !plan.details.weekdays.contains(day.weekday)) continue;
      final end = i + 1 < plans.length ? plans[i + 1].from : null;
      for (final time in plan.details.times) {
        final wall = day.at(time);
        if (wall.isBefore(plan.from)) continue;
        if (end != null && !wall.isBefore(end)) continue;
        yield Dose(DoseKey(id, day, time), plan.details);
      }
    }
  }

  Map<String, Object?> toJson() => {
        'id': id,
        if (deleted) 'deleted': true,
        'plans': [for (final p in plans) p.toJson()],
      };
}

/// Identifies one planned dose. Its text form is used for saving.
class DoseKey {
  const DoseKey(this.medicineId, this.day, this.time);

  factory DoseKey.parse(String text) {
    final parts = text.split('|');
    if (parts.length != 3) throw FormatException('Not a dose', text);
    return DoseKey(parts[0], Day.parse(parts[1]), ClockTime.parse(parts[2]));
  }

  final String medicineId;
  final Day day;
  final ClockTime time;

  @override
  bool operator ==(Object other) =>
      other is DoseKey &&
      other.medicineId == medicineId &&
      other.day == day &&
      other.time == time;

  @override
  int get hashCode => Object.hash(medicineId, day, time);

  @override
  String toString() => '$medicineId|$day|$time';
}

class Dose {
  const Dose(this.key, this.details);

  final DoseKey key;

  /// The details as they were planned for this dose.
  final MedicineDetails details;
}
