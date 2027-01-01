import 'dart:math';

import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/forge/workout_loop.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Around a new year.
  final day = Day(2026, 12, 30);
  final zone = NamedZone('Asia/Kathmandu');
  late FakeStore store;
  late DateTime wall;
  late ProviderContainer c;

  ProviderContainer container() =>
      ProviderContainer(retry: (_, _) => null, overrides: [
        // These are about the XP that is switched off for now.
        xpOnProvider.overrideWithValue(true),
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => wall),
        zoneProvider.overrideWithValue(zone),
        reminderPlatformProvider.overrideWithValue(FakePhone()),
      ]);

  /// Closes the app and opens it on another day.
  Future<XpLedger> go(Day d, [int hour = 9, int minute = 0]) async {
    wall = DateTime(d.year, d.month, d.day, hour, minute);
    c = container();
    addTearDown(c.dispose);
    return c.read(xpLedgerProvider.future);
  }

  Day on(int i) => day.addDays(i);
  Future<XpLedger> ledger() => XpRepository(store).load();
  Future<int> runs() async =>
      (await ledger()).runs.fold<int>(0, (sum, a) => sum + a.xp);
  Future<int> run(Day d) async => (await ledger()).days!.runOn(d);
  TasksController tasks() => c.read(tasksProvider.notifier);

  Future<Task> add([Day? d, Day? until]) async {
    final today = Day.of(wall);
    await tasks().add('t', d ?? today, until: until);
    return (await TaskRepository(store).load()).plannedFor(d ?? today).last;
  }

  Future<void> done(Task t, [bool done = true]) =>
      tasks().setDone(t.id, done: done);

  /// Opens the app on [d], and adds and does [n] to-dos.
  Future<List<Task>> doDay(Day d, [int n = 1]) async {
    await go(d);
    final all = [for (var i = 0; i < n; i++) await add()];
    for (final t in all) {
      await done(t);
    }
    return all;
  }

  setUp(() async {
    store = FakeStore();
    await go(day);
  });

  group('mission days', () {
    test('every third in a row gives 30 XP once, outside the limit', () async {
      for (var i = 0; i < 7; i++) {
        await doDay(on(i));
        expect(await run(on(i)), i + 1);
        expect(await runs(), (i + 1) ~/ 3 * 30, reason: 'day $i');
      }
      final l = await ledger();
      expect([for (final a in l.runs) a.day], [on(2), on(5)]);
      expect(l.xpByDay.values.reduce((a, b) => a + b), l.total);
      expect(l.limitedXpOn(on(2)), 11, reason: 'only the to-do');
    });

    test('3 of many are enough, and fewer are not', () async {
      final all = [for (var i = 0; i < 5; i++) await add()];
      await done(all[0]);
      await done(all[1]);
      expect(await run(day), 0);
      await done(all[2]);
      expect(await run(day), 1);
      await go(on(1));
      expect(await run(on(1)), 1, reason: 'the others were not needed');
    });

    test('undo in any order gives back exactly what was given', () async {
      await doDay(on(0));
      await doDay(on(1));
      final before = (await ledger()).total;
      final last = await doDay(on(2), 3);
      final top = (await ledger()).total;
      expect(await runs(), 30);
      for (final order in [[0, 1, 2], [2, 0, 1], [1, 2, 0]]) {
        for (final i in order) {
          await done(last[i], false);
        }
        expect((await ledger()).total, before);
        for (final i in order.reversed) {
          await done(last[i]);
        }
        expect((await ledger()).total, top);
        expect(await runs(), 30);
      }
    });

    test('undoing an earlier day moves the bonus, and redoing restores it',
        () async {
      await doDay(on(0));
      final middle = (await doDay(on(1))).single;
      await doDay(on(2));
      expect(await runs(), 30);
      await done(middle, false);
      expect(await runs(), 0);
      expect(await run(on(2)), 1);
      await done(middle); // done today, so its own day was still left
      expect(await runs(), 0);
    });

    test('days with nothing due are neutral, and days left open are not',
        () async {
      await doDay(on(0));
      await doDay(on(1));
      await doDay(on(40));
      expect(await runs(), 30, reason: 'nothing was due in between');
      await go(on(41));
      await add();
      await go(on(42));
      expect(await run(on(42)), 0);
    });

    test('dropping or moving does not make a mission day', () async {
      for (final leave in <Future<void> Function(Task)>[
        (t) => tasks().drop(t.id),
        (t) => tasks().edit(t.id, title: 't', day: on(9)),
      ]) {
        store = FakeStore();
        await go(day);
        final a = await add(), b = await add();
        await done(a);
        await leave(b);
        expect(await run(day), 0);
        // Undo puts everything back.
        await tasks().restore(b);
        await done(b);
        expect(await run(day), 1);
      }
    });

    test('an earlier to-do moved or dropped later does not repair its day',
        () async {
      final a = await add(), b = await add();
      await done(a);
      await go(on(1));
      await tasks().drop(b.id);
      expect(await run(on(1)), 0);
    });

    test('planning a later day away is free', () async {
      final t = await add(on(1));
      await tasks().drop(t.id);
      await doDay(on(0));
      await doDay(on(1));
      expect(await run(on(1)), 2);
    });

    test('dropping a finished to-do keeps the day', () async {
      final t = (await doDay(day)).single;
      await tasks().drop(t.id);
      expect(await run(day), 1);
      await tasks().restore(t.asDone(day, XpAward(day, 10)));
      expect(await run(day), 1);
      expect(store.saved['tasks'], isNot(contains('gone')));
    });

    test('adding more after a mission day never takes it away', () async {
      await doDay(on(0));
      await doDay(on(1));
      final first = (await doDay(on(2))).single;
      final before = (await ledger()).total;
      final more = await add();
      final repeating = await add(on(2), on(3));
      expect((await ledger()).total, before);
      expect(await run(on(2)), 3);
      await go(on(3));
      expect(await runs(), 30);
      expect(await run(on(3)), 3);
      await done(more);
      await done(first, false);
      expect(await run(on(2)), 2, reason: 'the first one does count');
      expect(repeating.isRepeat, isTrue);
    });

    test('repeating to-dos count each day, and a missed one ends the run',
        () async {
      await add(day, on(9));
      for (var i = 0; i < 3; i++) {
        await go(on(i));
        await done((await TaskRepository(store).load()).plannedFor(on(i)).single);
      }
      expect(await runs(), 30);
      await go(on(4)); // day 3 was left
      expect(await run(on(4)), 0);
    });

    test('making a to-do repeat is not dropping it', () async {
      final t = await add();
      await tasks().repeat(t.id,
          title: 't', difficulty: Difficulty.easy, from: day, until: on(2));
      await done((await TaskRepository(store).load()).plannedFor(day).single);
      expect(await run(day), 1);
    });

    test('nothing before the update counts', () async {
      store = FakeStore();
      await TaskRepository(store).save([
        for (var i = 1; i <= 9; i++)
          Task(
            id: '$i',
            title: 'old',
            day: on(-i),
            doneOn: i.isEven ? null : on(-i),
            award: i.isEven ? null : XpAward(on(-i), 10),
          ),
      ]);
      final before = {...store.saved};
      final l = await go(day);
      expect(l.total, 50);
      expect(l.days!.start, day);
      expect(l.runs, isEmpty);
      expect(l.missedBefore(day), 0);
      expect(l.bonusOn(day), 25);
      expect(store.saved['tasks'], before['tasks']);
    });
  });

  group('medicine', () {
    const times = [ClockTime(8, 0), ClockTime(20, 0)];

    Future<void> saveMedicine() => MedicineRepository(store).saveMedicines([
          Medicine(id: 'm', plans: [
            MedicinePlan(
              from: on(-1).at(const ClockTime(0, 0)),
              details: MedicineDetails(
                name: 'Sample',
                times: times,
                weekdays: const [1, 2, 3, 4, 5, 6, 7],
              ),
            ),
          ]),
        ]);

    Future<void> answer(Day d, int i, DoseAnswer? answer) =>
        MedicineRepository(store).saveRecord(
          DoseKey('m', d, times[i]),
          answer == null
              ? null
              : DoseRecord.answered(answer,
                  at: DateTime.utc(d.year, d.month, d.day, 3),
                  wall: DateTime.utc(d.year, d.month, d.day, 8, 45)),
        );

    test('skipped or unrecorded doses never break a run or cost anything',
        () async {
      await saveMedicine();
      for (var i = 0; i < 3; i++) {
        await doDay(on(i));
        if (i == 1) await answer(on(i), 0, DoseAnswer.skipped);
      }
      expect(await runs(), 30);
      final l = await go(on(20)); // a long time with only open doses
      expect(l.missedBefore(on(20)), 0);
      expect(l.days!.runOn(on(20)), 3);
    });

    test('taken doses count as missions, and clearing them undoes it',
        () async {
      await saveMedicine();
      await go(day);
      final all = [for (var i = 0; i < 4; i++) await add()];
      await done(all[0]);
      await answer(day, 0, DoseAnswer.taken);
      expect(await run(day), 0);
      await answer(day, 1, DoseAnswer.taken);
      expect(await run(day), 1);
      await answer(day, 1, DoseAnswer.skipped);
      expect(await run(day), 0);
    });

    test('deleting a medicine keeps its mission days', () async {
      await saveMedicine();
      await answer(day, 0, DoseAnswer.taken);
      await go(day);
      expect(await run(day), 1);
      final notifier = c.read(medicineProvider.notifier);
      await c.read(medicineProvider.future);
      await notifier.delete('m', withHistory: true);
      expect(await run(day), 1);
      expect(store.saved.keys.where((k) => k.startsWith('dose/')), isEmpty);
    });
  });

  group('the bonus after days that were left', () {
    /// 10 active days before [day], so that the bonus is at its most.
    Future<void> streak() async {
      await doDay(day);
      await store.write('xp_kept/medicine/x', {
        for (var i = 1; i < 10; i++) '${on(-i)}': 0,
      });
    }

    test('is lower by one step for each, at most 3, and comes back', () async {
      for (final (left, bonus) in [(0, 25), (1, 20), (2, 15), (3, 10), (30, 10)]) {
        store = FakeStore();
        await go(day);
        await streak();
        await add(on(1), on(60)); // planned every day
        final before = (await ledger()).total;
        final back = on(left + 1);
        var l = await go(back);
        expect(l.bonusOn(back), bonus, reason: '$left days');
        expect(l.total, before, reason: 'no XP is ever taken');
        expect(l.streakOn(back), 10);
        await done((await TaskRepository(store).load()).plannedFor(back).first);
        l = await ledger();
        expect(l.bonusOn(back), bonus, reason: 'the same all day');
        expect(l.streakOn(back), 11);
        expect(l.bonusOn(back.addDays(1)), 25);
      }
    });

    test('never goes below zero', () async {
      await doDay(day);
      await add(on(1), on(9));
      final l = await go(on(5));
      expect(l.bonusOn(on(5)), 0);
      expect(l.forTask(Difficulty.medium, on(5)).xp, 10);
    });

    test('days with nothing planned change nothing', () async {
      await streak();
      expect((await go(on(30))).bonusOn(on(30)), 25);
    });

    test('a planned workout counts, also if the plan changes later', () async {
      await streak();
      Workout w(String id) => Workout(id: id, name: id, exercises: const [
            Exercise(name: 'x', sets: 1, amount: 1),
          ]);
      await ForgeRepository(store).savePlan(ForgePlan(
        workouts: [w('w')],
        loop: WorkoutLoop.ordered(
            const [LoopSlot('a', 'w'), LoopSlot('b', null)], on(1)),
      ));
      var l = await go(on(2));
      expect(l.bonusOn(on(2)), 20);
      await c.read(forgeProvider.future);
      await ForgeRepository(store).savePlan(const ForgePlan());
      l = await go(on(3));
      expect(l.missedBefore(on(3)), 1, reason: 'day 1 was written down');
    });

    test('something else done keeps the day active', () async {
      await streak();
      await add(on(1), on(9));
      await go(on(1));
      await c.read(savedLevelsProvider.future);
      await c
          .read(savedLevelsProvider.notifier)
          .setStep('level-1', 'git', ticked: true);
      expect((await go(on(2))).bonusOn(on(2)), 25);
    });
  });

  test('unreadable streak data is never overwritten', () async {
    for (final bad in ['{"version":9}', '[]', '{"version":1}']) {
      store = FakeStore()..saved['streak_log'] = bad;
      await expectLater(go(day), throwsFormatException);
      await tasks().add('t', day);
      await tasks().setDone(
          (await TaskRepository(store).load()).single.id,
          done: true);
      expect(store.saved['streak_log'], bad);
    }
  });

  test('random days: undoing everything leaves nothing', () async {
    final random = Random(7);
    for (var round = 0; round < 25; round++) {
      store = FakeStore();
      final ticked = <Task>[];
      var d = 0;
      for (var i = 0; i < 12; i++) {
        d += random.nextInt(3);
        await go(on(d));
        for (var n = random.nextInt(4); n > 0; n--) {
          final t = await add();
          if (random.nextInt(4) > 0) {
            await done(t);
            ticked.add(t);
          }
        }
        final l = await ledger();
        expect(l.xpByDay.values.fold<int>(0, (a, b) => a + b), l.total);
        expect(l.days!.awards.map((a) => a.day).toSet(), hasLength(l.runs.length));
      }
      for (final t in ticked..shuffle(random)) {
        await done(t, false);
      }
      expect((await ledger()).total, 0);
    }
  });

  group('screens', () {
    Future<void> open(WidgetTester tester,
        {double textScale = 1, double width = 390}) async {
      tester.view.physicalSize = Size(width, 5000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final app = container();
      addTearDown(app.dispose);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(UncontrolledProviderScope(
          container: app, child: const LifeTrackApp()));
      await tester.pumpAndSettle();
    }

    testWidgets('Today says what the third day gives', (tester) async {
      await doDay(on(0));
      await doDay(on(1));
      await go(on(2));
      await add();
      await open(tester);
      expect(find.text("Finish today's to-dos for +30 XP"), findsOneWidget);
      await tester.tap(find.text('t').last);
      await tester.pumpAndSettle();
      expect(find.text('Mission day! 3 in a row, +30 XP'), findsOneWidget);
      expect(find.textContaining('+30 XP for 3 mission days in a row'),
          findsOneWidget);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await tester.pumpAndSettle();
      expect(find.text("Finish today's to-dos for +30 XP"), findsOneWidget);
      expect(await runs(), 0);
    });

    testWidgets('says nothing on an empty day, and fits large text',
        (tester) async {
      await open(tester);
      expect(find.textContaining('ission day'), findsNothing);
      await go(day); // the one from setUp belongs to another zone
      await tasks().add('t', day, until: on(60));
      await go(on(9));
      for (final scale in [1.0, 2.0]) {
        await open(tester, textScale: scale, width: 320);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Skill Tree').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    test('labels', () {
      String label(int run, bool done, int todos) =>
          missionDayLabel(run, isMissionDay: done, todos: todos);
      expect(label(0, false, 5), 'Do 3 missions to make it a mission day');
      expect(label(5, false, 5), 'Do 3 missions for +30 XP');
      expect(label(1, true, 1), 'Mission day! 2 more in a row for +30 XP');
      expect(label(6, true, 1), 'Mission day! 6 in a row, +30 XP');
    });
  });
}
