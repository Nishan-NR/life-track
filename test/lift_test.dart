import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/activity.dart';
import 'package:flutter_application_1/forge/activity_controller.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/lift_controller.dart';
import 'package:flutter_application_1/forge/lifts.dart';
import 'package:flutter_application_1/forge/weight.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Weight kg(double v) => Weight(v, WeightUnit.kg);
Weight lb(double v) => Weight(v, WeightUnit.lb);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 23);

  LiftLog log(
    int n,
    List<LiftSet> sets, {
    String name = 'Squat',
    int? plan = 10,
    Weight? start,
  }) =>
      LiftLog(
        id: '$n',
        name: name,
        day: day.addDays(n),
        at: DateTime.utc(2026, 12, 23 + n, 12),
        sets: sets,
        plan: plan,
        start: start,
      );

  LiftChange choose(int n, {Weight? weight, int? reps}) => LiftChange(
        key: 'squat',
        at: DateTime.utc(2026, 12, 23 + n, 18),
        weight: weight,
        reps: reps,
      );

  group('weights', () {
    test('halfway, on the steps of the unit, at least one step up', () {
      expect(kg(40).halfwayTo(kg(50)), kg(45));
      expect(kg(40).halfwayTo(kg(45.5)), kg(43));
      expect(kg(40).halfwayTo(kg(40.5)), kg(40.5));
      expect(kg(42.5).halfwayTo(kg(43)), kg(43));
      expect(lb(100).halfwayTo(lb(105)), lb(103));
      expect(lb(100).halfwayTo(lb(101)), lb(101));
      expect(lb(45).halfwayTo(lb(65)), lb(55));
    });

    test('what was typed', () {
      expect(Weight.typed('42.5', WeightUnit.kg), kg(42.5));
      expect(Weight.typed('42,5', WeightUnit.kg), kg(42.5));
      for (final none in ['', '0', '-4', 'x', '.']) {
        expect(Weight.typed(none, WeightUnit.kg), isNull);
      }
    });

    test('a note is read only if it can mean one thing', () {
      expect(Weight.fromNote('20 kg'), kg(20));
      expect(Weight.fromNote(' 12,5KG '), kg(12.5));
      expect(Weight.fromNote('45 lbs'), lb(45));
      for (final note in [
        '', '20', '2 x 10 kg', 'red band', '20-25 kg', '20 kg each', '10 reps', //
      ]) {
        expect(Weight.fromNote(note), isNull, reason: note);
      }
    });

    test('switching the unit never makes a weight drift', () {
      expect(kg(40).label(WeightUnit.lb), '88.2 lb');
      expect(kg(40).label(WeightUnit.kg), '40 kg');
      final read = Weight.fromJson(kg(42.5).toJson());
      expect(read, kg(42.5));
      expect(lb(88.2).isHeavierThan(kg(40)), isFalse, reason: 'rounding');
      expect(lb(90).isHeavierThan(kg(40)), isTrue);
    });
  });

  group('bests', () {
    test('40 kg, then 50 kg: next time 45 kg', () {
      final book = LiftBook(logs: [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10), (weight: kg(40), reps: 10)]),
      ]);
      final lift = book.lift(' squat ')!;
      expect(lift.best, kg(50));
      expect(lift.working, kg(45));
      expect(lift.raise, (best: kg(50), from: kg(40), to: kg(45)));
      expect(book.recordOf('0', 'Squat'), isNull, reason: 'the start');
      expect(book.recordOf('1', 'Squat'), isNotNull);
    });

    test('a failed set is no best', () {
      final book = LiftBook(logs: [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(60), reps: 9)]),
      ]);
      expect(book.lift('Squat')!.best, kg(40));
      expect(book.lift('Squat')!.working, kg(40));
    });

    test('several in a row, and the same weight again', () {
      final lift = LiftBook(logs: [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10)]),
        log(2, [(weight: kg(50), reps: 12)]),
        log(3, [(weight: kg(60), reps: 10)]),
      ]).lift('Squat')!;
      expect(lift.best, kg(60));
      expect(lift.working, kg(52.5));
    });

    test('a weight planned from a note is the one to beat', () {
      final lift = LiftBook(logs: [
        log(0, [(weight: kg(50), reps: 10)], start: kg(40)),
      ]).lift('Squat')!;
      expect(lift.working, kg(45));
    });

    test('a weight chosen by hand wins, until the next best', () {
      final logs = [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10)]),
      ];
      final setup = LiftSetup(changes: [choose(1, weight: kg(42))]);
      final lift = LiftBook(setup: setup, logs: logs).lift('Squat')!;
      expect(lift.working, kg(42));
      expect(lift.best, kg(50));
      expect(lift.raise, isNull);
      final later = LiftBook(setup: setup, logs: [
        ...logs,
        log(2, [(weight: kg(52), reps: 10)]),
      ]).lift('Squat')!;
      expect(later.working, kg(47));
    });

    test('without a plan, the first set says how many reps are full', () {
      final logs = [
        log(0, [(weight: kg(40), reps: 8)], plan: null),
        log(1, [(weight: kg(50), reps: 7)], plan: null),
      ];
      expect(LiftBook(logs: logs).lift('Squat')!.best, kg(40));
      final setup = LiftSetup(changes: [choose(-1, reps: 5)]);
      expect(LiftBook(setup: setup, logs: logs).lift('Squat')!.best, kg(50));
    });

    test('a workout can be left out, and counted again', () {
      final logs = [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(500), reps: 10)]),
      ];
      var setup = const LiftSetup().withLeft('1', 'squat', left: true);
      final lift = LiftBook(setup: setup, logs: logs).lift('Squat')!;
      expect(lift.best, kg(40));
      expect(lift.working, kg(40));
      expect(lift.logs, hasLength(2));
      setup = setup.withLeft('1', 'squat', left: false);
      expect(LiftBook(setup: setup, logs: logs).lift('Squat')!.best, kg(500));
    });

    test('the same exercise twice in one workout is one workout', () {
      final book = LiftBook(logs: [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(45), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10)]),
      ]);
      expect(book.lift('Squat')!.working, kg(45));
      expect(book.recordOf('1', 'Squat')!.best, kg(50));
    });

    test('a renamed exercise keeps its best', () {
      final setup = const LiftSetup().withSame('Back squat', 'Squat');
      final book = LiftBook(setup: setup, logs: [
        log(0, [(weight: kg(40), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10)], name: 'Back squat'),
      ]);
      expect(book.lift('Back squat')!.best, kg(50));
      expect(book.lift('Squat'), same(book.lift('Back squat')));
      expect(book.all, hasLength(1));
      // And back again, without going round in circles.
      expect(setup.withSame('Squat', 'Back squat').keyOf('Squat'), 'squat');
    });

    test('kg and lb in one history', () {
      final lift = LiftBook(logs: [
        log(0, [(weight: lb(100), reps: 10)]),
        log(1, [(weight: kg(50), reps: 10)]),
      ]).lift('Squat')!;
      expect(lift.best, kg(50));
      expect(lift.working, kg(47.5));
    });
  });

  group('saved', () {
    late DateTime now;
    late FakeStore store;
    late ProviderContainer c;

    ProviderContainer open() {
      final c = ProviderContainer(retry: (_, _) => null, overrides: [
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
      ]);
      addTearDown(c.dispose);
      c.listen(liftBookProvider, (_, _) {});
      return c;
    }

    setUp(() {
      now = DateTime(2026, 12, 23, 15);
      store = FakeStore();
      c = open();
    });

    ForgeController forge() => c.read(forgeProvider.notifier);
    LiftBook book() => c.read(liftBookProvider);

    final workout = Workout(id: 'w', name: 'Legs', exercises: [
      const Exercise(name: 'Squat', sets: 2, amount: 10, weight: '40 kg'),
      const Exercise(name: 'Jumps', sets: 1, amount: 10, weight: 'red band'),
    ]);

    Future<void> doSquats(double weight, {int reps = 10}) async {
      await forge().planOnce('w', day);
      await forge().start(
        c.read(forgeProvider).requireValue.plannedOn(day, day).first,
        lifts: book(),
      );
      await forge().setWeight(0, 0, kg(weight));
      await forge().setReps(0, 0, reps);
      await forge().setTick(0, 0, ticked: true);
      await forge().finish();
      now = now.add(const Duration(hours: 1));
    }

    test('a planned workout fills in the weight, and undo takes it back',
        () async {
      await forge().saveWorkout(workout);
      await c.read(activityProvider.future);
      await c.read(liftSetupProvider.future);
      await doSquats(50);
      expect(book().lift('Squat')!.best, kg(50));
      expect(book().lift('Squat')!.working, kg(45));
      expect(book().lift('Jumps')?.working, isNull, reason: 'no clear number');

      // The same after starting the app again.
      c = open();
      await c.read(forgeProvider.future);
      await c.read(activityProvider.future);
      await c.read(liftSetupProvider.future);
      expect(book().lift('Squat')!.working, kg(45));

      await forge().planOnce('w', day);
      await forge().start(
        c.read(forgeProvider).requireValue.plannedOn(day, day).first,
        lifts: book(),
      );
      var session = c.read(forgeProvider).requireValue.session!;
      expect(session.typed[0], hasLength(2));
      expect(session.typed[0].first, (weight: kg(45), reps: 10));
      expect(session.hasWeight(1), isFalse);
      await forge().setWeight(0, 0, kg(60));
      await forge().setTick(0, 0, ticked: true);
      await forge().finish();
      expect(book().lift('Squat')!.best, kg(60));
      // Chosen after finishing. Undo and finishing again don't overwrite it.
      now = now.add(const Duration(minutes: 1));
      await c
          .read(liftSetupProvider.notifier)
          .choose('Squat', weight: kg(48));
      final done = c.read(forgeProvider).requireValue.history.firstWhere(
            (h) => h.lifts.first.sets.first.weight == kg(60),
          );
      await forge().undoFinish(done.session.id);
      expect(book().lift('Squat')!.best, kg(50));
      expect(book().lift('Squat')!.working, kg(48));
      now = now.add(const Duration(minutes: 1));
      await forge().finish();
      expect(book().lift('Squat')!.best, kg(60));
      expect(book().lift('Squat')!.working, kg(48));
    });

    test('the best stays when the workout is edited, copied or deleted',
        () async {
      await forge().saveWorkout(workout);
      await doSquats(50);
      await forge().saveWorkout(Workout(id: 'w', name: 'Arms', exercises: [
        const Exercise(name: 'Curl', sets: 1, amount: 5),
      ]));
      expect(book().lift('Squat')!.best, kg(50));
      await forge().saveWorkout(Workout(id: 'x', name: 'Copy', exercises: [
        const Exercise(name: 'squat', sets: 3, amount: 5, weighted: true),
      ]));
      expect(book().lift('squat')!.working, kg(45));
    });

    test('weight training at any time keeps weight and reps', () async {
      final data = await c.read(activityProvider.future);
      await c.read(forgeProvider.future);
      await c.read(liftSetupProvider.future);
      final weights = data.setup.all.firstWhere((a) => a.id == 'weights');
      final control = c.read(activityProvider.notifier);
      for (final (weight, next) in [(40.0, 40.0), (50.0, 45.0)]) {
        await control.start(weights, lifts: book());
        if (weight == 40) {
          await control.addExercise('weights', 'Squat', lifts: book());
        }
        await control.setWeight(0, 0, kg(weight));
        await control.setReps(0, 0, 10);
        await control.setTick(0, 0, ticked: true);
        await control.finish(seconds: 60, lifts: book());
        now = now.add(const Duration(hours: 1));
        expect(book().lift('Squat')!.working, kg(next));
      }
      expect(c.read(activityProvider).requireValue.lastSets('weights', 'Squat'),
          [(weight: kg(50), reps: 10)]);
      await control.start(weights, lifts: book());
      final set = c
          .read(activityProvider)
          .requireValue
          .session!
          .exercises
          .single
          .sets
          .first;
      expect(set.weight, kg(45));
    });

    test('old data loads without weights and is saved the same', () async {
      final old = ExerciseLog('Squat', [12, 9]);
      expect(old.toJson().keys, isNot(contains('weights')));
      final read = ExerciseLog.fromJson({
        'name': 'Squat',
        'reps': [12, 9],
      });
      expect(read.sets, [(weight: null, reps: 12), (weight: null, reps: 9)]);
      final exercise = Exercise.fromJson(const {
        'name': 'Squat',
        'sets': 3,
        'amount': 10,
        'weight': '2 x 10 kg',
      });
      expect(exercise.usesWeight, isFalse);
      expect(exercise.weight, '2 x 10 kg');
    });

    test('unreadable weights are never overwritten', () async {
      for (final broken in ['broken', '{"version":9}', '{"version":1}']) {
        store.saved['lifts'] = broken;
        c = open();
        await expectLater(
          c.read(liftSetupProvider.notifier).setUnit('Squat', WeightUnit.lb),
          throwsFormatException,
        );
        expect(store.saved['lifts'], broken);
      }
    });
  });
}
