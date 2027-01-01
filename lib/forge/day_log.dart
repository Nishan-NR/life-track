import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/zone.dart';
import 'activity.dart';
import 'activity_controller.dart';
import 'forge_controller.dart';
import 'health.dart';
import 'health_controller.dart';
import 'lift_controller.dart';
import 'lifts.dart';
import 'pushup_controller.dart';
import 'pushups.dart';
import 'session.dart';
import 'weight.dart';

/// One finished workout of any kind, ready to show.
class DoneWorkout {
  const DoneWorkout({
    required this.name,
    required this.icon,
    required this.startedAt,
    required this.seconds,
    this.activityId,
    this.bySets = false,
    this.sets = 0,
    this.reps = 0,
    this.jumps,
    this.meters,
    this.details = const [],
    this.fromHealth = false,
  });

  DoneWorkout.of(ActivityLog log, {int? meters, LiftBook? lifts})
      : this(
          name: log.activity.name,
          icon: log.activity.icon,
          activityId: log.activity.id,
          startedAt: log.startedAt,
          seconds: log.seconds,
          bySets: log.activity.tracking == Tracking.sets,
          sets: log.exercises.fold(0, (sum, e) => sum + e.reps.length),
          reps: log.exercises
              .expand((e) => e.reps)
              .fold(0, (sum, reps) => sum + reps),
          jumps: log.jumps,
          meters: meters,
          details: [
            for (final e in log.exercises)
              _lifted(log.id, e.name, e.sets, lifts),
          ],
        );

  /// One from the loop, or planned for a date.
  factory DoneWorkout.planned(FinishedWorkout finished, {LiftBook? lifts}) {
    final session = finished.session;
    final exercises = session.workout.exercises.indexed;
    return DoneWorkout(
      name: session.workout.name,
      icon: 'weights',
      startedAt: session.startedAt,
      seconds: (session.lastTick ?? session.startedAt)
          .difference(session.startedAt)
          .inSeconds
          .clamp(0, 1 << 31),
      bySets: true,
      sets: session.done,
      reps: [
        for (final (i, e) in exercises)
          if (session.hasWeight(i))
            for (final s in session.liftsOf(i)) s.reps
          else if (!e.timed)
            session.doneOf(i) * e.amount,
      ].fold(0, (sum, reps) => sum + reps),
      details: [
        for (final (i, e) in exercises)
          if (session.hasWeight(i) && session.doneOf(i) > 0)
            _lifted(session.id, e.name, session.liftsOf(i), lifts)
          else if (session.doneOf(i) > 0)
            '${e.name}: ${session.doneOf(i)} x ${e.amount} '
                '${e.timed ? 's' : 'reps'}',
      ],
    );
  }

  DoneWorkout.fromRun(HealthRun run)
      : this(
          name: Activity.running.name,
          icon: Activity.running.icon,
          activityId: Activity.running.id,
          startedAt: run.startedAt,
          seconds: run.seconds,
          meters: run.meters,
          fromHealth: true,
        );

  /// For example "Squat: 40 kg x 10, 50 kg x 8, new best".
  static String _lifted(
    String logId,
    String name,
    List<LiftSet> sets,
    LiftBook? lifts,
  ) =>
      [
        '$name: ${liftsLabel(sets, lifts?.unitOf(name) ?? WeightUnit.kg)}',
        if (lifts?.recordOf(logId, name) != null) 'new best',
      ].join(', ');

  final String name;
  final String icon;

  /// Null for a planned workout.
  final String? activityId;
  final DateTime startedAt;
  final int seconds;
  final bool bySets;
  final int sets;
  final int reps;
  final int? jumps;
  final int? meters;

  /// A line for each exercise.
  final List<String> details;
  final bool fromHealth;

  /// Time or reps, such as "32 min, 5.1 km" or "4 sets, 40 reps".
  String get summary => [
        if (bySets) ...[
          sets == 1 ? '1 set' : '$sets sets',
          if (reps > 0) reps == 1 ? '1 rep' : '$reps reps',
        ] else
          durationLabel(seconds),
        if (jumps case final jumps?) jumps == 1 ? '1 jump' : '$jumps jumps',
        if (meters case final meters? when meters > 0) distanceLabel(meters),
      ].join(', ');
}

