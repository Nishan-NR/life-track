import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/session.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/forge/workout_loop.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/home_shell.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/screens/session_screen.dart';
import 'package:flutter_application_1/screens/today_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final day = Day(2026, 12, 23); // a Wednesday
  late DateTime now;
  late FakeStore store;

  setUp(() {
    now = day.at(const ClockTime(15, 20));
    now = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    store = FakeStore();
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Size size = const Size(390, 3200),
    double textScale = 1,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduceMotion);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
    return c;
  }

  Workout workout(String name, {int? rest, bool timed = false}) =>
      Workout(id: name, name: name, exercises: [
        Exercise(name: '$name one', sets: 3, amount: 10, rest: rest),
        Exercise(
            name: '$name two', sets: 2, amount: 40, timed: timed, weight: '8 kg'),
      ]);

  Future<void> save({
    WorkoutLoop? loop,
    List<OneOff> once = const [],
    int? rest,
  }) =>
      ForgeRepository(store).savePlan(ForgePlan(
        workouts: [workout('Push', rest: rest, timed: true), workout('Pull')],
        loop: loop,
        once: once,
      ));

  const slots = [
    LoopSlot('a', 'Push'),
    LoopSlot('b', 'Pull'),
    LoopSlot('c', null),
  ];

  Future<ForgeData> saved() => ForgeRepository(store).load();

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) => tap(
      tester,
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text(name)));

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('makes a workout from nothing, with nothing filled in',
      (tester) async {
    await open(tester);
    await tap(tester, find.text('Plan a workout'));
    expect(find.widgetWithText(AppBar, 'The Forge'), findsOneWidget);
    await tap(tester, find.text('New workout'));
    await tap(tester, find.text('Save'));
    expect(find.text('Add a name first.'), findsOneWidget);
    await tester.enterText(field('Workout name'), 'Mine');
    await tap(tester, find.text('Save'));
    expect(find.text('Add at least one exercise.'), findsOneWidget);

    await tap(tester, find.text('Add exercise'));
    for (final f in tester.widgetList<TextField>(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField)))) {
      expect(f.controller!.text, isEmpty);
    }
    await tester.enterText(field('Exercise'), 'First');
    await tester.enterText(field('Sets'), '3');
    await tap(tester, find.text('Save and add another'));
    expect(find.text('Add how many reps.'), findsOneWidget);
    await tester.enterText(field('Reps in each set'), '10');
    await tap(tester, find.text('Save and add another'));
    await tester.enterText(field('Exercise'), 'Second');
    await tester.enterText(field('Sets'), '1');
    await tap(tester, find.text('Seconds'));
    await tester.enterText(field('Seconds in each set'), '30');
    await tester.enterText(field('Rest in seconds (optional)'), '60');
    await tap(tester, find.widgetWithText(FilledButton, 'Save').last);
    expect(find.text('3 x 10 reps'), findsOneWidget);
    expect(find.text('1 x 30 s, 60 s rest'), findsOneWidget);

    // Reorder, copy and delete.
    final handle = find.byIcon(Icons.drag_handle);
    final drag = await tester.startGesture(tester.getCenter(handle.last));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('More for First'));
    await tap(tester, find.text('Copy'));
    await tap(tester, find.byTooltip('More for First').last);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    final w = (await saved()).plan.workouts.single;
    expect([for (final e in w.exercises) e.name], ['Second', 'First']);
  });

  testWidgets('leaving a changed form asks first, and a reminder keeps it',
      (tester) async {
    final c = await open(tester);
    await tab(tester, 'The Forge');
    await tap(tester, find.text('New workout'));
    await tester.enterText(field('Workout name'), 'Half');
    await tester.pump();
    openToday(c);
    await tester.pumpAndSettle();
    expect(find.text('Half'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Keep editing'));
    expect(find.text('Half'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Discard'));
    expect(find.text('Half'), findsNothing);
    expect((await saved()).plan.workouts, isEmpty);
  });

  testWidgets('makes an ordered loop, then a weekday plan', (tester) async {
    await save();
    await open(tester);
    expect(find.text('No workout planned today'), findsOneWidget);
    await tab(tester, 'The Forge');
    await tap(tester, find.text('Make a loop'));
    await tap(tester, find.text('Add rest day'));
    await tap(tester, find.text('Save'));
    expect(find.text('Add at least one workout.'), findsOneWidget);
    await tap(tester, find.text('Add workout'));
    await tap(tester, find.text('Pull').last);
    await tap(tester, find.text('Save'));
    expect(find.text('Rest day'), findsOneWidget, reason: 'today');
    expect(find.text('Rest, Pull'), findsOneWidget, reason: 'the loop');

    await tap(tester, find.text('Edit loop'));
    await tap(tester, find.text('By weekday'));
    await tap(tester, find.byType(DropdownButton<String?>).at(2));
    await tap(tester, find.text('Push').last);
    await tap(tester, find.text('Save'));
    expect(find.text('Wed Push'), findsOneWidget);
    expect((await saved()).plan.loop!.weekdays, {3: 'Push'});
    await tab(tester, 'Today');
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('a whole workout, from Today to done and back', (tester) async {
    await save(loop: WorkoutLoop.ordered(slots, day), rest: 60);
    await open(tester);
    expect(find.byTooltip('1 left today'), findsOneWidget);
    expect(find.text('No to-dos yet. Add one'), findsOneWidget);
    await tap(tester, find.text('Start'));
    expect(find.text('0 of 5 sets done'), findsOneWidget);

    await tester.tap(find.text('Set 1').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1:00'), findsOneWidget);
    now = now.add(const Duration(seconds: 25));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('0:35'), findsOneWidget);
    now = now.add(const Duration(minutes: 10)); // in the background
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Rest is over'), findsOneWidget);
    await tester.tap(find.text('Set 2').first);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Skip rest'));
    expect(find.text('Rest is over'), findsNothing);

    // Closing the app loses nothing.
    await open(tester);
    expect(find.text('2 of 5 sets done'), findsOneWidget);
    await tap(tester, find.byTooltip('1 left today'));
    await tap(tester, find.text('Continue').last);
    await tap(tester, find.text('Finish'));
    expect(find.byType(SessionScreen), findsNothing);
    expect(find.text('Workout done!'), findsOneWidget);
    expect((await XpRepository(store).load()).total, 25);
    expect((await saved()).session, isNull);

    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    expect((await XpRepository(store).load()).total, 0);
    expect(find.text('Continue'), findsWidgets);
    await tap(tester, find.text('Continue').last);
    await tap(tester, find.text('Finish'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('1 day streak'), findsOneWidget);
    expect(find.byTooltip('Nothing left today'), findsOneWidget);
    await tap(
        tester,
        find.descendant(
            of: find.byType(TodayScreen),
            matching: find.widgetWithText(TextButton, 'Undo')));
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('a timed set, and stopping without a tick', (tester) async {
    await save(loop: WorkoutLoop.ordered(slots, day));
    await open(tester);
    await tap(tester, find.text('Start'));
    await tap(tester, find.widgetWithText(FilterChip, 'Short version'));
    expect(find.text('0 of 2 sets done'), findsOneWidget);
    await tap(tester, find.text('Set 1').first);
    await tap(tester, find.text('Time a set, 40 s'));
    expect(find.text('0:40'), findsOneWidget);
    now = now.add(const Duration(seconds: 41));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Time is up'), findsOneWidget);
    await tap(tester, find.text('Set 1').first); // off again
    await tap(tester, find.text('Finish'));
    expect(find.text('Stop this workout?'), findsOneWidget);
    await tap(tester, find.text('Stop workout'));
    expect(find.text('Start'), findsOneWidget, reason: 'the plan stays');
    expect((await saved()).history, isEmpty);
  });

  testWidgets('skip, pause, resume and restart', (tester) async {
    await save(loop: WorkoutLoop.ordered(slots, day));
    await open(tester);
    await tab(tester, 'The Forge');
    Finder start(String name) => find.ancestor(
        of: find.widgetWithText(FilledButton, 'Start'),
        matching: find.ancestor(
            of: find.text(name), matching: find.byType(Row)));
    expect(start('Push'), findsWidgets);
    await tap(tester, find.text('Skip this one'));
    expect(start('Pull'), findsWidgets);
    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    expect(start('Push'), findsWidgets);
    await tap(tester, find.text('Skip this one'));
    await tap(tester, find.text('Pause'));
    expect(start('Pull'), findsNothing);
    expect(find.text('Nothing planned'), findsNWidgets(7));
    await tap(tester, find.text('Resume'));
    expect(start('Pull'), findsWidgets);
    await tap(tester, find.text('Restart'));
    expect(start('Push'), findsWidgets);
  });

  testWidgets('a rest day shows on Today and is not left to do',
      (tester) async {
    await save(loop: WorkoutLoop.ordered(slots.reversed.toList(), day));
    await open(tester);
    expect(find.text('Rest day'), findsOneWidget);
    expect(find.byTooltip('Nothing left today'), findsOneWidget);
  });

  testWidgets('today changes at midnight without a word about being late',
      (tester) async {
    await save(
      loop: WorkoutLoop.weekly(const {3: 'Push'}, day),
      once: [OneOff(id: 'o', workoutId: 'Pull', day: day)],
    );
    now = DateTime(2026, 12, 23, 23, 59, 50);
    await open(tester);
    expect(find.text('Start'), findsNWidgets(2));
    now = DateTime(2026, 12, 24, 0, 0, 5);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsNothing);
    expect(find.text('Rest day'), findsOneWidget);
    await tab(tester, 'The Forge');
    expect(find.textContaining('Was planned for'), findsOneWidget);
    expect(
        find.textContaining(
            RegExp('overdue|missed|late', caseSensitive: false)),
        findsNothing);
    await tap(tester, find.text('Move to today'));
    // The other one is for pushups.
    expect(find.text('Start'), findsNWidgets(2));
  });

  testWidgets('the calendar shows loops, one-offs and rest days',
      (tester) async {
    await save(
      loop: WorkoutLoop.ordered(slots, day),
      once: [OneOff(id: 'o', workoutId: 'Pull', day: Day(2026, 12, 28))],
    );
    await open(tester);
    await tab(tester, 'Calendar');
    await tap(tester, find.text('Month'));
    Finder bar(int d) => find.byKey(ValueKey('bar-2026-12-$d'));
    expect(bar(23), findsOneWidget);
    expect(bar(24), findsOneWidget);
    expect(bar(25), findsNothing);
    expect(bar(28), findsOneWidget);
    await tap(tester, find.text('25'));
    expect(find.text('Rest day'), findsOneWidget);
    await tap(tester, find.text('28'));
    expect(find.textContaining('2 exercises, just this day'), findsOneWidget);
    await tap(tester, find.byTooltip('Take off this day'));
    expect((await saved()).plan.once, isEmpty);
    expect(find.text('Rest day'), findsOneWidget);
    await tap(tester, find.text('30'));
    await tap(tester, find.text('Plan a workout'));
    await tap(tester, find.widgetWithText(SimpleDialogOption, 'Push'));
    expect((await saved()).plan.once.single.day, Day(2026, 12, 30));
  });

  testWidgets('plan for a date, copy, delete with undo, and history',
      (tester) async {
    await save();
    final done = workout('Push');
    var session = WorkoutSession.start(
        id: 'h',
        workout: done,
        source: const WorkoutSource.free(),
        startedAt: now);
    session = session.withTick(0, 0, now);
    await ForgeRepository(store).saveFinished(
        FinishedWorkout.fromJson({
      'session': session.toJson(),
      'day': '${day.addDays(-1)}',
      'award': {'day': '${day.addDays(-1)}', 'xp': 25},
    }));
    await open(tester);
    await tab(tester, 'The Forge');
    final menu = find.byTooltip('More for Push');
    await tap(tester, find.text('Plan for a date').first);
    await tap(tester, find.text('28'));
    await tap(tester, find.text('OK'));
    expect((await saved()).plan.once.single.day, Day(2026, 12, 28));
    await tap(tester, menu);
    await tap(tester, find.text('Copy'));
    expect(find.text('Push copy'), findsOneWidget);
    await tap(tester, menu);
    await tap(tester, find.text('Delete'));
    expect((await saved()).plan.once, isEmpty);
    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    expect((await saved()).plan.once, hasLength(1));
    await tap(tester, menu);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(ExpansionTile, 'Push'));
    expect(find.textContaining('Push one: 1 of 3 sets'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget,
        reason: 'only the message, not for an older workout');
  });

  testWidgets('damaged workouts do not hide missions or get overwritten',
      (tester) async {
    store.saved['forge'] = 'broken';
    await open(tester);
    expect(find.textContaining("saved workouts couldn't be opened"),
        findsWidgets);
    expect(find.byType(Missions), findsOneWidget);
    expect(find.text('No to-dos yet. Add one'), findsOneWidget);
    expect(store.saved['forge'], 'broken');
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final weekly in [false, true]) {
        store.saved.clear();
        await save(
          rest: 90,
          loop: weekly
              ? WorkoutLoop.weekly(const {3: 'Push', 5: 'Pull'}, day)
              : WorkoutLoop.ordered(slots, day),
          once: [OneOff(id: 'o', workoutId: 'Pull', day: day.addDays(-1))],
        );
        Future<void> check(String what) async {
          expect(tester.takeException(), isNull, reason: '$what at $scale');
        }

        await open(tester,
            size: const Size(320, 12000), textScale: scale, reduceMotion: true);
        await check('Today');
        await tab(tester, 'Calendar');
        await check('Calendar');
        await tap(tester, find.text('Year'));
        await check('Calendar year');
        await tab(tester, 'The Forge');
        await check('The Forge');
        await tap(tester, find.text('Edit loop'));
        await check('loop');
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tap(tester, find.text('New workout'));
        await check('workout');
        await tap(tester, find.text('Add exercise'));
        await check('exercise');
        await tap(tester, find.text('Cancel'));
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tap(tester, find.text('Start').first);
        await tester.tap(find.text('Set 1').first);
        await tester.pumpAndSettle();
        expect(find.text('Skip rest'), findsOneWidget);
        await check('session');
        await tap(tester, find.text('Finish'));
        await tester.pumpAndSettle(const Duration(seconds: 1));
        await check('done');
      }
    }
  });
}
