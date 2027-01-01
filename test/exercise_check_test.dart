import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/activity.dart';
import 'package:flutter_application_1/forge/activity_controller.dart';
import 'package:flutter_application_1/forge/day_log.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/lift_controller.dart';
import 'package:flutter_application_1/forge/weight.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/exercise_checks.dart';
import 'package:flutter_application_1/screens/lift_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Ticking whole exercises, and choosing None, kg or lb.
void main() {
  final day = Day(2027, 1, 1);
  late DateTime now;
  late FakeStore store;
  late ProviderContainer c;

  setUp(() {
    now = DateTime(2027, 1, 1, 15);
    store = FakeStore();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 5000),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) => tap(
      tester,
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text(name)));

  Finder check(String name) => find.widgetWithText(ExerciseCheck, name);
  bool? ticked(WidgetTester tester, String name) =>
      tester.widget<ExerciseCheck>(check(name)).done;
  Finder unit(String name) => find.widgetWithText(ChoiceChip, name);
  String? chosen(WidgetTester tester) => (tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((chip) =>
              chip.selected &&
              ['None', 'kg', 'lb'].contains((chip.label as Text).data))
          .single
          .label as Text)
      .data;

  Future<void> addByName(WidgetTester tester, String name) async {
    await tap(tester, find.text('Add exercise'));
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        name);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Add'));
  }

  Future<void> weightTraining(WidgetTester tester) async {
    await tab(tester, 'The Forge');
    await tap(tester, find.byKey(const ValueKey('activity-weights')));
  }

  Future<void> savePlan() => ForgeRepository(store).savePlan(ForgePlan(
        workouts: [
          Workout(id: 'w', name: 'Legs', exercises: [
            const Exercise(name: 'Squat', sets: 3, amount: 10, weight: '40 kg'),
            const Exercise(name: 'Plank', sets: 2, amount: 30, timed: true),
          ]),
        ],
        once: [OneOff(id: 'o', workoutId: 'w', day: day)],
      ));

  testWidgets('an exercise with only a name can be ticked and finished',
      (tester) async {
    await open(tester);
    await weightTraining(tester);
    await addByName(tester, 'Face pull');
    expect(ticked(tester, 'Face pull'), isFalse);
    await tap(tester, check('Face pull'));
    expect(find.text('Save workout'), findsOneWidget, reason: 'all done');
    await tap(tester, find.text('Save workout'));
    final data = c.read(activityProvider).requireValue;
    expect(data.session, isNull);
    expect(data.logs.single.exercises.single.reps, [0]);
    expect(c.read(dayLogsProvider)[day]!.workouts, hasLength(1));
    expect(c.read(dayLogsProvider)[day]!.workouts.single.details,
        ['Face pull: 1 set']);
    expect(c.read(liftBookProvider).lift('Face pull')?.best, isNull);

    await tap(tester, find.byKey(const ValueKey('activity-weights')));
    expect(find.text('Done today: 1 set'), findsOneWidget);
  });

  testWidgets('a tick starts the workout, and unticking takes it back',
      (tester) async {
    await open(tester);
    await weightTraining(tester);
    await addByName(tester, 'Squat');
    await addByName(tester, 'Row');
    await tap(tester, check('Squat'));
    expect(ticked(tester, 'Squat'), isTrue);
    expect(ticked(tester, 'Row'), isFalse);
    await tap(tester, check('Squat'));
    expect(c.read(activityProvider).requireValue.session, isNull);
    expect(ticked(tester, 'Squat'), isFalse);

    // Once started by hand, it stays open.
    await tap(tester, find.text('Start'));
    await tap(tester, check('Row'));
    await tap(tester, check('Row'));
    expect(c.read(activityProvider).requireValue.session, isNotNull);

    // It is on Today too, and can be finished from there.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tab(tester, 'Today');
    await tap(tester, check('Row'));
    await tap(tester, check('Squat'));
    await tap(tester, find.text('Save workout'));
    expect(c.read(activityProvider).requireValue.logs, hasLength(1));
  });

  testWidgets('finishing can be undone', (tester) async {
    await open(tester);
    await weightTraining(tester);
    await addByName(tester, 'Squat');
    await tap(tester, check('Squat'));
    await tap(tester, find.text('Save workout'));
    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    final data = c.read(activityProvider).requireValue;
    expect(data.logs, isEmpty);
    expect(data.session!.setsDone, 1);
    expect(store.saved.keys.where((k) => k.startsWith('activity_log/')),
        isEmpty);
  });

  for (final place in ['Today', 'The Forge']) {
    testWidgets('a planned workout is ticked off on $place', (tester) async {
      await savePlan();
      await open(tester);
      await tab(tester, place);
      await tap(tester, check('Squat'));
      expect(ticked(tester, 'Squat'), isTrue);
      expect(c.read(forgeProvider).requireValue.session, isNotNull);
      await tap(tester, check('Squat'));
      expect(c.read(forgeProvider).requireValue.session, isNull);

      await tap(tester, check('Squat'));
      await tap(tester, check('Plank'));
      expect(find.text('All exercises done!'), findsOneWidget);
      await tap(tester, find.text('Not yet'));
      await tap(tester, find.widgetWithText(FilledButton, 'Finish'));
      final data = c.read(forgeProvider).requireValue;
      expect(data.session, isNull);
      expect(data.history, hasLength(1));
      expect(c.read(dayLogsProvider)[day]!.workouts, hasLength(1));
      expect(find.text('New best!'), findsNothing);
      final squat = c.read(liftBookProvider).lift('Squat')!;
      expect((squat.best, squat.working?.label(WeightUnit.kg)), (null, '40 kg'));
    });
  }

  testWidgets('inside a planned workout, with single sets', (tester) async {
    await savePlan();
    await open(tester);
    await tap(tester, find.text('Start'));
    await tap(tester, find.byTooltip('Mark set 1 as done'));
    expect(ticked(tester, 'Squat'), isFalse);
    await tap(tester, check('Squat'));
    expect(ticked(tester, 'Squat'), isTrue);
    await tap(tester, check('Squat'));
    expect(c.read(forgeProvider).requireValue.session!.done, 0);
    await tap(tester, check('Squat'));
    await tap(tester, check('Plank'));
    await tap(tester, find.text('Finish workout'));
    expect(find.byType(ExerciseCheck), findsNothing, reason: 'back on Today');
    expect(c.read(forgeProvider).requireValue.history, hasLength(1));
  });

  testWidgets('weights that were typed still make a best', (tester) async {
    await savePlan();
    await open(tester);
    await tap(tester, find.text('Start'));
    await tester.enterText(find.widgetWithText(TextField, 'kg').first, '60');
    await tap(tester, check('Squat'));
    await tap(tester, check('Plank'));
    await tap(tester, find.text('Finish workout'));
    expect(find.text('New best!'), findsOneWidget);
    expect(c.read(liftBookProvider).lift('Squat')!.best!.label(WeightUnit.kg),
        '60 kg');
  });

  testWidgets('another open workout is said, not replaced', (tester) async {
    await savePlan();
    await open(tester);
    await c.read(activityProvider.notifier).start(Activity.running);
    await tester.pumpAndSettle();
    await tap(tester, check('Squat'));
    expect(find.textContaining('"Running" is still open'), findsOneWidget);
    expect(c.read(forgeProvider).requireValue.session, isNull);
  });

  testWidgets('None is the default, and keeps the weight and best',
      (tester) async {
    await open(tester);
    await weightTraining(tester);
    await tap(tester, find.text('Add exercise'));
    expect(chosen(tester), 'None');
    await tester.enterText(find.byType(TextField), 'Squat');
    await tap(tester, find.text('Add'));
    await tap(tester, find.text('Start'));
    expect(chosen(tester), 'None');
    expect(find.widgetWithText(TextField, 'kg'), findsNothing);

    await tap(tester, unit('kg'));
    await tester.enterText(find.widgetWithText(TextField, 'kg'), '40');
    await tap(tester, unit('None'));
    expect(find.widgetWithText(TextField, 'kg'), findsNothing);
    await tap(tester, unit('kg'));
    expect(find.widgetWithText(TextField, '40'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Reps'), '8');
    await tap(tester, find.byTooltip('Mark set 1 as done'));
    await tap(tester, find.text('Finish'));
    await tap(tester, find.text('Save workout'));
    expect(c.read(liftBookProvider).lift('Squat')!.best!.label(WeightUnit.kg),
        '40 kg');

    await c.read(liftSetupProvider.notifier).setUnit('Squat', null);
    await tester.pumpAndSettle();
    expect(c.read(liftBookProvider).lift('squat')!.best, isNotNull);
    await c.read(liftSetupProvider.notifier).setUnit('Squat', WeightUnit.lb);
    await open(tester);
    await weightTraining(tester);
    await tap(tester, find.text('Start'));
    expect(chosen(tester), 'lb');
    expect(find.widgetWithText(TextField, '88.2'), findsOneWidget);
  });

  testWidgets('the workout editor has the same choice', (tester) async {
    await savePlan();
    await open(tester);
    await tab(tester, 'The Forge');
    await tap(tester, find.byTooltip('More for Legs'));
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('Add exercise'));
    expect(chosen(tester), 'None');
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('Squat'));
    expect(chosen(tester), 'kg');
    await tap(tester, unit('None'));
    expect(find.textContaining('Weight for next time'), findsNothing);
    await tap(tester, unit('kg'));
    expect(find.widgetWithText(TextField, '40'), findsOneWidget);
    await tap(tester, unit('None'));
    await tap(tester, find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Save')));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    await tab(tester, 'Today');
    await tap(tester, find.text('Start'));
    expect(find.byType(SetRow), findsNothing);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.6, 2.0]) {
      store = FakeStore();
      await savePlan();
      await open(tester, size: const Size(320, 9000), textScale: scale);
      void fits(String what) =>
          expect(tester.takeException(), isNull, reason: '$what at $scale');
      fits('Today');
      await tap(tester, check('Squat'));
      fits('Today, started');
      await tap(tester, find.text('Continue'));
      fits('session');
      await tap(tester, check('Plank'));
      fits('question');
      await tap(tester, find.text('Finish workout'));
      await weightTraining(tester);
      await addByName(tester, 'Bulgarian split squat');
      fits('list');
      await tap(tester, find.text('Start'));
      await tap(tester, unit('lb'));
      fits('sets');
    }
  });
}
