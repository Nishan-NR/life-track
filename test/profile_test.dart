import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/badges.dart';
import 'package:flutter_application_1/levels/level_progress.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/saved_levels.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/avatar.dart';
import 'package:flutter_application_1/screens/year_calendar.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const testLevels = [
  Level(id: 'a', name: 'Aaa', xp: 0, challenge: 'Do A',
      steps: [LevelStep('s1', 'One'), LevelStep('s2', 'Two')]),
  Level(id: 'b', name: 'Bbb', xp: 0, challenge: 'Do B'),
  Level(id: 'c', name: 'Ccc', xp: 0, challenge: 'Do C'),
  Level(id: 'd', name: 'Ddd', xp: 0, challenge: 'Do D'),
  Level(id: 'e', name: 'Eee', xp: 5000, challenge: 'Do E'),
];

void main() {
  final day = Day(2026, 12, 23);

  group('streaks', () {
    int longest(List<int> daysAgo, {int maxGap = 1}) => XpLedger(tasks: [
          for (final d in daysAgo) XpAward(day.addDays(-d), 0),
        ]).longestStreak(maxGap: maxGap);

    test('the longest streak is the most days in a row', () {
      expect(longest([]), 0);
      expect(longest([5]), 1);
      expect(longest([0, 0, 0]), 1, reason: 'one day counts once');
      expect(longest([9, 2, 8, 1, 7, 6]), 4, reason: 'in any order');
      expect(longest([for (var i = 0; i < 400; i++) i]), 400);
      expect(longest([0, 2, 4]), 1);
      expect(longest([0, 2, 4], maxGap: 2), 3);
    });

    test('it runs over a new year, a leap day and different sources', () {
      final l = XpLedger(
        tasks: [XpAward(Day(2027, 12, 31), 5), XpAward(Day(2028, 2, 28), 5)],
        doses: [XpAward(Day(2028, 1, 1), 5), XpAward(Day(2028, 2, 29), 5)],
        steps: [XpAward(Day(2028, 3, 1), 5)],
        bosses: [XpAward(Day(2028, 3, 2), 200)],
      );
      expect(l.longestStreak(maxGap: 1), 3);
      expect(l.streakOn(Day(2028, 3, 5)), 5, reason: 'the dashboard streak');
    });
  });

  test('XP by day adds everything up and agrees with the total', () {
    final l = XpLedger(
      tasks: [XpAward(day, 5), XpAward(day.addDays(-1), 10)],
      doses: [XpAward(day, 10)],
      steps: [XpAward(day, 40)],
      bosses: [XpAward(day.addDays(-1), 200)],
    );
    expect(l.xpByDay, {day: 55, day.addDays(-1): 210});
    expect(l.xpByDay.values.reduce((a, b) => a + b), l.total);
  });

  test('the calendar starts the day after the same date last year', () {
    for (final (today, start, days) in [
      (Day(2026, 12, 23), Day(2025, 12, 24), 365),
      (Day(2026, 12, 31), Day(2026, 1, 1), 365),
      (Day(2027, 1, 1), Day(2026, 1, 2), 365),
      (Day(2028, 2, 28), Day(2027, 3, 1), 365),
      (Day(2028, 2, 29), Day(2027, 3, 1), 366),
      (Day(2028, 3, 1), Day(2027, 3, 2), 366),
      (Day(2029, 2, 28), Day(2028, 2, 29), 366),
    ]) {
      expect(yearStart(today), start, reason: '$today');
      expect(start.daysUntil(today) + 1, days, reason: '$today');
    }
  });

  test('every pixel layer fits its 16 by 16 picture', () {
    for (final layer in avatarLayers) {
      expect(layer.length, lessThanOrEqualTo(16));
      for (final row in layer) {
        expect(row.length, anyOf(0, 16), reason: row);
      }
    }
  });

  group('with saved data', () {
    late FakeStore store;
    late DateTime now;

    setUp(() {
      store = FakeStore();
      now = DateTime(2026, 12, 23, 9);
    });

    ProviderContainer container([List<Level> levels = testLevels]) {
      final c = ProviderContainer(retry: (_, _) => null, overrides: [
        // These are about the XP that is switched off for now.
        xpOnProvider.overrideWithValue(true),
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
        levelListProvider.overrideWithValue(levels),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<Set<String>> earned([List<Level> levels = testLevels]) async {
      final facts = BadgeFacts(
        xp: await XpRepository(store).load(),
        saved: await SavedLevels.load(store),
        levels: levels,
      );
      return {
        for (final b in profileBadges)
          if (b.earned(facts)) b.name,
      };
    }

    Future<void> history(Iterable<Day> days, [int xp = 10]) =>
        store.write('xp_kept/medicine/x', {for (final d in days) '$d': xp});

    test('badges are earned, and undoing the tap takes them back', () async {
      expect(await earned(), isEmpty);
      final c = container();
      final tasks = c.read(tasksProvider.notifier);
      await tasks.add('T', day);
      final task = c.read(tasksProvider).requireValue.single;
      await tasks.setDone(task.id, done: true);
      expect(await earned(), {'First win'});
      await tasks.setDone(task.id, done: false);
      expect(await earned(), isEmpty);

      final levels = c.read(savedLevelsProvider.notifier);
      await levels.setStep('a', 's1', ticked: true);
      expect(await earned(), {'Curious mind'});
      await levels.setStep('a', 's2', ticked: true);
      expect(await earned(), {'Curious mind', 'All ticked'});
      await levels.setStep('a', 's2', ticked: false);
      expect(await earned(), {'Curious mind'});
      await levels.setStep('a', 's2', ticked: true);
      for (final id in ['a', 'b', 'c']) {
        await levels.beatBoss(id);
      }
      expect(await earned(), {'Curious mind', 'All ticked', 'Boss beater'});
      await levels.beatBoss('d');
      expect(await earned(), contains('High five'));
      await levels.undoBoss('d');
      expect(await earned(), isNot(contains('High five')));
    });

    test('badges stay when finished work is deleted or a level gets new steps',
        () async {
      final c = container();
      final tasks = c.read(tasksProvider.notifier);
      await tasks.add('T', day);
      final id = c.read(tasksProvider).requireValue.single.id;
      await tasks.setDone(id, done: true);
      await tasks.drop(id);
      final levels = c.read(savedLevelsProvider.notifier);
      await levels.setStep('a', 's1', ticked: true);
      await levels.setStep('a', 's2', ticked: true);
      const longer = [
        Level(id: 'a', name: 'Aaa', xp: 0, challenge: 'Do A', steps: [
          LevelStep('s1', 'One'),
          LevelStep('s2', 'Two'),
          LevelStep('s3', 'Three'),
        ]),
      ];
      expect(await earned(longer),
          {'First win', 'Curious mind', 'All ticked'});
    });

    test('past work counts, and old data is not changed by looking', () async {
      await history([for (var i = 20; i < 27; i++) day.addDays(-i)]);
      store.saved['levels'] = '{"version":1,"challenges":'
          '{"a":{"day":"2026-12-22","xp":200}},"steps":{"a":["s1","s2"]}}';
      final before = {...store.saved};
      expect(await earned(), {
        'Curious mind', 'All ticked', 'Boss beater', 'Warming up', 'Full week', //
      });
      expect(store.saved, before);
    });

    test('7 active days with a gap are not a full week', () async {
      await history([
        for (var i = 0; i < 8; i++)
          if (i != 3) day.addDays(-i),
      ]);
      expect(await earned(), {'Warming up'});
    });

    test('damaged badge data is never overwritten', () async {
      const broken = '{"version":1,"challenges":{},"steps":{},"checklists":4}';
      store.saved['levels'] = broken;
      await expectLater(
          container()
              .read(savedLevelsProvider.notifier)
              .setStep('a', 's1', ticked: true),
          throwsFormatException);
      expect(store.saved['levels'], broken);
    });

    Future<ProviderContainer> open(
      WidgetTester tester, {
      Size size = const Size(390, 2600),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final c = container();
      await tester.pumpWidget(
          UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Your profile'));
      await tester.pumpAndSettle();
      return c;
    }

    Finder cell(Day d) => find.byKey(ValueKey('year-$d'));

    testWidgets('an empty profile is friendly and complete', (tester) async {
      await open(tester);
      expect(find.text('Level 1'), findsOneWidget);
      expect(find.text('0 days'), findsOneWidget);
      expect(find.text('No XP on this day'), findsOneWidget);
      expect(find.text('0 of ${profileBadges.length}'), findsOneWidget);
      expect(find.text('Not yet'), findsNWidgets(profileBadges.length));
      for (final b in profileBadges) {
        expect(find.text(b.how), findsOneWidget);
      }
    });

    testWidgets('a full year opens at today, scrolls, and shows any day',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final start = yearStart(day);
      await history([for (var i = 0; i < 365; i++) start.addDays(i)], 45);
      final c = await open(tester);
      expect(find.text('16,425'), findsOneWidget);
      expect(find.text('365 days'), findsOneWidget);
      expect((await c.read(xpLedgerProvider.future)).total, 365 * 45);

      expect(cell(day).hitTestable(), findsOneWidget);
      expect(cell(start), findsNothing);
      expect(cell(day.addDays(1)), findsNothing);
      expect(find.text('Wednesday, December 23, 2026'), findsOneWidget);
      expect(find.text('45 XP'), findsOneWidget);
      expect(
          tester.getSemantics(cell(day)),
          isSemantics(
              label: 'Wednesday, December 23, 2026, 45 XP',
              isButton: true,
              isSelected: true,
              hasTapAction: true));

      await tester.drag(find.byType(YearCalendar), const Offset(3000, 0));
      await tester.pumpAndSettle();
      await tester.tap(cell(start));
      await tester.pumpAndSettle();
      expect(find.text('Wednesday, December 24, 2025'), findsOneWidget);
      expect(cell(start.addDays(-1)), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('XP and badges update when a task is undone', (tester) async {
      final c = await open(tester);
      final tasks = c.read(tasksProvider.notifier);
      await tasks.add('T', day, difficulty: Difficulty.hard);
      final id = c.read(tasksProvider).requireValue.single.id;
      await tasks.setDone(id, done: true);
      await tester.pumpAndSettle();
      expect(find.text('20 XP'), findsOneWidget);
      expect(find.text('1 day'), findsOneWidget);
      expect(find.text('Earned'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tasks.setDone(id, done: false);
      await tester.pumpAndSettle();
      expect(find.text('No XP on this day'), findsOneWidget);
      expect(find.text('Earned'), findsNothing);
    });

    testWidgets('unreadable data shows a message and is left alone',
        (tester) async {
      store.saved['levels'] = 'broken';
      await open(tester);
      expect(find.textContaining("saved XP couldn't be opened"), findsOneWidget);
      expect(store.saved['levels'], 'broken');
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      await history([for (var i = 0; i < 365; i++) day.addDays(-i)], 1250);
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, size: const Size(320, 5000), textScale: scale);
        expect(tester.takeException(), isNull, reason: '$scale');
      }
    });
  });
}
