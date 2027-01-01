import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/pushup_controller.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/lift_widgets.dart';
import 'package:flutter_application_1/screens/pushup_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Pushups and weights, on the screens.
void main() {
  final day = Day(2026, 12, 23);
  late DateTime now;
  late FakeStore store;

  setUp(() {
    now = DateTime(2026, 12, 23, 15);
    store = FakeStore();
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Size size = const Size(390, 5000),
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
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
    return c;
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

  Finder field(String label) => find.widgetWithText(TextField, label);
  Finder inDialog(String text) => find.descendant(
      of: find.byType(AlertDialog), matching: find.text(text));

  Future<void> startPushups(WidgetTester tester) async {
    await tab(tester, 'The Forge');
    await tap(tester, find.widgetWithText(FilledButton, 'Start'));
    expect(find.widgetWithText(TextField, '20'), findsOneWidget);
    await tap(tester, inDialog('Save'));
  }

  testWidgets('pushups from the start to a new best, and the next day',
      (tester) async {
    final c = await open(tester);
    expect(find.byTooltip('Nothing left today'), findsOneWidget);
    await startPushups(tester);
    expect(find.text('0 of 20'), findsOneWidget);
    await tap(tester, find.text('+10'));
    expect(find.text('10 of 20'), findsOneWidget);

    await tab(tester, 'Today');
    expect(find.byTooltip('1 left today'), findsOneWidget);
    await tap(tester, find.text('Other'));
    await tester.enterText(field('How many did you do?'), '2');
    await tap(tester, inDialog('Save'));
    expect(find.text('12 of 20'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(find.text('10 of 20'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(find.text('20 of 20 done'), findsOneWidget);
    expect(find.byTooltip('Nothing left today'), findsOneWidget);

    await tap(tester, find.text('+10'));
    expect(find.text('30 done, 10 more than 20'), findsOneWidget);
    expect(find.text('New best: 30. From tomorrow: 25 a day.'), findsOneWidget);
    now = DateTime(2026, 12, 24, 9);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('0 of 25'), findsOneWidget);
    expect(find.text('New best yesterday: 30. Now 25 a day.'), findsOneWidget);
    await tap(tester, find.text('Keep 20 a day'));
    expect(find.text('0 of 20'), findsOneWidget);
    expect(c.read(pushupProvider).requireValue.best, 30);
    await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
    expect(find.text('0 of 25'), findsOneWidget);
  });

  testWidgets('the pushup screen changes, corrects, pauses and removes',
      (tester) async {
    await open(tester);
    await startPushups(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Done'));
    await tap(tester, find.text('Pushups'));
    expect(find.widgetWithText(AppBar, 'Pushups'), findsOneWidget);
    await tap(tester, find.byTooltip('Correct Today'));
    await tester.enterText(field('Pushups on that day'), '30');
    await tap(tester, inDialog('Save'));
    expect(find.text('30, new best'), findsOneWidget);
    await tap(tester, find.text('Change daily count'));
    expect(find.widgetWithText(TextField, '25'), findsOneWidget);
    await tester.enterText(field('From tomorrow'), '22');
    await tap(tester, inDialog('Save'));
    expect(find.text('22'), findsOneWidget);
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Pause'));
    expect(find.text('Paused'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Resume'));
    await tap(tester, find.text('Pushups').first);
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Remove'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PushupCard), findsNothing);
    expect(find.text('Best 30 in a day'), findsOneWidget);
  });

  testWidgets('reached pushups are one thing in the calendars and recap',
      (tester) async {
    await open(tester);
    await startPushups(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Done'));
    await tap(tester, find.text('+10'));
    expect(
        find.textContaining('30, new best', findRichText: true), findsWidgets);
    await tab(tester, 'Today');
    await tap(tester, find.text('Weekly recap'));
    expect(find.text('Thing done'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tab(tester, 'Calendar');
    await tap(tester, find.text('Year'));
    await tap(tester, find.byKey(ValueKey('grid-$day')));
    expect(find.textContaining('1 pushup goal'), findsOneWidget);
  });

  testWidgets('unreadable pushups are said, and never overwritten',
      (tester) async {
    store.saved['pushups'] = 'broken';
    await open(tester);
    await tab(tester, 'The Forge');
    expect(find.textContaining("saved pushups couldn't be opened"),
        findsOneWidget);
    expect(store.saved['pushups'], 'broken');
  });

  Future<void> saveSquats({String weight = '40 kg'}) =>
      ForgeRepository(store).savePlan(ForgePlan(
        workouts: [
          Workout(id: 'w', name: 'Legs', exercises: [
            Exercise(name: 'Squat', sets: 2, amount: 10, weight: weight),
            const Exercise(name: 'Plank', sets: 1, amount: 30, timed: true),
          ]),
        ],
        once: [OneOff(id: 'o', workoutId: 'w', day: day)],
      ));

  testWidgets('weight and reps per set, and a new best', (tester) async {
    await saveSquats();
    await open(tester);
    await tap(tester, find.text('Start'));
    expect(find.byType(SetRow), findsNWidgets(2));
    expect(find.widgetWithText(TextField, '40'), findsNWidgets(2));
    expect(find.widgetWithText(TextField, '10'), findsNWidgets(2));
    await tap(tester, field('kg').first);
    expect(
        tester.widget<TextField>(field('kg').first).controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 2),
        reason: 'typing replaces it');
    await tester.enterText(field('kg').first, '50');
    await tap(tester, find.byTooltip('Mark set 1 as done'));
    await tap(tester, find.text('Finish'));
    expect(find.text('New best!'), findsOneWidget);
    expect(find.text('New best: 50 kg. Next time: 45 kg.'), findsOneWidget);
    await tap(tester, find.text('Good'));

    await tab(tester, 'The Forge');
    expect(find.text('Now 45 kg, best 50 kg'), findsOneWidget);
    await tap(tester, find.byKey(ValueKey('day-$day')));
    expect(find.textContaining('Squat: 50 kg x 10, new best'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Now 45 kg, best 50 kg'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'lb'));
    expect(find.textContaining('110.2 lb'), findsWidgets);
    await tap(tester, find.widgetWithText(ChoiceChip, 'kg'));
    await tap(tester, find.text('Keep 40 kg'));
    expect(find.text('40 kg'), findsOneWidget);
    await tap(tester, find.text('Change weight or reps'));
    await tester.enterText(field('Weight for next time, kg'), '42,5');
    await tap(tester, inDialog('Save'));
    expect(find.text('42.5 kg'), findsOneWidget);
    await tap(tester, find.text("Don't count this"));
    expect(find.textContaining('not counted for the best'), findsOneWidget);
    expect(find.text('-'), findsOneWidget);
    await tap(tester, find.text('Count it'));
    expect(find.text('50 kg'), findsOneWidget);
  });

  testWidgets('a renamed exercise can keep its best', (tester) async {
    await saveSquats();
    await open(tester);
    await tap(tester, find.text('Start'));
    await tap(tester, find.byTooltip('Mark set 1 as done'));
    await tap(tester, find.text('Finish'));
    await tab(tester, 'The Forge');
    await tap(tester, find.byTooltip('More for Legs'));
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('Squat'));
    expect(find.widgetWithText(TextField, '40'), findsOneWidget);
    await tester.enterText(field('Exercise'), 'Back squat');
    await tester.pumpAndSettle();
    expect(find.text('Keep the best and history of "Squat"'), findsOneWidget);
    await tester.enterText(field('Weight for next time, kg'), '41');
    await tap(tester, inDialog('Save'));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    await tab(tester, 'Today');
    await tab(tester, 'The Forge');
    expect(find.text('Now 41 kg, best 40 kg'), findsOneWidget);
  });

  testWidgets('an unclear old note stays, and nothing is asked',
      (tester) async {
    await saveSquats(weight: '2 x 10 kg');
    await open(tester);
    await tap(tester, find.text('Start'));
    expect(find.byType(SetRow), findsNothing);
    expect(find.textContaining('2 x 10 kg'), findsOneWidget);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.6, 2.0]) {
      store = FakeStore();
      now = DateTime(2026, 12, 23, 15);
      await saveSquats(weight: '102.5 kg');
      await open(tester, size: const Size(320, 9000), textScale: scale);
      void check(String what) =>
          expect(tester.takeException(), isNull, reason: '$what at $scale');
      await tap(tester, find.text('Start'));
      check('session');
      await tester.enterText(field('kg').first, '112.5');
      await tap(tester, find.byTooltip('Mark set 1 as done'));
      await tap(tester, find.text('Finish'));
      check('new best');
      await tap(tester, find.text('Good'));
      await startPushups(tester);
      await tap(tester, find.widgetWithText(FilledButton, 'Done'));
      await tap(tester, find.text('+10'));
      check('The Forge');
      await tap(tester, find.text('Pushups').first);
      check('pushups');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.textContaining('Now 1'));
      check('lift');
      await tap(tester, find.text('Change weight or reps'));
      check('change');
      await tap(tester, find.text('Cancel'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tab(tester, 'Today');
      check('Today');
    }
  });
}
