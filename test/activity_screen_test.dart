import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/activity.dart';
import 'package:flutter_application_1/forge/activity_repository.dart';
import 'package:flutter_application_1/forge/health.dart';
import 'package:flutter_application_1/forge/health_controller.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/activity_widgets.dart';
import 'package:flutter_application_1/screens/day_grid.dart';
import 'package:flutter_application_1/screens/day_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final day = Day(2026, 12, 23); // a Wednesday
  late DateTime now;
  late FakeStore store;
  late FakeHealth phone;

  setUp(() {
    now = DateTime(2026, 12, 23, 15, 20);
    store = FakeStore();
    phone = FakeHealth()..now = HealthStatus.unsupported;
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 3200),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
      healthPlatformProvider.overrideWithValue(phone),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> forge(WidgetTester tester) => tap(
      tester,
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text('The Forge')));

  Finder tile(String id) => find.byKey(ValueKey('activity-$id'));
  Finder row(Day day) => find.byKey(ValueKey('day-$day'));
  Finder inRow(Day day, String text) => find.descendant(
      of: row(day), matching: find.textContaining(text, findRichText: true));

  Future<void> pass(WidgetTester tester, Duration time) async {
    now = now.add(time);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<ActivityData> saved() => ActivityRepository(store).load();

  Future<void> log(Day on, Activity activity, {int seconds = 1920}) =>
      ActivityRepository(store).saveLog(ActivityLog(
        id: '$on ${activity.id}',
        activity: activity,
        day: on,
        startedAt: on.toDateTime().add(const Duration(hours: 7)),
        seconds: seconds,
        award: XpAward(on, 25),
        exercises: [
          if (activity.tracking == Tracking.sets) ExerciseLog('Squat', [10, 8]),
        ],
      ));

  testWidgets('a run: start, pause, leave, come back and finish',
      (tester) async {
    await open(tester);
    await forge(tester);
    expect(find.text('Yoga'), findsNothing);
    expect(find.text('Stretching'), findsOneWidget);
    await tap(tester, tile('running'));
    await tap(tester, find.text('Start'));
    await pass(tester, const Duration(minutes: 4, seconds: 5));
    expect(find.text('4:05'), findsOneWidget);
    await tap(tester, find.text('Pause'));
    await pass(tester, const Duration(minutes: 9));
    expect(find.text('4:05'), findsOneWidget);
    await tap(tester, find.text('Go on'));

    // Another one can't be started meanwhile.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, tile('cycling'));
    await tap(tester, find.text('Start'));
    expect(find.textContaining('"Running" is still open'), findsOneWidget);
    await open(tester); // the app was closed
    now = now.add(const Duration(hours: 1));
    await tap(tester, find.text('Continue'));
    expect(find.text('1:04:05'), findsOneWidget);
    await tap(tester, find.text('Finish'));
    expect(find.textContaining('How many jumps'), findsNothing);
    await tap(tester, find.text('Keep going'));
    expect(find.text('1:04:05'), findsOneWidget);
    await tap(tester, find.text('Finish'));
    await tap(tester, find.text('Save workout'));
    expect(find.text('Workout done! +25 XP'), findsOneWidget);
    expect((await saved()).logs.single.seconds, 3845);
    await forge(tester);
    expect(inRow(day, '1 h 4 min'), findsOneWidget);
  });

  testWidgets('jump rope can save a number of jumps', (tester) async {
    await open(tester);
    await forge(tester);
    await tap(tester, tile('jump_rope'));
    await tap(tester, find.text('Start'));
    await pass(tester, const Duration(minutes: 5));
    await tap(tester, find.text('Finish'));
    await tester.enterText(
        find.widgetWithText(TextField, 'How many jumps? (optional)'), '420');
    await tap(tester, find.text('Save workout'));
    expect(inRow(day, '5 min, 420 jumps'), findsOneWidget);
  });

  testWidgets('a forgotten clock can be corrected, but not made longer',
      (tester) async {
    await open(tester);
    await forge(tester);
    for (final (typed, seconds) in [('30', 1800), ('9999', 36000)]) {
      await tap(tester, tile('stretching'));
      await tap(tester, find.text('Start'));
      await pass(tester, const Duration(hours: 10));
      await tap(tester, find.text('Finish'));
      await tester.enterText(find.widgetWithText(TextField, 'Minutes'), typed);
      await tap(tester, find.text('Save workout'));
      expect((await saved()).logs.first.seconds, seconds);
    }
  });

  testWidgets('weight training: own exercises, sets, rest and last time',
      (tester) async {
    await open(tester);
    await forge(tester);
    await tap(tester, tile('weights'));
    await tap(tester, find.text('Add exercise'));
    await tap(tester, find.text('Add'));
    expect(find.text('Add a name first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Squat');
    await tap(tester, find.text('Add'));
    expect(find.text('Not done yet'), findsOneWidget);
    await tap(tester, find.text('Start'));

    await tap(tester, find.byTooltip('Mark set 1 as done'));
    expect(find.text('Type how many reps first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '12');
    await tap(tester, find.text('Add set'));
    expect(find.text('12'), findsNWidgets(2), reason: 'copied');
    await tester.enterText(find.byType(TextField).last, '9');
    await tester.tap(find.byTooltip('Mark set 1 as done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Rest'), findsOneWidget);
    await pass(tester, const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(find.text('Rest is over'), findsOneWidget);
    await tap(tester, find.byTooltip('Mark set 2 as done'));
    await tap(tester, find.text('Skip rest'));
    await tap(tester, find.text('Finish'));
    await tap(tester, find.text('Save workout'));
    expect(inRow(day, '2 sets, 21 reps'), findsOneWidget);

    await tap(tester, tile('weights'));
    expect(find.text('Last time: 12, 9 reps'), findsOneWidget);
    await tap(tester, find.text('Start'));
    expect(find.widgetWithText(TextField, '12'), findsOneWidget);
    expect(find.widgetWithText(TextField, '9'), findsOneWidget);
    // Nothing done yet, so there is nothing to save.
    await tap(tester, find.text('Finish'));
    await tap(tester, find.text('Stop workout'));
    expect(find.text('Start'), findsOneWidget);
    expect((await saved()).logs, hasLength(1));
  });

  testWidgets('a workout of your own, with sets and reps', (tester) async {
    await open(tester);
    await forge(tester);
    await tap(tester, find.text('Add your own'));
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.enterText(find.byType(TextField), 'running');
    await tap(tester, save);
    expect(find.text('You already have "running".'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Calisthenics');
    await tap(tester, save);
    expect(find.text('Pick an icon.'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('icon-star')));
    await tap(tester, save);
    expect(find.text('Choose timer, or sets and reps.'), findsOneWidget);
    await tap(tester, find.text('Sets and reps'));
    await tap(tester, save);
    final own = (await saved()).setup.custom.single;
    expect((own.name, own.icon, own.tracking),
        ('Calisthenics', 'star', Tracking.sets));
    await tap(tester, tile(own.id));
    expect(find.text('Add exercise'), findsOneWidget);
    expect(find.text('Rest between sets'), findsOneWidget);
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Take off the list'));
    expect(tile(own.id), findsNothing);
    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    expect(tile(own.id), findsOneWidget);
  });

  testWidgets('walking shows steps once connected', (tester) async {
    phone
      ..now = HealthStatus.off
      ..onSteps = ((_, _) => 6240)
      ..onMeters = ((_, _) => 4300);
    await open(tester);
    await forge(tester);
    await tap(tester, tile('walking'));
    expect(phone.asked, 0);
    await tap(tester, find.text('Connect'));
    expect(find.text('6,240'), findsOneWidget);
    expect(find.text('4.3 km'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('refusing says how to allow it later', (tester) async {
    phone
      ..now = HealthStatus.off
      ..allowed = (steps: false, distance: false, runs: false);
    await open(tester);
    await forge(tester);
    await tap(tester, find.text('Connect'));
    expect(find.textContaining('Not connected.'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('seven days, and the calendar opens the same day view',
      (tester) async {
    await log(day.addDays(-1), Activity.running);
    await log(day.addDays(-1), Activity.weights, seconds: 1500);
    await log(day.addDays(-7), Activity.cycling);
    await log(day.addDays(-500), Activity.walking);
    await HealthRepository(store)
        .saveDay(day.addDays(-1), const HealthDay(steps: 8000, meters: 6000));
    await open(tester);
    await forge(tester);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(row(day.addDays(-6)), findsOneWidget);
    expect(row(day.addDays(-7)), findsNothing);
    expect(inRow(day, 'No workout'), findsOneWidget);
    expect(inRow(day.addDays(-1), 'Running  32 min'), findsOneWidget);
    expect(inRow(day.addDays(-1), '2 sets, 18 reps'), findsOneWidget);

    Future<void> check() async {
      expect(find.byType(DayScreen), findsOneWidget);
      expect(find.text('Tuesday, December 22, 2026'), findsOneWidget);
      expect(find.text('Squat: 10, 8 reps'), findsOneWidget);
      expect(find.text('8,000'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tap(tester, row(day.addDays(-1)));
    await check();
    await tap(
        tester,
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Today')));
    await tap(tester, find.byTooltip('Your profile'));
    Finder cell(Day d) => find.byKey(ValueKey('workouts-$d'));
    await tap(tester, cell(day.addDays(-1)));
    await check();

    // It goes back to the first workout, over a year ago.
    await tester.drag(find.byType(DayGrid).first, const Offset(5000, 0));
    await tester.pumpAndSettle();
    await tap(tester, cell(day.addDays(-500)));
    expect(find.text('Walking'), findsOneWidget);
  });

  testWidgets('unreadable workouts are left alone', (tester) async {
    store.saved['activities'] = '{"version": 9}';
    await open(tester);
    await forge(tester);
    expect(find.textContaining("saved workouts couldn't be opened"),
        findsOneWidget);
    expect(store.saved['activities'], '{"version": 9}');
  });

  test('every default icon exists', () {
    for (final a in Activity.defaults) {
      expect(activityIcons, contains(a.icon));
    }
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.5, 2.0]) {
      store.saved.clear();
      phone.now = HealthStatus.off;
      phone.onSteps = (_, _) => 12345;
      phone.onMeters = (_, _) => 10400;
      await log(day.addDays(-1), Activity.weights);
      await log(day, Activity.running);
      await open(tester, size: const Size(320, 6000), textScale: scale);
      void check(String what) =>
          expect(tester.takeException(), isNull, reason: '$what at $scale');
      check('Today');
      await forge(tester);
      check('The Forge');
      await tap(tester, row(day.addDays(-1)));
      check('day');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Add your own'));
      check('editor');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, tile('walking'));
      await tap(tester, find.text('Connect'));
      check('steps');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, tile('weights'));
      await tap(tester, find.text('Add exercise'));
      await tester.enterText(find.byType(TextField), 'Squat');
      await tap(tester, find.text('Add'));
      await tap(tester, find.text('Start'));
      await tap(tester, find.byTooltip('Mark set 1 as done'));
      expect(find.text('Skip rest'), findsOneWidget);
      check('sets');
      now = now.add(const Duration(hours: 4));
      await tap(tester, find.text('Finish'));
      check('finish');
      await tap(tester, find.text('Save workout'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      now = DateTime(2026, 12, 23, 15, 20);
    }
  });
}
