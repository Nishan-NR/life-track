import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/back.dart';
import 'package:flutter_application_1/screens/home_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final day = Day(2026, 12, 23);
  late FakeStore store;
  setUp(() => store = FakeStore());

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Size size = const Size(390, 4000),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 15)),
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

  final arrow = find.byType(AppBackButton);
  Finder title(String text) => find.widgetWithText(AppBar, text);

  Future<void> tapArrow(WidgetTester tester) => tap(tester, arrow);

  Future<void> androidBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// Runs the same test with the arrow and with Android's own back.
  void both(
    String name,
    Future<void> Function(
            WidgetTester tester, Future<void> Function(WidgetTester) back)
        body,
  ) {
    testWidgets('$name, with the arrow', (t) => body(t, tapArrow));
    testWidgets('$name, with Android back', (t) => body(t, androidBack));
  }

  Future<void> saveWorkout() => ForgeRepository(store).savePlan(ForgePlan(
        workouts: [
          Workout(id: 'w', name: 'Push', exercises: const [
            Exercise(name: 'Press', sets: 2, amount: 10),
          ]),
        ],
        once: [OneOff(id: 'o', workoutId: 'w', day: day)],
      ));

  both('tabs go back one by one and end at Today', (tester, back) async {
    await open(tester);
    expect(arrow, findsNothing);
    expect(find.byTooltip('Your profile'), findsOneWidget);
    for (final t in ['Calendar', 'The Forge', 'Skill Tree', 'The Forge']) {
      await tab(tester, t);
      expect(arrow, findsOneWidget);
    }
    for (final t in ['Skill Tree', 'Calendar', 'Today']) {
      await back(tester);
      expect(title(t), findsOneWidget);
    }
    expect(arrow, findsNothing);
    // Going to Today by its tab starts over.
    await tab(tester, 'Calendar');
    await tab(tester, 'Today');
    await tab(tester, 'The Forge');
    await back(tester);
    expect(title('Today'), findsOneWidget);
  });

  both('the year goes back to the month first', (tester, back) async {
    await open(tester);
    await tab(tester, 'The Forge');
    await tab(tester, 'Calendar');
    await tap(tester, find.text('Year'));
    final month = find.byTooltip('Next month');
    expect(month, findsNothing);
    await back(tester);
    expect(title('Calendar'), findsOneWidget);
    expect(month, findsOneWidget);
    await back(tester);
    expect(title('The Forge'), findsOneWidget);
  });

  testWidgets('Android back on Today leaves the app', (tester) async {
    await open(tester);
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    await tab(tester, 'Calendar');
    await androidBack(tester);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await androidBack(tester);
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('every screen on top has one arrow, at the top left, big enough',
      (tester) async {
    await saveWorkout();
    for (final scale in [1.0, 2.0]) {
      await open(tester, size: const Size(320, 6000), textScale: scale);
      Future<void> check(String name) async {
        expect(arrow, findsOneWidget, reason: name);
        expect(find.byTooltip('Back'), findsOneWidget, reason: name);
        final box = tester.getRect(arrow);
        expect(box.left, lessThan(8), reason: name);
        expect(box.top, lessThan(8), reason: name);
        expect(box.width, greaterThanOrEqualTo(48), reason: name);
        expect(box.height, greaterThanOrEqualTo(48), reason: name);
        final text = find.descendant(
            of: find.byType(AppBar), matching: find.byType(Text));
        if (text.evaluate().isNotEmpty) {
          expect(tester.getRect(text.first).left,
              greaterThanOrEqualTo(box.right - 1),
              reason: name);
        }
        expect(tester.takeException(), isNull, reason: name);
      }

      Future<void> visit(Finder button, String name) async {
        await tap(tester, button);
        await check(name);
        await tapArrow(tester);
      }

      await visit(find.byTooltip(RegExp('left today')), 'the bell');
      await visit(find.text('Weekly recap'), 'recap');
      await visit(find.byTooltip('Edit daily quests'), 'quests');
      await tap(tester, find.byTooltip('Your profile'));
      await check('profile');
      await tap(tester, find.text('Medicine and reminders'));
      await check('medicine');
      await visit(find.text('Add medicine').first, 'medicine editor');
      await tapArrow(tester);
      await tapArrow(tester);

      await tab(tester, 'The Forge');
      await check('The Forge');
      await visit(find.text('New workout'), 'workout editor');
      await visit(find.text('Add your own'), 'own workout editor');
      await visit(find.byKey(const ValueKey('activity-weights')), 'weights');
      await visit(find.textContaining('loop').last, 'loop');
      await tab(tester, 'Skill Tree');
      await check('Skill Tree');
      await tap(tester, find.text('Add a skill'));
      await check('skill editor');
      await visit(find.text('Add from a file instead'), 'skill file');
      await tapArrow(tester);
      await tab(tester, 'Calendar');
      await check('Calendar');
      await tab(tester, 'Today');
    }
  });

  both('unsaved changes ask first', (tester, back) async {
    await open(tester);
    await tap(tester, find.byTooltip('Your profile'));
    await tap(tester, find.text('Medicine and reminders'));
    await tap(tester, find.text('Add medicine').first);
    await back(tester);
    expect(title('Add medicine'), findsNothing, reason: 'nothing changed');
    await tap(tester, find.text('Add medicine').first);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Iron');
    await tester.pump();
    await back(tester);
    await tap(tester, find.text('Keep editing'));
    expect(find.text('Iron'), findsOneWidget);
    await back(tester);
    await tap(tester, find.text('Discard'));
    expect(title('Medicine and reminders'), findsOneWidget);
    expect(find.text('Iron'), findsNothing);
  });

  testWidgets('a dialog with typed text asks too, then only it closes',
      (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Edit daily quests'));
    await tap(tester, find.byTooltip('Remove Drink water'));
    await tap(tester, find.text('Add a quest').first);
    await androidBack(tester);
    expect(find.byType(AlertDialog), findsNothing);
    await tap(tester, find.text('Add a quest').first);
    await tester.enterText(find.byType(TextField), 'Stretch');
    await tester.pump();
    await androidBack(tester);
    await tap(tester, find.text('Discard'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(title('Daily quests'), findsOneWidget);
  });

  testWidgets('the arrow closes the keyboard first', (tester) async {
    await open(tester);
    await tab(tester, 'The Forge');
    await tap(tester, find.text('New workout'));
    await tap(tester, find.widgetWithText(TextField, 'Workout name'));
    expect(tester.testTextInput.isVisible, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tapArrow(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(title('New workout'), findsOneWidget);
    tester.view.resetViewInsets();
    await tapArrow(tester);
    expect(title('New workout'), findsNothing);
  });

  both('a running workout stays open to continue later', (tester, back) async {
    await saveWorkout();
    await open(tester);
    await tap(tester, find.text('Start'));
    await tap(tester, find.text('Set 1'));
    await back(tester);
    expect(title('Today'), findsOneWidget);
    await tap(tester, find.textContaining('Continue').first);
    expect(find.text('1 of 2 sets done'), findsOneWidget);
  });

  both('opened from a reminder, the way back is Today', (tester, back) async {
    final c = await open(tester);
    await tab(tester, 'The Forge');
    await tab(tester, 'Skill Tree');
    await tap(tester, find.text('Add a skill'));
    openToday(c);
    await tester.pumpAndSettle();
    if (arrow.evaluate().isNotEmpty) await back(tester);
    expect(title('Today'), findsOneWidget);
    expect(arrow, findsNothing);
    await tab(tester, 'Calendar');
    await back(tester);
    expect(title('Today'), findsOneWidget);
  });
}
