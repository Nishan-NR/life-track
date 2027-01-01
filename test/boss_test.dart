import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/level_progress.dart';
import 'package:flutter_application_1/levels/levels.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/boss.dart';
import 'package:flutter_application_1/screens/home_shell.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/screens/skill_tree_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final day = Day(2026, 12, 23);
  final first = levels.first;
  late FakeStore store;

  setUp(() => store = FakeStore());

  /// Level 1 with [xp] XP and all but [stepsLeft] of its steps.
  Future<void> save({
    int xp = 150,
    int stepsLeft = 0,
    int beaten = 0,
  }) async {
    await store.write('levels', {
      'version': 1,
      'challenges': {
        for (final l in levels.take(beaten))
          l.id: {'day': '2026-12-20', 'xp': 0},
      },
      'steps': {
        first.id: [for (final s in first.steps.skip(stepsLeft)) s.id],
      },
    });
    await store.write('xp_kept/medicine/x', {'2026-12-20': xp});
  }

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Size size = const Size(377, 831),
    double textScale = 1,
    bool reduceMotion = false,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 36, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 36, bottom: 48);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduceMotion);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      // These are about the XP that is switched off for now.
      xpOnProvider.overrideWithValue(true),
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 15, 20)),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    if (settle) await tester.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final button = find.byType(BossButton);
  final beat = find.text('Mark as beaten');
  Finder says(String text) =>
      find.descendant(of: button, matching: find.text(text));
  double glow(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(find
        .descendant(
            of: find.descendant(of: button, matching: find.byType(BossGlow)),
            matching: find.byType(DecoratedBox))
        .first);
    return (box.decoration as BoxDecoration).boxShadow!.single.spreadRadius;
  }

  test('says what is left', () {
    String left(int xp, int steps) => bossToGo(LevelProgress(
          levels: [first],
          finished: const {},
          tickedSteps: {
            first.id: {for (final s in first.steps.skip(steps)) s.id},
          },
          totalXp: 150 - xp,
        ));
    expect(left(80, 3), '3 steps and 80 XP to go');
    expect(left(0, 1), '1 step to go');
    expect(left(5, 0), '5 XP to go');
    expect(left(0, 0), 'The boss is open');
  });

  testWidgets('new and locked: tells what is left and opens the boss',
      (tester) async {
    await open(tester);
    expect(says('Boss challenge'), findsOneWidget);
    expect(says('Locked: 8 steps and 150 XP to go'), findsOneWidget);
    expect(find.byIcon(Icons.lock).hitTestable(), findsOneWidget);
    expect(tester.getSemantics(button),
        isSemantics(isButton: true, hasTapAction: true));

    final before = {...store.saved};
    await tap(tester, button);
    expect(find.widgetWithText(AppBar, 'Skill Tree'), findsOneWidget);
    expect(find.text(first.challenge).hitTestable(), findsOneWidget);
    expect(find.text('Locked: 8 steps and 150 XP to go').hitTestable(),
        findsOneWidget);
    expect(find.text('Steps to the boss').hitTestable(), findsOneWidget);
    expect(beat, findsNothing);
    expect(store.saved, before);
  });

  testWidgets('one of XP and steps is not enough', (tester) async {
    for (final (xp, left, text) in [
      (149, 0, 'Locked: 1 XP to go'),
      (500, 1, 'Locked: 1 step to go'),
    ]) {
      await save(xp: xp, stepsLeft: left);
      final c = await open(tester);
      expect(says(text), findsOneWidget);
      await tap(tester, button);
      expect(beat, findsNothing);
      expect(
          await c.read(savedLevelsProvider.notifier).beatBoss(first.id), isNull);
    }
  });

  testWidgets('ready: only the Skill Tree can mark it as beaten',
      (tester) async {
    await save();
    await open(tester);
    expect(says('Fight the boss'), findsOneWidget);
    expect(find.textContaining('Locked'), findsNothing);
    final before = {...store.saved};
    await tap(tester, button);
    expect(store.saved, before, reason: 'a tap on Today beats nothing');
    expect(find.text(first.challenge).hitTestable(), findsOneWidget);
    await tap(tester, beat.hitTestable());
    await tap(tester, find.text("Let's go"));
    await tester.pump(const Duration(seconds: 1));
    await tap(
        tester,
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Today')));
    expect(says('Boss challenge'), findsOneWidget, reason: 'the next one');
    expect(says('Locked: 6 steps and 150 XP to go'), findsOneWidget);
  });

  testWidgets('goes to the boss from wherever the Skill Tree was scrolled',
      (tester) async {
    await save(stepsLeft: 2);
    await open(tester, size: const Size(320, 568), textScale: 2);
    final c = ProviderScope.containerOf(tester.element(button));
    c.read(homeTabProvider.notifier).show(HomeTab.skillTree);
    await tester.pumpAndSettle();
    final boss = find.descendant(
        of: find.byType(SkillTreeScreen),
        matching: find.text('Boss challenge'));
    await tester.drag(
        find.byType(Scrollable).hitTestable().first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(boss.hitTestable(), findsNothing);
    await tap(
        tester,
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Today')));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tap(tester, button);
    expect(boss.hitTestable(), findsOneWidget);
  });

  testWidgets('with every boss beaten there is no button', (tester) async {
    await save(beaten: levels.length);
    await open(tester);
    expect(find.text('You beat every boss'), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('glows up once when ready, and not with reduced motion',
      (tester) async {
    await save();
    await open(tester, settle: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 440));
    expect(glow(tester), greaterThan(5));
    await tester.pump(const Duration(seconds: 1));
    expect(glow(tester), 1);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);

    await open(tester, reduceMotion: true, settle: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(glow(tester), 1);
    await tester.pumpAndSettle();
  });

  testWidgets("on screen without scrolling on Nishan's phone",
      (tester) async {
    await tester.runAsync(loadPhoneFont);
    for (final ready in [false, true]) {
      for (final busy in [false, true]) {
        store.saved.clear();
        if (ready) await save();
        if (busy) {
          await store.write('tasks', {
            'version': 1,
            'items': [
              for (var i = 0; i < 8; i++)
                {'id': '$i', 'title': 'Job $i', 'day': '$day'},
            ],
          });
          store.saved['forge'] = '{"version":1,"workouts":[{"id":"w",'
              '"name":"Push","exercises":[{"name":"x","sets":1,"amount":1}]}],'
              '"once":[{"id":"o","workout":"w","day":"$day"}]}';
        }
        await open(tester);
        final end = tester.getTopLeft(find.byType(NavigationBar)).dy;
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(button).dy, lessThan(end));
        final title = find.descendant(
            of: find.byType(Missions), matching: find.text('To-dos'));
        expect(tester.getBottomLeft(title).dy, lessThan(end));
      }
    }
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final ready in [false, true]) {
        await save(stepsLeft: ready ? 0 : 3, xp: ready ? 150 : 70);
        await open(tester, size: const Size(320, 5000), textScale: scale);
        expect(tester.takeException(), isNull);
        await tap(tester, button);
        expect(tester.takeException(), isNull, reason: 'Skill Tree $scale');
      }
    }
  });
}
