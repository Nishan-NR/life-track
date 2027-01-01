import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/quests/quests.dart';
import 'package:flutter_application_1/screens/quests.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 31);
  late FakeStore store;
  late DateTime now;

  setUp(() {
    store = FakeStore();
    now = DateTime(2026, 12, 31, 9);
  });

  ProviderContainer container() {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      // These are about the XP that is switched off for now.
      xpOnProvider.overrideWithValue(true),
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<QuestData> saved() => QuestRepository(store).load();
  Future<int> total() async => (await XpRepository(store).load()).total;

  group('rules', () {
    late QuestsController quests;
    late ProviderContainer c;
    setUp(() {
      c = container();
      quests = c.read(questsProvider.notifier);
    });

    test('5 XP each, once, with undo in any order', () async {
      for (final q in firstQuests) {
        expect((await quests.setDone(q.id, done: true))!.xp, 5);
        expect(await quests.setDone(q.id, done: true), isNull);
      }
      expect(await total(), 15);
      for (final id in ['walk', 'tidy', 'water']) {
        await quests.setDone(id, done: false);
      }
      expect(await total(), 0);
      expect(store.saved.keys.where((k) => k.startsWith('quests')), isEmpty);
    });

    test('share the daily limit with to-dos, in both directions', () async {
      final tasks = c.read(tasksProvider.notifier);
      Future<int> job() async {
        await tasks.add('t', day, difficulty: Difficulty.hard);
        final t = (await TaskRepository(store).load()).last;
        return (await tasks.setDone(t.id, done: true))!.xp;
      }

      await quests.setDone('water', done: true);
      expect([for (var i = 0; i < 5; i++) await job()], [20, 20, 20, 20, 15]);
      expect((await quests.setDone('walk', done: true))!.xp, 0);
      expect(await total(), 100);
    });

    test('each local day starts fresh, and undo works after midnight',
        () async {
      now = DateTime(2026, 12, 31, 23, 59);
      c.invalidate(todayProvider);
      await quests.setDone('water', done: true);
      now = DateTime(2027, 1, 1, 0, 1);
      final next = container();
      final later = next.read(questsProvider.notifier);
      final data = await next.read(questsProvider.future);
      expect(data.isDone(firstQuests.first, Day(2027, 1, 1)), isFalse);
      expect(data.isDone(firstQuests.first, day), isTrue);
      await later.setDone('water', done: true);
      expect(await total(), 10, reason: 'no streak bonus');
      await later.setDone('water', done: false, day: day);
      expect(await total(), 5);
    });

    test('count as activity but not as missions', () async {
      for (final q in firstQuests) {
        await quests.setDone(q.id, done: true);
      }
      final ledger = await XpRepository(store).load();
      expect(ledger.streakOn(day), 1);
      expect(ledger.days?.isMissionDay(day) ?? false, isFalse);
    });

    test('can be changed, up to 3, and replacing one gives no more XP',
        () async {
      await quests.add('four');
      expect((await saved()).quests, hasLength(3));
      for (final q in firstQuests) {
        await quests.setDone(q.id, done: true);
      }
      await quests.remove('walk');
      expect(await total(), 15, reason: 'XP is kept');
      await quests.add('  Stretch ');
      final stretch = (await saved()).quests.last;
      expect(stretch.name, 'Stretch');
      expect((await quests.setDone(stretch.id, done: true))!.xp, 0);
      await quests.rename(stretch.id, 'Read');
      expect([for (final q in (await saved()).quests) q.name],
          ['Drink water', 'Tidy up for 10 minutes', 'Read']);
      await quests.restore(firstQuests[1], 1);
      expect((await saved()).quests, hasLength(3), reason: 'no room');
      await quests.remove(stretch.id);
      await quests.restore(firstQuests[1], 1);
      expect((await saved()).quests[1].id, 'walk');
      await quests.setOn(false);
      expect((await saved()).isOn, isFalse);
    });

    test('unreadable quests are never overwritten, and tasks still work',
        () async {
      store.saved['quests'] = '{"version":9}';
      final c = container();
      final quests = c.read(questsProvider.notifier);
      await expectLater(quests.add('x'), throwsFormatException);
      await expectLater(
          quests.setDone('water', done: true), throwsFormatException);
      final tasks = c.read(tasksProvider.notifier);
      await tasks.add('t', day);
      final t = (await TaskRepository(store).load()).single;
      expect((await tasks.setDone(t.id, done: true))!.xp, 10);
      expect(store.saved['quests'], '{"version":9}');
      expect(store.saved.keys, isNot(contains('quests_done/$day')));
    });
  });

  group('screens', () {
    Future<void> open(WidgetTester tester,
        {double width = 390, double textScale = 1}) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container(), child: const LifeTrackApp()));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
    }

    Finder on(String text) => find.descendant(
        of: find.byType(DailyQuests), matching: find.text(text));

    testWidgets('one tap does it, Undo takes it back, the bell ignores them',
        (tester) async {
      await open(tester);
      expect(find.byTooltip('Nothing left today'), findsOneWidget);
      await tap(tester, on('Drink water'));
      expect(await total(), 5);
      expect(find.byTooltip('Nothing left today'), findsOneWidget);
      await tap(tester, on('Undo'));
      expect(await total(), 0);
      await tap(tester, on('Drink water'));
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect(await total(), 0);
    });

    testWidgets('can be edited and switched off and on', (tester) async {
      await open(tester);
      await tap(tester, find.byTooltip('Edit daily quests'));
      await tap(tester, find.byTooltip('Remove Drink water'));
      await tap(tester, find.text('Add a quest'));
      await tester.enterText(find.byType(TextField).last, 'Water the plants');
      await tap(tester, find.text('Save'));
      await tap(tester, find.byTooltip('Change Walk 5,000 steps'));
      await tester.enterText(find.byType(TextField).last, 'Walk outside');
      await tap(tester, find.text('Save'));
      expect([for (final q in (await saved()).quests) q.name],
          ['Walk outside', 'Tidy up for 10 minutes', 'Water the plants']);
      await tap(tester, find.byType(Switch));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(on('Walk outside'), findsNothing);
      await tap(tester, on('Turn on daily quests'));
      await tap(tester, find.byType(Switch));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(on('Walk outside'), findsOneWidget);
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      await open(tester, width: 320);
      await tap(tester, on('Drink water'));
      for (final scale in [1.0, 1.5, 2.0]) {
        await open(tester, width: 320, textScale: scale);
        expect(tester.takeException(), isNull, reason: '$scale');
        await tap(tester, find.byTooltip('Edit daily quests'));
        expect(tester.takeException(), isNull, reason: 'edit, $scale');
        await tap(tester, find.byTooltip('Change Drink water'));
        expect(tester.takeException(), isNull, reason: 'dialog, $scale');
      }
    });
  });
}
