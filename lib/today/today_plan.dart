import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/today.dart';
import '../core/zone.dart';
import '../forge/forge_controller.dart';
import '../forge/pushup_controller.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../tasks/task.dart';
import '../tasks/task_book.dart';
import '../tasks/tasks_controller.dart';

/// A planned dose with what was recorded for it, if anything.
class DoseMission {
  const DoseMission(this.dose, this.record, this.status);

  final Dose dose;
  final DoseRecord? record;
  final DoseStatus status;

  bool get isAnswered =>
      status == DoseStatus.taken || status == DoseStatus.skipped;
}

/// Everything there is to do today. Tasks or doses that couldn't be loaded are
/// left out.
class TodayPlan {
  const TodayPlan({
    this.doses = const [],
    this.focus = const [],
    this.open = const [],
    this.finished = const [],
    this.earlier = const [],
    this.workouts = 0,
  });

  /// All of today's doses, in time order.
  final List<DoseMission> doses;

  /// Open focus tasks.
  final List<Task> focus;

  /// Other open tasks.
  final List<Task> open;
  final List<Task> finished;

  /// Open tasks from earlier days. They are not counted as left today.
  final List<Task> earlier;

  /// Workouts to do or to go on with. They are not missions.
  final int workouts;

  /// Doses waiting for an answer.
  List<DoseMission> get waiting => [
        for (final d in doses)
          if (!d.isAnswered && d.status != DoseStatus.upcoming) d,
      ];

  /// Doses planned for later today.
  List<DoseMission> get later => [
        for (final d in doses)
          if (d.status == DoseStatus.upcoming) d,
      ];

  List<DoseMission> get answered => [
        for (final d in doses)
          if (d.isAnswered) d,
      ];

  int get left => waiting.length + later.length + focus.length + open.length;
  /// For the bell, which also counts workouts.
  int get leftWithWorkouts => left + workouts;

  int get done => answered.length + finished.length;

  /// The one thing to do next: a dose that is due, or else the first task.
  Object? get next =>
      doses.where((d) => d.status == DoseStatus.due).firstOrNull?.dose.key ??
      (focus.firstOrNull ?? open.firstOrNull)?.id;
}

final todayPlanProvider = Provider<TodayPlan>((ref) {
  final today = ref.watch(todayProvider);
  final now = ref.watch(nowProvider);
  final zone = ref.watch(zoneProvider);
  final tasks = ref.watch(tasksProvider).value ?? TaskBook([]);
  final medicine = ref.watch(medicineProvider).value;
  final forge = ref.watch(forgeProvider).value;
  final pushups = ref.watch(pushupProvider).value;
  final pushupsLeft =
      (pushups?.due ?? false) && !(pushups!.days[today]?.done ?? false);
  return TodayPlan(
    doses: [
      if (medicine != null)
        for (final d in medicine.dosesForToday(now, zone))
          DoseMission(
            d,
            medicine.records[d.key],
            doseStatus(d.key, medicine.records[d.key], now: now, zone: zone),
          ),
    ],
    focus: tasks.focusOn(today),
    open: tasks.openOn(today),
    finished: tasks.finishedOn(today),
    earlier: tasks.toMoveOrDrop(today),
    workouts: (forge == null
            ? 0
            : forge.plannedOn(today, today).length +
                (forge.session == null ? 0 : 1)) +
        (pushupsLeft ? 1 : 0),
  );
});
