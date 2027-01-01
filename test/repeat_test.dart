import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_book.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_application_1/today/today_plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 23);
  late FakeStore store;
  late DateTime now;

  void go(Day day, [int hour = 9, int minute = 0]) =>
      now = DateTime(day.year, day.month, day.day, hour, minute);

  setUp(() {
    store = FakeStore();
    go(day);
  });

  ProviderContainer container() {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<TaskBook> saved() => TaskRepository(store).load();
  Future<int> total() async => (await XpRepository(store).load()).total;

  group('rules', () {
    late ProviderContainer c;
    late TasksController tasks;

    setUp(() {
      c = container();
      tasks = c.read(tasksProvider.notifier);
    });

    /// Titles on each of [days] from [from], with - for none and ! for done.
    Future<String> plan([int days = 6, Day? from]) async {
      final book = await saved();
      return [
        for (var i = 0; i < days; i++)
          switch (book.plannedFor((from ?? day).addDays(i))) {
            [] => '-',
            final all => [for (final t in all) t.title + (t.isDone ? '!' : '')]
                .join('+'),
          },
      ].join(' ');
    }

    Future<Task> on(Day day) async => (await saved()).plannedFor(day).first;

    Future<void> add({int days = 5}) =>
        tasks.add('a', day, until: day.addDays(days - 1));

    test('every day, and the last day is included', () async {
      await add();
      expect(await plan(), 'a a a a a -');
      expect((await saved()).plannedFor(day.addDays(-1)), isEmpty);
      expect(await saved(), isEmpty, reason: 'only the rule is saved');
      await tasks.add('b', day, until: day);
      expect(await plan(2), 'a+b a');
    });

    test('over a year end, month ends and a leap day', () async {
      await tasks.add('a', Day(2027, 12, 30), until: Day(2028, 3, 1));
      final book = await saved();
      var days = 0;
      for (var d = Day(2027, 12, 1); d.isBefore(Day(2028, 4, 1)); d = d.addDays(1)) {
        days += book.plannedFor(d).length;
      }
      expect(days, 63);
      expect(book.plannedFor(Day(2028, 2, 29)), hasLength(1));
      expect(book.plannedFor(Day(2028, 1, 31)), hasLength(1));
      expect(book.plannedFor(Day(2028, 3, 2)), isEmpty);
    });

    test('each day is done by itself, for its XP once, with undo', () async {
      await add();
      final id = (await on(day)).id;
      expect((await tasks.setDone(id, done: true))!.xp, 10);
      expect(await tasks.setDone(id, done: true), isNull);
      expect(await plan(3), 'a! a a');
      await tasks.setDone(id, done: false);
      expect(await total(), 0);
      expect(await saved(), isEmpty, reason: 'back to just the rule');
      await tasks.setDone(id, done: true);
      expect(await total(), 10);

      go(day.addDays(1));
      final later = container();
      final next = (await on(day.addDays(1))).id;
      await later.read(tasksProvider.notifier).setDone(next, done: true);
      expect(await total(), 21, reason: '10, and 10 with 5% streak bonus');
      final book = await saved();
      expect(book.daysDone(book.repeats.single), 2);
    });

    test('counts towards the daily limit like other tasks', () async {
      for (var i = 0; i < 6; i++) {
        await tasks.add('$i', day, until: day.addDays(3), difficulty: Difficulty.hard);
      }
      for (final t in (await saved()).plannedFor(day)) {
        await tasks.setDone(t.id, done: true);
      }
      expect(await total(), 100);
    });

    test('a day left undone just passes, also after a long gap', () async {
      await tasks.add('a', day, until: day.addDays(400));
      await tasks.toggleHighlight((await on(day)).id);
      final book = await saved();
      expect(book.toMoveOrDrop(day.addDays(300)), isEmpty);
      expect(book.openOn(day.addDays(300)), hasLength(1));
      expect(book.openOn(day.addDays(401)), isEmpty);
    });

    test('only this day: rename, star, move and drop', () async {
      await add();
      await tasks.edit((await on(day)).id, title: 'x', day: day);
      expect(await plan(), 'x a a a a -');
      final second = await on(day.addDays(1));
      await tasks.edit(second.id, title: 'a', day: day.addDays(7));
      expect(await plan(9), 'x - a a a - - a -');
      final third = await on(day.addDays(2));
      await tasks.drop(third.id);
      expect(await plan(), 'x - - a a -');
      await tasks.restore(third);
      expect(await plan(), 'x - a a a -');

      final moved = (await on(day.addDays(7)));
      expect(moved.isRepeat, isFalse);
      expect((await saved()).toMoveOrDrop(day.addDays(8)), hasLength(1),
          reason: 'it is a to-do of its own now');
      await tasks.drop(moved.id);
      expect(await plan(9), 'x - a a a - - - -',
          reason: 'its old day does not come back');
      await tasks.restore(moved);
      expect(await plan(9), 'x - a a a - - a -');
      await tasks.edit(moved.id, title: 'a', day: day.addDays(1));
      expect(await plan(), 'x a a a a -');
      expect(await saved(), hasLength(1), reason: 'only x is different');
    });

    test('moving a day onto another keeps both', () async {
      await add();
      await tasks.edit((await on(day)).id, title: 'a', day: day.addDays(1));
      expect(await plan(3), '- a+a a');
    });

    test('dropping a done day keeps its XP, and undo does not double it',
        () async {
      await add();
      final id = (await on(day)).id;
      await tasks.setDone(id, done: true);
      final done = await on(day);
      await tasks.drop(id);
      expect(await plan(3), '- a a');
      expect(await total(), 10);
      await tasks.restore(done);
      expect(await plan(3), 'a! a a');
      expect(await total(), 10);
    });

    test('this and later days: earlier and finished days stay', () async {
      await add();
      await tasks.setDone((await on(day)).id, done: true);
      final done = {...store.saved};
      final third = (await on(day.addDays(2))).id;
      // Has a name of its own, and is changed as well.
      await tasks.edit((await on(day.addDays(3))).id,
          title: 'own', day: day.addDays(3));
      await tasks.editLater(third,
          title: 'b', difficulty: Difficulty.hard, until: day.addDays(5));
      expect(await plan(7), 'a! a b b b b -');
      expect((await on(day.addDays(3))).difficulty, Difficulty.hard);
      expect(await total(), 10);
      expect(done['tasks'], contains('"award"'));

      // From the first day, which is done.
      await tasks.editLater((await on(day)).id,
          title: 'c', difficulty: Difficulty.easy, until: day.addDays(1));
      expect(await plan(4), 'a! c - -');
      await tasks.setDone((await on(day)).id, done: false);
      expect(await total(), 0);
    });

    test('stopping keeps finished days, and can be undone', () async {
      await add();
      await tasks.toggleHighlight((await on(day.addDays(3))).id);
      await tasks.setDone((await on(day)).id, done: true);
      await tasks.edit((await on(day.addDays(4))).id,
          title: 'moved', day: day.addDays(5));
      final before = (await saved()).plannedFor(day.addDays(3)).single;
      final stopped = await tasks.stopRepeat((await on(day)).id);
      expect(await plan(), 'a! - - - - moved');
      expect(await total(), 10);
      await tasks.undoStop(stopped!);
      expect(await plan(), 'a! a a a - moved');
      expect((await on(day.addDays(3))).highlighted, before.highlighted);

      await tasks.stopRepeat((await on(day.addDays(2))).id);
      expect(await plan(), 'a! a - - - moved');
    });

    test('stopping from the first day removes it completely', () async {
      await add();
      await tasks.stopRepeat((await on(day)).id);
      expect((await saved()).repeats, isEmpty);
    });

    test('a task can start to repeat, and keeps its star', () async {
      await tasks.add('a', day);
      final id = (await on(day)).id;
      await tasks.toggleHighlight(id);
      await tasks.repeat(id,
          title: 'b',
          difficulty: Difficulty.easy,
          from: day,
          until: day.addDays(1));
      expect(await plan(3), 'b b -');
      expect((await saved()).focusOn(day), hasLength(1));
      expect((await saved()).focusOn(day.addDays(1)), isEmpty);
    });

    test('stars count with the others, up to three a day', () async {
      for (final t in ['a', 'b', 'c', 'd']) {
        await tasks.add(t, day, until: day.addDays(1));
      }
      for (final t in (await saved()).plannedFor(day)) {
        await tasks.toggleHighlight(t.id);
      }
      expect((await saved()).focusOn(day), hasLength(3));
      expect((await saved()).focusOn(day.addDays(1)), isEmpty);
    });

    test('quick taps on different days are all kept', () async {
      await add();
      final ids = [
        for (var i = 0; i < 5; i++) (await on(day.addDays(i))).id,
      ];
      await Future.wait([for (final id in ids) tasks.setDone(id, done: true)]);
      expect(await plan(), 'a! a! a! a! a! -');
      expect(await saved(), hasLength(5));
    });
  });

  test('existing tasks load and save unchanged', () async {
    const old = '{"version":1,"items":[{"id":"1-2","title":"Old",'
        '"day":"2026-12-20"},{"id":"3","title":"Done","day":"2026-12-22",'
        '"highlighted":true,"difficulty":"hard","doneOn":"2026-12-22",'
        '"award":{"day":"2026-12-22","xp":20}}]}';
    store.saved['tasks'] = old;
    final c = container();
    expect(await c.read(tasksProvider.future), hasLength(2));
    await c.read(tasksProvider.notifier).toggleHighlight('1-2');
    await c.read(tasksProvider.notifier).toggleHighlight('1-2');
    expect(store.saved['tasks'], old);
  });

  test('damaged repeats are never overwritten', () async {
    for (final repeats in [
      '{}',
      '[{"id":"a"}]',
      '[{"id":"a","until":"2026-12-40","versions":[]}]',
      '[{"id":"a","until":"2026-12-30","versions":[]}]',
      '[{"id":"a","until":"2026-12-30","versions":'
          '[{"from":"2026-12-30","title":"x"},{"from":"2026-12-01","title":"y"}]}]',
    ]) {
      final text = '{"version":2,"items":[],"repeats":$repeats}';
      store.saved['tasks'] = text;
      final c = container();
      await expectLater(c.read(tasksProvider.notifier).add('b', day),
          throwsFormatException,
          reason: repeats);
      expect(store.saved['tasks'], text);
    }
  });

  group('screens', () {
    Future<ProviderContainer> open(
      WidgetTester tester, {
      Size size = const Size(377, 2600),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final c = container();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
          UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final dates = find.byTooltip('Choose a date or repeat');

    testWidgets('one day is still two taps, as before', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'Dentist');
      await tap(tester, dates);
      await tap(tester, find.text('28'));
      await tap(tester, find.text('OK'));
      await tap(tester, find.byTooltip('Add to-do'));
      expect((await saved()).single.day, Day(2026, 12, 28));
      expect((await saved()).repeats, isEmpty);
    });

    testWidgets('adds one until a day in the next month', (tester) async {
      await open(tester);
      await tap(tester, dates);
      await tap(tester, find.text('Every day until…'));
      expect(find.text('Until: pick a day'), findsOneWidget);
      expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'OK'))
              .enabled,
          isFalse);
      await tap(tester, find.byTooltip('Next month'));
      await tap(tester, find.text('30'));
      expect(find.text('39 days'), findsOneWidget);
      // A later first day.
      await tap(tester, find.text('From: Today'));
      await tap(tester, find.text('24'));
      expect(find.text('38 days'), findsOneWidget);
      await tap(tester, find.text('From: Tomorrow'));
      await tap(tester, find.text('23'));
      await tap(tester, find.text('OK'));
      expect(find.textContaining('For Today, then every day until'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Read');
      await tap(tester, find.byTooltip('Add to-do'));
      final book = await saved();
      expect((book.repeats.single.start, book.repeats.single.until),
          (day, Day(2027, 1, 30)));
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Every day'), findsOneWidget);
      expect(find.byTooltip('1 left today'), findsOneWidget);
    });

    testWidgets('done today, back tomorrow, and nothing to move or drop',
        (tester) async {
      await container()
          .read(tasksProvider.notifier)
          .add('Read', day, until: day.addDays(30));
      go(day, 23, 59);
      final c = await open(tester);
      await tap(tester, find.text('Read'));
      expect(find.text('Done!'), findsOneWidget);
      expect(c.read(todayPlanProvider).left, 0);
      now = now.add(const Duration(minutes: 2));
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(c.read(todayPlanProvider).left, 1);
      expect(find.text('Read'), findsOneWidget);

      go(day.addDays(12), 8);
      await open(tester);
      expect(find.text('Move or drop?'), findsNothing);
      expect(find.text('Read'), findsOneWidget);
      await tap(tester, find.byTooltip('Edit to-do'));
      expect(find.textContaining('Done on 1 day.'), findsOneWidget);
      expect(
          find.textContaining(RegExp('missed|late|overdue', caseSensitive: false))
              .evaluate()
              .where((e) => !(e.widget as Text).data!.contains('later days')),
          isEmpty);
    });

    testWidgets('edit and drop ask for this day or later days', (tester) async {
      await container()
          .read(tasksProvider.notifier)
          .add('Read', day, until: day.addDays(5));
      await open(tester);
      final edit = find.byTooltip('Edit to-do');
      final title = find.widgetWithText(TextField, 'To-do');
      await tap(tester, edit);
      await tester.enterText(title, 'Read more');
      await tap(tester, find.text('Save'));
      expect(find.text('Read more'), findsOneWidget);
      expect((await saved()).plannedFor(day.addDays(1)).single.title, 'Read');

      await tap(tester, edit);
      await tap(tester, find.text('This and later days'));
      await tester.enterText(title, 'Write');
      await tap(tester, find.textContaining('Until Mon, Dec 28'));
      await tap(tester, find.text('26'));
      await tap(tester, find.text('OK'));
      await tap(tester, find.text('Save'));
      expect(find.text('Write'), findsOneWidget);
      final book = await saved();
      expect(book.plannedFor(Day(2026, 12, 26)).single.title, 'Write');
      expect(book.plannedFor(Day(2026, 12, 27)), isEmpty);

      await tap(tester, edit);
      await tap(tester, find.text('Drop this day'));
      expect(find.text('Write'), findsNothing);
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect(find.text('Write'), findsOneWidget);
      await tap(tester, edit);
      await tap(tester, find.text('This and later days'));
      await tap(tester, find.text('Stop from this day'));
      expect((await saved()).repeats, isEmpty);
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect((await saved()).plannedFor(day.addDays(3)), hasLength(1));
    });

    testWidgets('a normal task can start to repeat', (tester) async {
      await container().read(tasksProvider.notifier).add('Read', day);
      await open(tester);
      await tap(tester, find.byTooltip('Edit to-do'));
      await tap(tester, find.widgetWithText(OutlinedButton, 'Today'));
      await tap(tester, find.text('Every day until…'));
      await tap(tester, find.text('31'));
      await tap(tester, find.text('OK'));
      await tap(tester, find.text('Save'));
      expect((await saved()).plannedFor(Day(2026, 12, 31)), hasLength(1));
      expect(await saved(), isEmpty);
    });

    testWidgets('the calendar shows it on each day', (tester) async {
      await container()
          .read(tasksProvider.notifier)
          .add('Read', day, until: day.addDays(3));
      await open(tester);
      await tap(
          tester,
          find.descendant(
              of: find.byType(NavigationBar), matching: find.text('Calendar')));
      await tap(tester, find.text('Month'));
      Finder dot(int d) => find.byKey(ValueKey('dot-2026-12-$d'));
      expect(dot(23), findsOneWidget);
      expect(dot(26), findsOneWidget);
      expect(dot(27), findsNothing);
      await tap(tester, find.text('25'));
      expect(find.text('Read').hitTestable(), findsOneWidget);
      expect(find.text('Every day').hitTestable(), findsOneWidget);
      // A new one starts on the chosen day.
      await tester.enterText(find.byType(TextField).hitTestable(), 'New');
      expect(find.widgetWithText(ActionChip, 'Fri, Dec 25'), findsOneWidget);
      await tap(tester, find.text('Every day until…').hitTestable());
      await tap(tester, find.text('27').hitTestable().last);
      await tap(tester, find.text('OK'));
      await tap(tester, find.byTooltip('Add to-do').hitTestable());
      expect((await saved()).repeats.last.start, Day(2026, 12, 25));
      expect((await saved()).plannedFor(Day(2026, 12, 27)), hasLength(1));
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      await container()
          .read(tasksProvider.notifier)
          .add('Read a chapter of the book', day, until: day.addDays(300));
      for (final scale in [1.0, 1.5, 2.0]) {
        await open(tester, size: const Size(320, 3000), textScale: scale);
        expect(tester.takeException(), isNull, reason: 'Today $scale');
        await tap(tester, find.byTooltip('Edit to-do'));
        await tap(tester, find.text('This and later days'));
        expect(tester.takeException(), isNull, reason: 'edit $scale');
        await tap(tester, find.text('Cancel'));
        await open(tester, size: const Size(320, 568), textScale: scale);
        await tap(tester, dates);
        await tap(tester, find.text('Every day until…'));
        expect(tester.takeException(), isNull, reason: 'dates $scale');
        await tap(tester, find.text('Cancel'));
      }
    });
  });

  test('days do not depend on the time zone', () {
    final kathmandu = NamedZone('Asia/Kathmandu');
    final instant = kathmandu.instant(day, const ClockTime(0, 5));
    expect(Day.of(kathmandu.wall(instant)), day);
    expect(Day.of(NamedZone('America/New_York').wall(instant)), day.addDays(-1));
  });
}
