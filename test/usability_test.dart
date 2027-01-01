import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/activity.dart';
import 'package:flutter_application_1/forge/activity_controller.dart';
import 'package:flutter_application_1/forge/forge_controller.dart';
import 'package:flutter_application_1/forge/forge_data.dart';
import 'package:flutter_application_1/forge/forge_repository.dart';
import 'package:flutter_application_1/forge/pushup_controller.dart';
import 'package:flutter_application_1/forge/workout.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/neon.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// What was found in the review of 2027-01-01: every feature is easy to find,
/// each tap does something, and nothing fails in silence.
void main() {
  final day = Day(2027, 1, 1);
  late FakeStore store;
  late ProviderContainer c;

  setUp(() => store = FakeStore());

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
      clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 15)),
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

  Future<void> add(WidgetTester tester, String what) async {
    await tap(tester, find.widgetWithText(FloatingActionButton, 'Add'));
    await tap(tester, find.widgetWithText(ListTile, what));
  }

  Finder title(String text) => find.widgetWithText(AppBar, text);
  Color accentOf(WidgetTester tester, Finder f) =>
      Theme.of(tester.element(f)).colorScheme.primary;

  Future<void> savePlan() => ForgeRepository(store).savePlan(ForgePlan(
        workouts: [
          Workout(id: 'w', name: 'Legs', exercises: [
            const Exercise(name: 'Squat', sets: 3, amount: 10),
          ]),
        ],
        once: [OneOff(id: 'o', workoutId: 'w', day: day)],
      ));

  testWidgets('everything can be added from one button on Today',
      (tester) async {
    await open(tester, size: const Size(377, 831));
    await add(tester, 'To-do');
    expect(tester.testTextInput.isVisible, isTrue);
    for (final (what, page, section) in [
      ('Workout', 'Add a workout', Section.forge),
      ('Pushups', 'Pushups', Section.forge),
      ('Skill', 'Add a skill', Section.skills),
      ('Medicine', 'Add medicine', Section.medicine),
    ]) {
      await add(tester, what);
      expect(title(page), findsOneWidget);
      expect(accentOf(tester, title(page)), section.accent, reason: what);
      await tap(tester, find.byTooltip('Back'));
    }
    for (final name in ['Calendar', 'The Forge', 'Skill Tree']) {
      await tab(tester, name);
      expect(find.byType(FloatingActionButton), findsNothing);
    }
  });

  testWidgets('each tab has its own accent, and Today has them by group',
      (tester) async {
    await open(tester);
    for (final (name, section) in [
      ('Today', Section.today),
      ('Calendar', Section.calendar),
      ('The Forge', Section.forge),
      ('Skill Tree', Section.skills),
    ]) {
      await tab(tester, name);
      expect(accentOf(tester, title(name)), section.accent);
      expect(accentOf(tester, find.byType(NavigationBar)), section.accent);
    }
    await tab(tester, 'Today');
    expect(accentOf(tester, find.text('Workout')), AppColors.red);
    expect(accentOf(tester, find.text('No skills yet. Add one')),
        AppColors.neonGreen);
  });

  testWidgets('the add button without a text goes to the field',
      (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Add to-do'));
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField).first, 'Read');
    await tester.pumpAndSettle();
    // Said in words while typing, not only with an icon.
    expect(find.text('Every day until…'), findsOneWidget);
    await tap(tester, find.byTooltip('Add to-do'));
    expect(c.read(tasksProvider).requireValue.single.title, 'Read');
  });

  testWidgets('a to-do without a name says so', (tester) async {
    await open(tester);
    await c.read(tasksProvider.notifier).add('Read', day);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Edit to-do'));
    await tester.enterText(find.widgetWithText(TextField, 'To-do'), ' ');
    await tap(tester, find.text('Save'));
    expect(find.widgetWithText(ProblemText, 'Add a name first.'),
        findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('pushups can be started again from their own page',
      (tester) async {
    await open(tester);
    await c.read(pushupProvider.future);
    await c.read(pushupProvider.notifier).begin(20);
    await c.read(pushupProvider.notifier).complete();
    await c.read(pushupProvider.notifier).remove();
    await tester.pumpAndSettle();
    await add(tester, 'Pushups');
    expect(find.text('Not started'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Start'));
    await tap(tester, find.text('Save'));
    expect(c.read(pushupProvider).requireValue.due, isTrue);
  });

  testWidgets('pushups have a visible pause, and resume', (tester) async {
    await open(tester);
    await c.read(pushupProvider.future);
    await c.read(pushupProvider.notifier).begin(20);
    await tester.pumpAndSettle();
    await add(tester, 'Pushups');
    await tap(tester, find.text('Pause pushups'));
    expect(c.read(pushupProvider).requireValue.due, isFalse);
    expect(find.text('Pause pushups'), findsNothing);
    await tap(tester, find.widgetWithText(FilledButton, 'Resume'));
    expect(c.read(pushupProvider).requireValue.due, isTrue);
  });

  testWidgets('a finished unplanned workout on Today opens its day',
      (tester) async {
    await open(tester);
    await c.read(activityProvider.future);
    await c.read(activityProvider.notifier).start(Activity.stretching);
    await c.read(activityProvider.notifier).finish(seconds: 600);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Stretching'));
    expect(title('Workouts of the day'), findsOneWidget);
  });

  testWidgets('no title without content when the progress is unreadable',
      (tester) async {
    store.saved['levels'] = 'broken';
    await open(tester);
    expect(find.text('Last 7 days'), findsNothing);
    expect(store.saved['levels'], 'broken');
  });

  testWidgets('unreadable workouts and pushups are said on Today',
      (tester) async {
    store.saved['pushups'] = 'broken';
    store.saved['activities'] = 'broken';
    await open(tester);
    expect(find.textContaining('saved pushups'), findsWidgets);
    expect(find.textContaining('saved finished workouts'), findsWidgets);
    await add(tester, 'Pushups');
    expect(find.textContaining('saved pushups'), findsOneWidget);
    expect(store.saved['pushups'], 'broken');
    expect(store.saved['activities'], 'broken');
  });

  testWidgets('the calendar shows unplanned workouts and pushups, and opens '
      'them', (tester) async {
    await open(tester);
    await c.read(activityProvider.future);
    final activities = c.read(activityProvider.notifier);
    await activities.start(Activity.stretching);
    await activities.finish(seconds: 600);
    await c.read(pushupProvider.future);
    await c.read(pushupProvider.notifier).begin(20);
    await c.read(pushupProvider.notifier).complete();
    await tab(tester, 'Calendar');
    expect(find.text('Workout done, 10 min'), findsOneWidget);
    expect(find.text('Nothing planned.'), findsNothing);
    await tap(tester, find.widgetWithText(ListTile, 'Stretching'));
    expect(title('Workouts of the day'), findsOneWidget);
  });

  testWidgets('a workout can be started and planned from the calendar',
      (tester) async {
    await open(tester);
    await tab(tester, 'Calendar');
    await tap(tester, find.text('Make a workout to plan'));
    expect(title('New workout'), findsOneWidget);

    await savePlan();
    await open(tester);
    await tab(tester, 'Calendar');
    await tap(tester, find.widgetWithText(ListTile, 'Legs'));
    expect(c.read(forgeProvider).requireValue.session, isNotNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Continue'));
    expect(title('Legs'), findsOneWidget);
  });

  testWidgets('own workouts have buttons, and skills can come from a file',
      (tester) async {
    await savePlan();
    await open(tester);
    await tab(tester, 'The Forge');
    expect(find.widgetWithText(FilledButton, 'Start now'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Plan for a date'),
        findsOneWidget);
    await tab(tester, 'Skill Tree');
    await tap(tester, find.text('Add from a file'));
    expect(accentOf(tester, find.byType(AppBar)), AppColors.neonGreen);
  });

  testWidgets('an empty list behind the bell says so', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Nothing left today'));
    expect(find.textContaining('You are free.'), findsOneWidget);
  });

  testWidgets('the profile has a row with its name', (tester) async {
    await open(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Your profile'));
    expect(title('Profile'), findsOneWidget);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.6, 2.0]) {
      store = FakeStore();
      await savePlan();
      await open(tester, size: const Size(320, 9000), textScale: scale);
      void fits(String what) =>
          expect(tester.takeException(), isNull, reason: '$what at $scale');
      await tap(tester, find.widgetWithText(FloatingActionButton, 'Add'));
      fits('add');
      await tap(tester, find.widgetWithText(ListTile, 'Workout').last);
      fits('workout');
      await tap(tester, find.byTooltip('Back'));
      await add(tester, 'Pushups');
      fits('pushups');
      await tap(tester, find.byTooltip('Back'));
      await tab(tester, 'Calendar');
      fits('calendar');
      await tab(tester, 'The Forge');
      fits('The Forge');
      await tab(tester, 'Skill Tree');
      fits('Skill Tree');
    }
  });
}
