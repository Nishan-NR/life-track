import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/activity.dart';
import 'package:flutter_application_1/forge/activity_controller.dart';
import 'package:flutter_application_1/forge/activity_repository.dart';
import 'package:flutter_application_1/forge/day_log.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/health.dart';
import 'package:flutter_application_1/forge/session.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 26);
  late DateTime now;
  late FakeStore store;

  setUp(() {
    now = DateTime.utc(2026, 12, 26, 10);
    store = FakeStore();
  });

  ProviderContainer container() {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      zoneProvider.overrideWithValue(NamedZone('Asia/Kathmandu')),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<ActivityData> saved() => ActivityRepository(store).load();
  void pass(Duration time) => now = now.add(time);

  test('there are six workouts, in the agreed order', () {
    expect([for (final a in const ActivitySetup().all) a.name], [
      'Running', 'Walking', 'Cycling', 'Jump rope', 'Weight training', //
      'Stretching',
    ]);
    expect([
      for (final a in Activity.defaults)
        if (a.tracking == Tracking.sets) a.name,
    ], ['Weight training']);
  });

  test('a custom workout is saved, changed and removed, and history stays',
      () async {
    final c = container();
    final activities = c.read(activityProvider.notifier);
    await c.read(activityProvider.future);
    const boxing = Activity(
        id: 'x', name: 'Boxing', icon: 'fight', tracking: Tracking.timer);
    await activities.saveCustom(boxing);
    expect((await saved()).setup.all.last.name, 'Boxing');
    await activities.start(boxing);
    pass(const Duration(minutes: 5));
    await activities.finish(seconds: 300);
    await activities.saveCustom(const Activity(
        id: 'x', name: 'Kickboxing', icon: 'fight', tracking: Tracking.timer));
    expect((await saved()).setup.custom.single.name, 'Kickboxing');
    await activities.removeCustom('x');
    final data = await saved();
    expect(data.setup.custom, isEmpty);
    expect(data.logs.single.activity.name, 'Boxing');
  });

  test('the clock follows pauses and closing the app', () async {
    var c = container();
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).start(Activity.running);
    pass(const Duration(minutes: 10));
    await c.read(activityProvider.notifier).pause();
    pass(const Duration(hours: 1));
    expect((await saved()).session!.secondsAt(now), 600);

    c = container(); // the app was closed
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).resume();
    pass(const Duration(seconds: 90));
    final session = (await saved()).session!;
    expect(session.secondsAt(now), 690);
    expect(session.secondsAt(now.subtract(const Duration(days: 1))), 600,
        reason: 'the clock was set back');
    expect(session.resumedAt(now), same(session));
  });

  test('sets start as they were last time', () async {
    final c = container();
    final activities = c.read(activityProvider.notifier);
    await c.read(activityProvider.future);
    await activities.addExercise('weights', 'Squat');
    await activities.addExercise('weights', ' squat ');
    expect((await saved()).setup.exercisesOf('weights'), ['Squat']);

    await activities.start(Activity.weights);
    expect(await activities.finish(seconds: 5), isNull, reason: 'none done');
    await activities.setTick(0, 0, ticked: true);
    expect((await saved()).session!.setsDone, 0, reason: 'no reps yet');
    await activities.setReps(0, 0, 12);
    await activities.setTick(0, 0, ticked: true);
    expect((await saved()).session!.rest!.seconds, 60);
    await activities.addSet(0);
    expect((await saved()).session!.exercises[0].sets[1].reps, 12);
    await activities.setReps(0, 1, 10);
    await activities.setTick(0, 1, ticked: true);
    await activities.removeSet(0);
    expect((await saved()).session!.exercises[0].sets, hasLength(2),
        reason: 'a done set stays');
    await activities.addSet(0); // left undone
    pass(const Duration(minutes: 8));
    final log = await activities.finish(seconds: 480);
    expect(log!.exercises.single.reps, [12, 10]);
    expect(DoneWorkout.of(log).summary, '2 sets, 22 reps');

    pass(const Duration(days: 2));
    await activities.setRest('weights', 0);
    await activities.addExercise('weights', 'Row');
    await activities.start(Activity.weights);
    final next = (await saved()).session!;
    expect([for (final s in next.exercises[0].sets) s.reps], [12, 10]);
    expect(next.setsDone, 0);
    expect(next.exercises[1].sets.single.reps, isNull);
    await activities.setTick(0, 0, ticked: true);
    expect((await saved()).session!.rest, isNull, reason: 'rest is off');
    await activities.setReps(0, 0, null);
    expect((await saved()).session!.setsDone, 0);
    await activities.removeExercise('weights', 'Squat');
    expect((await saved()).session!.exercises.single.name, 'Row');
    expect((await saved()).logs, hasLength(1));
  });

  test('gives XP with the same daily limit as planned workouts', () async {
    final c = container();
    final activities = c.read(activityProvider.notifier);
    await c.read(activityProvider.future);
    Future<int> run(int seconds) async {
      await activities.start(Activity.running);
      pass(Duration(seconds: seconds));
      return (await activities.finish(seconds: seconds))!.award.xp;
    }

    expect(await run(20), 0, reason: 'too short');
    expect(await run(60), 25);
    final forge = c.read(forgeProvider.notifier);
    await c.read(forgeProvider.future);
    await forge.start(PlannedWorkout(
      Workout(id: 'p', name: 'Push', exercises: const [
        Exercise(name: 'Press', sets: 1, amount: 10),
      ]),
      const WorkoutSource.free(),
    ));
    await forge.setTick(0, 0, ticked: true);
    expect((await forge.finish())!.award.xp, 25);
    expect(await run(600), 0, reason: 'two a day');
    final ledger = await XpRepository(store).load();
    expect(ledger.total, 50);
    expect(ledger.streakOn(day), 1);
  });

  test('counts for the day it was started, over midnight', () async {
    now = DateTime.utc(2026, 12, 26, 18, 10); // 23:55 in Kathmandu
    final c = container();
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).start(Activity.running);
    pass(const Duration(minutes: 20));
    final log = await c.read(activityProvider.notifier).finish(seconds: 1200);
    expect(log!.day, day);
    expect(log.award.day, day);
  });

  test('closing the app while finishing loses and doubles nothing', () async {
    var c = container();
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).start(Activity.running);
    final started = store.saved['activity_session']!;
    pass(const Duration(minutes: 3));
    await c.read(activityProvider.notifier).finish(seconds: 180);
    store.saved['activity_session'] = started;
    c = container();
    final data = await c.read(activityProvider.future);
    expect(data.session, isNull);
    expect(data.logs, hasLength(1));
    expect(store.saved, isNot(contains('activity_session')));
  });

  test('a failed save changes nothing, and unreadable data is left alone',
      () async {
    final c = container();
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).start(Activity.running);
    store.failWrites = true;
    await expectLater(
        c.read(activityProvider.notifier).finish(seconds: 90), throwsException);
    expect(c.read(activityProvider).value!.session, isNotNull);
    store.failWrites = false;
    store.saved['activities'] = '{"version": 9}';
    await expectLater(saved(), throwsFormatException);
    expect(store.saved['activities'], '{"version": 9}');
  });

  group('days', () {
    ActivityLog log(String id, Activity activity, int minutes, {int? jumps}) =>
        ActivityLog(
          id: id,
          activity: activity,
          day: day,
          startedAt: now,
          seconds: minutes * 60,
          award: XpAward(day, 0),
          jumps: jumps,
        );
    HealthRun run(String id, int from, int to, [int? meters]) => HealthRun(
          id: id,
          startedAt: now.add(Duration(minutes: from)),
          endedAt: now.add(Duration(minutes: to)),
          meters: meters,
        );
    Map<Day, DayLog> days(List<ActivityLog> logs, List<HealthRun> runs) =>
        dayLogs(
          planned: const [],
          logs: logs,
          health: HealthData(runs: runs, days: {
            day.addDays(-1): const HealthDay(steps: 4000, meters: 2900),
          }),
          zone: NamedZone('Asia/Kathmandu'),
        );

    test('a run recorded twice shows once, with the distance', () {
      final both = days(
        [log('a', Activity.running, 30)],
        [run('w', 1, 29, 5120), run('p', 0, 28, 5000)],
      )[day]!;
      expect(both.workouts.single.summary, '30 min, 5.1 km');
      expect(both.workouts.single.fromHealth, isFalse);
    });

    test('other runs show on their own, and two apps count once', () {
      final d = days(
        [log('a', Activity.walking, 30)],
        [run('w', 0, 30, 5120), run('p', 1, 29, 5000), run('q', 60, 70, 900)],
      )[day]!;
      expect([for (final w in d.workouts) w.summary],
          unorderedEquals(['30 min', '30 min, 5.1 km', '10 min, 900 m']));
    });

    test('jumps, and a day with only steps', () {
      final all = days([log('a', Activity.jumpRope, 5, jumps: 400)], const []);
      expect(all[day]!.workouts.single.summary, '5 min, 400 jumps');
      expect(all[day.addDays(-1)]!.workouts, isEmpty);
      expect(all[day.addDays(-1)]!.health!.steps, 4000);
    });

    test('a planned workout has its sets and reps', () {
      final workout = Workout(id: 'p', name: 'Push', exercises: const [
        Exercise(name: 'Press', sets: 3, amount: 10),
        Exercise(name: 'Plank', sets: 1, amount: 40, timed: true),
      ]);
      var s = WorkoutSession.start(
          id: 's',
          workout: workout,
          source: const WorkoutSource.free(),
          startedAt: now);
      s = s.withTick(0, 0, now).withTick(0, 1, now).withTick(1, 0, now);
      final done = DoneWorkout.planned(
          FinishedWorkout(session: s, day: day, award: XpAward(day, 25)));
      expect(done.summary, '3 sets, 20 reps');
      expect(done.details, ['Press: 2 x 10 reps', 'Plank: 1 x 40 s']);
    });

    test('labels', () {
      expect([for (final s in [0, 59, 60, 3599, 3600, 3900]) durationLabel(s)],
          ['0 s', '59 s', '1 min', '59 min', '1 h', '1 h 5 min']);
    });
  });
}
