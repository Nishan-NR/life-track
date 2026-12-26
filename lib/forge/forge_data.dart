import '../core/day.dart';
import 'session.dart';
import 'workout.dart';
import 'workout_loop.dart';

/// The workouts and when to do them.
class ForgePlan {
  const ForgePlan({
    this.workouts = const [],
    this.loop,
    this.once = const [],
  });

  final List<Workout> workouts;
  final WorkoutLoop? loop;

  /// Not finished yet. Some may be from an earlier day.
  final List<OneOff> once;

  Workout? workout(String? id) =>
      workouts.where((w) => w.id == id).firstOrNull;

  ForgePlan withLoop(WorkoutLoop? loop) =>
      ForgePlan(workouts: workouts, loop: loop, once: once);

  ForgePlan withOnce(List<OneOff> once) =>
      ForgePlan(workouts: workouts, loop: loop, once: once);

  ForgePlan withWorkouts(List<Workout> workouts) =>
      ForgePlan(workouts: workouts, loop: loop, once: once);

  ForgePlan withoutWorkout(String id, Day today) => ForgePlan(
        workouts: [
          for (final w in workouts)
            if (w.id != id) w,
        ],
        loop: loop?.withoutWorkout(id, today),
        once: [
          for (final o in once)
            if (o.workoutId != id) o,
        ],
      );

  /// Moves on after [session] was finished on [day]. Calling it again changes
  /// nothing.
  ForgePlan finished(WorkoutSession session, Day day) => ForgePlan(
        workouts: workouts,
        loop: switch (session.source.slotId) {
          null => loop,
          final slot => loop?.finished(slot, day),
        },
        once: [
          for (final o in once)
            if (o.id != session.source.once?.id) o,
        ],
      );

  ForgePlan unfinished(WorkoutSession session, Day day) => ForgePlan(
        workouts: workouts,
        loop: switch (session.source.slotId) {
          null => loop,
          final slot => loop?.unfinished(slot, day),
        },
        once: [
          ...once,
          if (session.source.once case final o?)
            if (workout(o.workoutId) != null) o,
        ],
      );
}

/// Everything saved about workouts.
class ForgeData {
  const ForgeData({
    this.plan = const ForgePlan(),
    this.session,
    this.history = const [],
  });

  final ForgePlan plan;

  /// Started, and not finished yet.
  final WorkoutSession? session;

  /// Newest first.
  final List<FinishedWorkout> history;

  /// Workouts to do on [day], which is [today] or later. A started one is left
  /// out, since [session] has it.
  List<PlannedWorkout> plannedOn(Day day, Day today) {
    final started = session?.source;
    final slot = plan.loop?.slotOn(day, today);
    final fromLoop = plan.workout(slot?.workoutId);
    final weekly = plan.loop?.isWeekly ?? false;
    final loopDone = day == today &&
            started?.slotId != null &&
            started!.slotId == slot?.id ||
        weekly &&
            (started?.loopDay == day ||
                history.any((h) => h.session.source.loopDay == day));
    return [
      if (fromLoop != null && !loopDone)
        PlannedWorkout(
          fromLoop,
          WorkoutSource.loop(day, slotId: weekly ? null : slot!.id),
        ),
      for (final o in plan.once)
        if (o.day == day && o.id != started?.once?.id)
          if (plan.workout(o.workoutId) case final workout?)
            PlannedWorkout(workout, WorkoutSource.once(o)),
    ];
  }

  bool isRestOn(Day day, Day today) =>
      plan.loop?.slotOn(day, today)?.isRest ?? false;

  /// One-offs from before [today] that were not started.
  List<PlannedWorkout> earlier(Day today) => [
        for (final o in plan.once)
          if (o.day.isBefore(today) && o.id != session?.source.once?.id)
            if (plan.workout(o.workoutId) case final workout?)
              PlannedWorkout(workout, WorkoutSource.once(o)),
      ];

  List<FinishedWorkout> finishedOn(Day day) => [
        for (final h in history)
          if (h.day == day) h,
      ];

  /// Whether a workout from the loop was finished on [day].
  bool loopFinishedOn(Day day) =>
      finishedOn(day).any((h) => h.session.source.loopDay != null);
}
