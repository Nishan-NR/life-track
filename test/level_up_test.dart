import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/levels.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/level_up_screen.dart';
import 'package:flutter_application_1/screens/profile_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  late FakeStore store;
  setUp(() => store = FakeStore());

  /// With the first [beaten] bosses beaten, and the next one open.
  Future<void> open(
    WidgetTester tester, {
    int beaten = 0,
    Size size = const Size(377, 831),
    double textScale = 1,
    bool reduceMotion = false,
  }) async {
    store.saved.clear();
    final xp = levels.take(beaten + 1).fold(0, (sum, l) => sum + l.xp);
    await store.write('xp_kept/medicine/x', {'2026-12-20': xp});
    await store.write('levels', {
      'version': 1,
      'challenges': {
        for (final l in levels.take(beaten))
          l.id: {'day': '2026-12-20', 'xp': 0},
      },
      'steps': {
        for (final l in levels.take(beaten + 1))
          l.id: [for (final s in l.steps) s.id],
      },
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduceMotion);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      // These are about the XP that is switched off for now.
      xpOnProvider.overrideWithValue(true),
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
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

  Future<void> beat(WidgetTester tester) async {
    await tab(tester, 'Skill Tree');
    await tap(tester, find.text('Mark as beaten'));
  }

  final screen = find.byType(LevelUpScreen);

  test('every level has its own title', () {
    expect({for (final l in levels) l.title}, hasLength(levels.length));
    expect([for (final l in levels) l.title], isNot(contains('')));
    expect(levels[1].title, 'Iron Rookie');
  });

  testWidgets('shown once, with the title and what is next', (tester) async {
    await open(tester);
    expect(screen, findsNothing);
    expect(find.text('LEVEL 1 · Fresh Spark'), findsOneWidget);
    await beat(tester);
    for (final text in [
      'Level up!',
      'Iron Rookie',
      'Next: Component Crafter',
      'Rebuild the menu page in React.',
      'Boss: 6 steps and 150 XP to go',
      "Let's go",
    ]) {
      expect(find.descendant(of: screen, matching: find.text(text)).hitTestable(),
          findsOneWidget,
          reason: text);
    }
    await tap(tester, find.text("Let's go"));
    expect(screen, findsNothing);
    await tab(tester, 'Today');
    expect(find.text('LEVEL 2 · Iron Rookie'), findsOneWidget);
    expect(screen, findsNothing);
    await tap(tester, find.byTooltip('Your profile'));
    expect(
        find.descendant(
            of: find.byType(ProfileScreen), matching: find.text('Iron Rookie')),
        findsOneWidget);
  });

  testWidgets('undoing the boss brings the earlier title back',
      (tester) async {
    await open(tester);
    await beat(tester);
    await tap(tester, find.text("Let's go"));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
    await tester.pumpAndSettle();
    await tab(tester, 'Today');
    expect(find.text('LEVEL 1 · Fresh Spark'), findsOneWidget);
  });

  testWidgets('not shown for levels reached before, or after the last one',
      (tester) async {
    await open(tester, beaten: 3);
    expect(screen, findsNothing);
    expect(find.text('LEVEL 4 · Silver Smith'), findsOneWidget);
    await open(tester, beaten: levels.length - 1);
    await beat(tester);
    expect(screen, findsNothing);
    expect(find.textContaining('You finished every level!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the back button closes it too', (tester) async {
    await open(tester);
    await beat(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
    expect(find.widgetWithText(SnackBarAction, 'Undo'), findsOneWidget);
  });

  testWidgets('moves only for a moment, and not with reduced motion',
      (tester) async {
    for (final reduce in [false, true]) {
      await open(tester, reduceMotion: reduce);
      await tab(tester, 'Skill Tree');
      await tester.ensureVisible(find.text('Mark as beaten'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as beaten'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(screen, findsOneWidget);
      double scale() => tester
          .widget<Transform>(find
              .ancestor(of: find.text('2'), matching: find.byType(Transform))
              .first)
          .transform
          .storage[0];
      if (reduce) {
        expect(scale(), 1);
      } else {
        expect(scale(), isNot(1));
      }
      await tester.pump(const Duration(milliseconds: 1500));
      expect(scale(), 1);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (var beaten = 0; beaten < levels.length - 1; beaten += 4) {
        await open(tester,
            beaten: beaten, size: const Size(320, 568), textScale: scale);
        expect(tester.takeException(), isNull, reason: 'Today, $scale');
        await beat(tester);
        expect(tester.takeException(), isNull, reason: '$scale, $beaten');
        await tap(tester, find.text("Let's go"));
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
      }
    }
  });
}