/// What was done on one day.
class DayLog {
  const DayLog({
    this.workouts = const [],
    this.health,
    this.pushups = 0,
    this.pushupsDone = false,
    this.pushupsLabel = '',
  });

  /// In the order they were started.
  final List<DoneWorkout> workouts;
  final HealthDay? health;
  final int pushups;

  /// Whether the day's count was reached.
  final bool pushupsDone;

  /// Such as "12 of 20" or "30, new best".
  final String pushupsLabel;

  int get seconds => workouts.fold(0, (sum, w) => sum + w.seconds);
}

/// For example "45 s", "32 min" or "1 h 5 min".
String durationLabel(int seconds) {
  if (seconds < 60) return '$seconds s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes min';
  return minutes % 60 == 0
      ? '${minutes ~/ 60} h'
      : '${minutes ~/ 60} h ${minutes % 60} min';
}

String distanceLabel(int meters) => meters < 1000
    ? '$meters m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

/// All days with something done, put together from every source.
///
/// A run is often recorded twice: with the timer here, and by a watch or
/// another app. Then it shows once, with the time from here and the distance
/// from Health Connect. Nothing saved is changed.
Map<Day, DayLog> dayLogs({
  required List<FinishedWorkout> planned,
  required List<ActivityLog> logs,
  required HealthData health,
  required Zone zone,
  Pushups? pushups,
  LiftBook? lifts,
}) {
  final days = <Day, List<DoneWorkout>>{};
  void add(Day day, DoneWorkout done) => days.putIfAbsent(day, () => []).add(done);

  final timed = [
    for (final l in logs)
      if (l.activity.id == Activity.running.id)
        (
          log: l,
          from: l.startedAt,
          to: l.startedAt.add(Duration(seconds: l.seconds)),
        ),
  ];
  final meters = <String, int>{};
  final kept = <HealthRun>[];
  final runs = [...health.runs]
    ..sort((a, b) => b.seconds.compareTo(a.seconds));
  for (final run in runs) {
    final same = timed
        .where((t) => _same(t.from, t.to, run.startedAt, run.endedAt))
        .firstOrNull;
    if (same != null) {
      // Two apps may have the same run, so the longest distance, not the sum.
      final old = meters[same.log.id] ?? 0;
      if ((run.meters ?? 0) > old) meters[same.log.id] = run.meters!;
    } else if (!kept.any(
      (k) => _same(k.startedAt, k.endedAt, run.startedAt, run.endedAt),
    )) {
      kept.add(run);
    }
  }

  for (final p in planned) {
    add(p.day, DoneWorkout.planned(p, lifts: lifts));
  }
  for (final l in logs) {
    add(l.day, DoneWorkout.of(l, meters: meters[l.id], lifts: lifts));
  }
  for (final run in kept) {
    add(Day.of(zone.wall(run.startedAt)), DoneWorkout.fromRun(run));
  }
  return {
    for (final day in {
      ...days.keys,
      ...health.days.keys,
      for (final d in pushups?.days.entries ?? <MapEntry<Day, PushupDay>>[])
        if (d.value.total > 0) d.key,
    })
      day: DayLog(
        workouts: (days[day] ?? [])
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt)),
        health: health.days[day],
        pushups: pushups?.totalOn(day) ?? 0,
        pushupsDone: pushups?.days[day]?.done ?? false,
        pushupsLabel: pushups?.labelOf(day) ?? '',
      ),
  };
}

/// Whether two stretches of time share more than half of the shorter one.
bool _same(DateTime from1, DateTime to1, DateTime from2, DateTime to2) {
  final from = from1.isAfter(from2) ? from1 : from2;
  final to = to1.isBefore(to2) ? to1 : to2;
  final shared = to.difference(from).inSeconds;
  final a = to1.difference(from1).inSeconds, b = to2.difference(from2).inSeconds;
  return shared > 0 && shared * 2 > (a < b ? a : b);
}

/// Empty while loading. What can't be read is left out, and its own screen
/// says so.
final dayLogsProvider = Provider<Map<Day, DayLog>>(
  (ref) => dayLogs(
    planned: ref.watch(forgeProvider).value?.history ?? const [],
    logs: ref.watch(activityProvider).value?.logs ?? const [],
    health: ref.watch(healthProvider).value ?? const HealthData(),
    zone: ref.watch(zoneProvider),
    pushups: ref.watch(pushupProvider).value,
    lifts: ref.watch(liftBookProvider),
  ),
);
