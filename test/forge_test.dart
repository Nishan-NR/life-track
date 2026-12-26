import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/session.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/forge/workout_loop.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Workout workout(String id, {int exercises = 2, int sets = 3, int? rest}) =>
    Workout(id: id, name: id, exercises: [
      for (var i = 0; i < exercises; i++)
        Exercise(name: '$id $i', sets: sets, amount: 10, rest: rest),
    ]);

const ppl = [
  LoopSlot('a', 'push'),
  LoopSlot('b', 'pull'),
  LoopSlot('c', 'legs'),
  LoopSlot('d', null),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final monday = Day(2026, 12, 21);

  group('ordered loop', () {
    /// What is planned from [today] on, as slot ids.
    String week(WorkoutLoop loop, Day today, [int days = 6]) => [
          for (var i = 0; i < days; i++)
            loop.slotOn(today.addDays(i), today)?.id ?? '-',
        ].join();

    test('repeats, over a month and year end', () {
      final loop = WorkoutLoop.ordered(ppl, Day(2027, 1, 30));
      expect(week(loop, Day(2027, 1, 30), 9), 'abcdabcda');
      final newYear = WorkoutLoop.ordered(ppl, Day(2026, 12, 30));
      expect(week(newYear, Day(2026, 12, 30)), 'abcdab');
      final leap = WorkoutLoop.ordered(ppl, Day(2028, 2, 28));
      expect(week(leap, Day(2028, 2, 28)), 'abcdab');
    });

    test('a missed workout waits, however long', () {
      final loop = WorkoutLoop.ordered(ppl, monday);
      for (final later in [1, 2, 40]) {
        expect(week(loop, monday.addDays(later)), 'abcdab');
      }
    });

    test('goes on the day after, and rest days pass by themselves', () {
      var loop = WorkoutLoop.ordered(ppl, monday).finished('a', monday);
      expect(week(loop, monday), '-bcdab');
      expect(week(loop, monday.addDays(1)), 'bcdabc');
      loop = loop
          .finished('b', monday.addDays(1))
          .finished('c', monday.addDays(4)); // two days late
      expect(week(loop, monday.addDays(5)), 'dabcda');
      expect(week(loop, monday.addDays(6)), 'abcdab');
      expect(week(loop, monday.addDays(9)), 'abcdab', reason: 'push waits');
    });

    test('several rest days in a row, also at the end', () {
      const slots = [
        LoopSlot('a', 'push'),
        LoopSlot('b', null),
        LoopSlot('c', null),
      ];
      final loop = WorkoutLoop.ordered(slots, monday).finished('a', monday);
      expect(week(loop, monday.addDays(1)), 'bcabca');
      expect(week(loop, monday.addDays(2)), 'cabcab');
      expect(week(loop, monday.addDays(3)), 'abcabc');
      expect(week(loop, monday.addDays(30)), 'abcabc');
    });

    test('finishing twice, or something else, changes nothing', () {
      final loop = WorkoutLoop.ordered(ppl, monday).finished('a', monday);
      expect(loop.finished('a', monday), same(loop));
      expect(loop.finished('c', monday.addDays(1)), same(loop));
      const one = [LoopSlot('x', 'push')];
      final single = WorkoutLoop.ordered(one, monday).finished('x', monday);
      expect(single.finished('x', monday), same(single));
      expect(week(single, monday), '-xxxxx');
    });

    test('undoing a finish goes back, unless the loop moved on', () {
      final loop = WorkoutLoop.ordered(ppl, monday).finished('a', monday);
      expect(week(loop.unfinished('a', monday), monday), 'abcdab');
      final moved = loop.finished('b', monday.addDays(1));
      expect(moved.unfinished('a', monday), same(moved));
    });

    test('skipping offers the next one today', () {
      final loop = WorkoutLoop.ordered(ppl, monday).skipped(monday);
      expect(week(loop, monday), 'bcdabc');
    });

    test('a pause stops everything, and it goes on where it was', () {
      final loop = WorkoutLoop.ordered(ppl, monday)
          .finished('a', monday)
          .asPaused(monday.addDays(1));
      expect(week(loop, monday.addDays(3)), '------');
      expect(week(loop.asResumed(monday.addDays(20)), monday.addDays(20)),
          'bcdabc');
      // Rest days don't pass during a pause.
      final resting = WorkoutLoop.ordered(
              const [LoopSlot('r', null), LoopSlot('a', 'push')], monday)
          .asPaused(monday);
      expect(week(resting.asResumed(monday.addDays(5)), monday.addDays(5)),
          'rarara');
    });

    test('an edit mid-loop keeps the place', () {
      final loop = WorkoutLoop.ordered(ppl, monday).finished('a', monday);
      final tuesday = monday.addDays(1);
      final [a, b, c, d] = ppl;
      const e = LoopSlot('e', 'arms');
      expect(week(loop.withSlots([c, b, a, d], tuesday), tuesday), 'badcba');
      expect(week(loop.withSlots([a, c, d, e], tuesday), tuesday), 'cdeacd',
          reason: 'the current one is gone, so the next takes its place');
      expect(week(loop.withSlots([e], tuesday), tuesday), 'eeeeee');
      expect(week(loop.withSlots([d, b, c], monday), monday), '-bcdbc',
          reason: "today's is done, so today stays empty");
      // The next one is a rest day, which starts today and not in the past.
      final late = loop.withSlots([a, d], monday.addDays(5));
      expect(week(late, monday.addDays(5)), 'dadada');
    });

    test('deleting a workout takes it out', () {
      final loop = WorkoutLoop.ordered(ppl, monday);
      expect(week(loop.withoutWorkout('push', monday)!, monday), 'bcdbcd');
      const one = [LoopSlot('x', 'push'), LoopSlot('r', null)];
      expect(
          WorkoutLoop.ordered(one, monday).withoutWorkout('push', monday),
          isNull);
    });
  });

  test('a weekday plan leaves missed days, and survives saving', () {
    final loop =
        WorkoutLoop.weekly(const {1: 'push', 3: 'pull'}, monday);
    String? on(WorkoutLoop l, int day) =>
        l.slotOn(monday.addDays(day), monday)?.workoutId;
    expect([for (var i = 0; i < 9; i++) on(loop, i)],
        ['push', null, 'pull', null, null, null, null, 'push', null]);
    expect(loop.slotOn(monday.addDays(1), monday.addDays(1))!.isRest, isTrue);
    final skipped = WorkoutLoop.fromJson(loop.skipped(monday).toJson());
    expect(skipped.slotOn(monday, monday), isNull);
    expect(on(skipped, 7), 'push');
    expect(loop.withoutWorkout('push', monday)!.weekdays, {3: 'pull'});
  });

  group('controller', () {
    final zone = NamedZone('Asia/Kathmandu');
    late FakeStore store;
    late DateTime now;

    setUp(() {
      store = FakeStore();
      now = zone.instant(monday, const ClockTime(18, 0));
    });

    Day today() => Day.of(zone.wall(now));
    void go(Day day, [int hour = 18, int minute = 0]) =>
        now = zone.instant(day, ClockTime(hour, minute));

    ProviderContainer open() {
      final c = ProviderContainer(retry: (_, _) => null, overrides: [
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
        todayProvider.overrideWith(() => _Today(today)),
        zoneProvider.overrideWithValue(zone),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<ForgeData> data(ProviderContainer c) => c.read(forgeProvider.future);
    ForgeController of(ProviderContainer c) => c.read(forgeProvider.notifier);

    /// A container on the current day, since the fake day doesn't tick.
    Future<(ProviderContainer, ForgeController)> on(Day day,
        [int hour = 18, int minute = 0]) async {
      go(day, hour, minute);
      final c = open();
      await data(c);
      return (c, of(c));
    }

    Future<List<String>> offered(ProviderContainer c) async => [
          for (final p in (await data(c)).plannedOn(today(), today()))
            p.workout.id,
        ];

    Future<FinishedWorkout?> doIt(ProviderContainer c, [int i = 0]) async {
      final d = await data(c);
      await of(c).start(d.plannedOn(today(), today())[i]);
      await of(c).setTick(0, 0, ticked: true);
      return of(c).finish();
    }

    Future<void> setUpLoop() async {
      final c = open();
      for (final id in ['push', 'pull', 'legs']) {
        await of(c).saveWorkout(workout(id));
      }
      await of(c).saveOrderedLoop(ppl);
      c.dispose();
    }

    Future<int> total() async =>
        (await XpRepository(store).load()).total;

    test('a loop with a missed day, a one-off beside it, and history',
        () async {
      await setUpLoop();
      var (c, f) = await on(monday);
      await f.planOnce('legs', monday.addDays(3));
      expect(await offered(c), ['push']);
      expect((await doIt(c))!.award.xp, 25);
      expect(await offered(c), isEmpty);

      (c, f) = await on(monday.addDays(3));
      expect(await offered(c), ['pull', 'legs'], reason: 'pull waited');
      await doIt(c, 1);
      expect(await offered(c), ['pull']);
      expect((await data(c)).plan.once, isEmpty);
      await doIt(c);
      expect((await data(c)).history, hasLength(3));

      (c, f) = await on(monday.addDays(5));
      expect(await offered(c), ['legs']);
    });

    test('history stays as it was after an edit and a deletion', () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      await doIt(c);
      final before = {...store.saved};
      await f.saveWorkout(workout('push', exercises: 1, sets: 9));
      await f.deleteWorkout('push');
      for (final key in before.keys.where((k) => k.contains('history'))) {
        expect(store.saved[key], before[key]);
      }
      final d = await ForgeRepository(store).load();
      expect(d.history.single.session.workout.exercises, hasLength(2));
      expect(d.plan.loop!.slots.map((s) => s.id), ['b', 'c', 'd']);
      expect(await offered(c), isEmpty, reason: "today's was done");
      expect(await total(), 25);
    });

    test('editing a workout does not change a started one', () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      await f.start((await data(c)).plannedOn(monday, monday).single);
      await f.setTick(1, 2, ticked: true);
      await f.saveWorkout(workout('push', exercises: 1));
      await f.deleteWorkout('push');
      expect((await data(c)).session!.workout.exercises, hasLength(2));
      expect(await offered(c), ['pull'], reason: 'the loop goes on');
      expect((await f.finish())!.session.done, 1);
    });

    test('two workouts a day give XP, and undo takes it back', () async {
      final (c, f) = await on(monday);
      await f.saveWorkout(workout('push'));
      for (var i = 0; i < 3; i++) {
        await f.planOnce('push', monday);
      }
      final first = await doIt(c);
      final second = await doIt(c);
      final third = await doIt(c);
      expect([first!.award.xp, second!.award.xp, third!.award.xp], [25, 25, 0]);
      expect(await total(), 50);

      await f.undoFinish(first.session.id);
      expect(await total(), 25);
      final d = await data(c);
      expect(d.session!.id, first.session.id);
      expect(d.session!.done, 1, reason: 'the ticks are still there');
      expect(await offered(c), isEmpty, reason: 'it is started');
      await expectLater(f.undoFinish(second.session.id), throwsStateError);
      expect((await f.finish())!.award.xp, 25);
      expect(await total(), 50);
      expect(await f.finish(), isNull, reason: 'only once');
      expect(await total(), 50);
    });

    test('is outside the task limit, has the streak bonus, and is a streak day',
        () async {
      store.saved['xp_kept/task/x'] =
          '{"day":"${monday.addDays(-1)}","xp":10}';
      store.saved['xp_kept/task/y'] = '{"day":"$monday","xp":100}';
      final (c, f) = await on(monday);
      await f.saveWorkout(workout('push'));
      await f.planOnce('push', monday);
      expect((await doIt(c))!.award.xp, 26, reason: '25 plus 5%');

      final (c2, f2) = await on(monday.addDays(1));
      await f2.planOnce('push', monday.addDays(1));
      await doIt(c2);
      final ledger = await c2.read(xpLedgerProvider.future);
      expect(ledger.streakOn(monday.addDays(1)), 3);
      expect(ledger.limitedXpOn(monday), 100);
    });

    test('no ticks and empty workouts give nothing', () async {
      final (c, f) = await on(monday);
      await f.start(PlannedWorkout(
          workout('none', exercises: 0), const WorkoutSource.free()));
      expect((await data(c)).session, isNull);
      await f.start(
          PlannedWorkout(workout('push'), const WorkoutSource.free()));
      await f.setTick(0, 0, ticked: true);
      await f.setTick(0, 0, ticked: false);
      expect(await f.finish(), isNull);
      expect((await data(c)).session, isNotNull);
      await f.discard();
      expect((await data(c)).history, isEmpty);
      expect(await total(), 0);
    });

    test('the short version is one set of each', () async {
      final (c, f) = await on(monday);
      await f.start(
          PlannedWorkout(workout('push'), const WorkoutSource.free()),
          short: true);
      var s = (await data(c)).session!;
      expect((s.total, s.current), (2, 0));
      await f.setTick(0, 0, ticked: true);
      await f.setTick(1, 0, ticked: true);
      s = (await data(c)).session!;
      expect((s.done, s.current), (2, null));
      await f.setShort(false);
      await f.setTick(0, 2, ticked: true);
      await f.setShort(true);
      s = (await data(c)).session!;
      expect((s.done, s.total), (3, 4), reason: 'ticked sets are never hidden');
      expect((await f.finish())!.award.xp, 25);
    });

    test('timers follow the clock, over a restart', () async {
      var (c, f) = await on(monday);
      await f.start(PlannedWorkout(
          workout('push', rest: 90), const WorkoutSource.free()));
      await f.setTick(0, 0, ticked: true);
      now = now.add(const Duration(seconds: 30));
      c.dispose();
      c = open();
      f = of(c);
      var s = (await data(c)).session!;
      expect(s.done, 1);
      expect(s.timer!.isRest, isTrue);
      expect(s.timer!.leftAt(now), 60);
      expect(s.timer!.leftAt(now.add(const Duration(hours: 9))), 0);
      expect(s.timer!.leftAt(now.subtract(const Duration(hours: 9))), 90,
          reason: 'the clock was set back');
      await f.stopTimer();
      expect((await data(c)).session!.timer, isNull);
      // No rest after the very last set.
      for (var i = 0; i < 2; i++) {
        for (var j = 0; j < 3; j++) {
          await f.setTick(i, j, ticked: true);
        }
      }
      s = (await data(c)).session!;
      expect((s.current, s.timer), (null, null));
    });

    test('over midnight, it counts for the day of the last set', () async {
      await setUpLoop();
      final tuesday = monday.addDays(1);
      var (c, f) = await on(monday, 23, 50);
      await f.start((await data(c)).plannedOn(monday, monday).single);
      await f.setTick(0, 0, ticked: true);

      // Finished after midnight, but no set was done after it.
      (c, f) = await on(tuesday, 0, 5);
      expect(await offered(c), isEmpty, reason: 'push is still open');
      final done = (await f.finish())!;
      expect((done.day, done.award.day), (monday, monday));
      expect(await offered(c), ['pull']);

      await f.undoFinish(done.session.id);
      await f.setTick(0, 1, ticked: true);
      expect((await f.finish())!.day, tuesday);
      expect(await offered(c), isEmpty);
      (c, f) = await on(tuesday.addDays(1));
      expect(await offered(c), ['pull']);
    });

    test('a weekday workout over midnight does not use up the next day',
        () async {
      var (c, f) = await on(monday, 23, 50);
      await f.saveWorkout(workout('push'));
      await f.saveWeeklyLoop({1: 'push', 2: 'push'});
      await f.start((await data(c)).plannedOn(monday, monday).single);
      (c, f) = await on(monday.addDays(1), 0, 5);
      await f.setTick(0, 0, ticked: true);
      await f.finish();
      expect(await offered(c), ['push']);
    });

    test('skip, restart, delete and one-offs can be undone', () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      final planned = (await data(c)).plannedOn(monday, monday).single;
      final skip = await f.skip(planned);
      expect(await offered(c), ['pull']);
      await f.skip(planned);
      expect(await offered(c), ['pull'], reason: 'a second tap does nothing');
      await f.restartLoop();
      await expectLater(f.undo(skip), throwsStateError);
      expect(await offered(c), ['push']);

      final gone = await f.deleteWorkout('push');
      expect(await offered(c), ['pull']);
      await f.undo(gone);
      expect(await offered(c), ['push']);
      final once = await f.planOnce('legs', monday);
      expect(await offered(c), ['push', 'legs']);
      await f.undo(once);
      expect(await offered(c), ['push']);
    });

    test("a new or restarted loop doesn't offer more after today's is done",
        () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      await doIt(c);
      await f.restartLoop();
      expect(await offered(c), isEmpty);
      expect(
          (await data(c)).plannedOn(monday.addDays(1), monday).single.workout.id,
          'push');
    });

    test('a finish that was cut off is completed at the next start', () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      await f.start((await data(c)).plannedOn(monday, monday).single);
      await f.setTick(0, 0, ticked: true);
      final before = {...store.saved};
      await f.finish();
      final after = {...store.saved};
      final history = after.keys.singleWhere((k) => k.contains('history'));
      // Only the history was written.
      store.saved
        ..clear()
        ..addAll(before)
        ..[history] = after[history]!;
      final again = open();
      expect((await data(again)).session, isNull);
      expect(await offered(again), isEmpty);
      expect(store.saved, after);
      expect(await total(), 25);
    });

    test('a failed save changes nothing', () async {
      await setUpLoop();
      final (c, f) = await on(monday);
      final before = {...store.saved};
      store.failWrites = true;
      await expectLater(f.deleteWorkout('push'), throwsException);
      expect(store.saved, before);
      expect(await offered(c), ['push']);
    });

    test('older data without workouts loads unchanged', () async {
      await TaskRepository(store)
          .save([Task(id: 'a', title: 'x', day: monday)]);
      final before = {...store.saved};
      final c = open();
      expect((await data(c)).plan.workouts, isEmpty);
      expect((await c.read(xpLedgerProvider.future)).total, 0);
      expect(
          store.saved..remove('xp_start')..remove('streak_log'), before);
    });

    test('damaged workouts are never overwritten, and tasks still work',
        () async {
      for (final (key, text) in [
        ('forge', '{"version":9}'),
        ('forge', '[]'),
        ('forge',
            '{"version":1,"workouts":[],"once":[],"loop":{"slots":[],"index":0,"since":"2026-12-21"}}'),
        ('forge_session', '{"version":1}'),
        ('forge_history/x', '{"version":1,"day":"x"}'),
      ]) {
        store.saved
          ..clear()
          ..[key] = text;
        final c = open();
        await expectLater(of(c).saveWorkout(workout('push')),
            throwsFormatException, reason: text);
        await expectLater(c.read(forgeProvider.future), throwsFormatException);
        await c.read(tasksProvider.notifier).add('x', monday);
        final id = (await c.read(tasksProvider.future)).single.id;
        expect((await c.read(tasksProvider.notifier).setDone(id, done: true))!.xp,
            10);
        expect(store.saved[key], text);
      }
    });
  });
}

class _Today extends TodayNotifier {
  _Today(this.day);

  final Day Function() day;

  @override
  Day build() => day();
}
