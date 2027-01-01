import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/day_grid.dart';
import 'package:flutter_application_1/screens/year_grid.dart';
import 'package:flutter_application_1/tasks/task_book.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final today = Day(2026, 7, 15);
  late FakeStore store;

  setUp(() => store = FakeStore());

  Future<void> done(Map<Day, int> counts) async {
    for (final MapEntry(key: day, value: count) in counts.entries) {
      for (var i = 0; i < count; i++) {
        await store
            .write('xp_kept/task/$day-$i', {'day': '$day', 'xp': 10});
      }
    }
  }

  Future<TaskBook> saved() => TaskRepository(store).load();

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) => tap(
      tester,
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text(name)));

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 1600),
    double textScale = 1,
    bool year = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => DateTime(2026, 7, 15, 9)),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
    await tab(tester, 'Calendar');
    if (year) await tap(tester, find.text('Year'));
  }

  Finder cell(Day d) => find.byKey(ValueKey('grid-$d'));
  DaySquare square(WidgetTester tester, Day d) => tester.widget(
      find.descendant(of: cell(d), matching: find.byType(DaySquare)));

  testWidgets('the month is always what the Calendar opens with',
      (tester) async {
    await open(tester, year: false);
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    expect(find.byType(ActivityCalendar), findsNothing);
    await tap(tester, find.text('Year'));
    expect(find.byType(ActivityCalendar), findsOneWidget);
    await tab(tester, 'Today');
    await tab(tester, 'Calendar');
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    expect(find.byType(ActivityCalendar), findsNothing);
  });

  testWidgets('the year is one grid that opens at today and scrolls sideways',
      (tester) async {
    final busy = today.addDays(-3);
    await done({busy: 8, today.addDays(-2): 1, today: 2});
    await open(tester, size: const Size(377, 1600));
    expect(find.byType(DayGrid), findsOneWidget);
    expect(cell(today).hitTestable(), findsOneWidget);
    expect(square(tester, busy).color, livedColor(8));
    expect(square(tester, busy).glow,
        greaterThan(square(tester, today.addDays(-2)).glow));
    expect(square(tester, today.addDays(-9)).glow, 0);
    expect(square(tester, today.addDays(1)).color, aheadColor);
    expect(find.descendant(of: cell(busy), matching: find.text('8')),
        findsOneWidget);
    expect(find.text('2 to-dos'), findsOneWidget);

    // Every week is in one row: the same weekday is always at one height.
    expect(tester.getTopLeft(cell(today)).dy,
        tester.getTopLeft(cell(today.addDays(-7))).dy);
    expect(tester.getTopLeft(cell(today)).dx,
        greaterThan(tester.getTopLeft(cell(today.addDays(-7))).dx));

    await tester.drag(find.byType(DayGrid), const Offset(3000, 0));
    await tester.pumpAndSettle();
    expect(cell(Day(2025, 7, 16)).hitTestable(), findsOneWidget);
    await tester.drag(find.byType(DayGrid), const Offset(-6000, 0));
    await tester.pumpAndSettle();
    expect(cell(Day(2027, 12, 31)).hitTestable(), findsOneWidget);
  });

  testWidgets('the profile has the same calendar, up to today',
      (tester) async {
    await done({today: 2});
    await open(tester, size: const Size(390, 3000));
    await tab(tester, 'Today');
    await tap(tester, find.byTooltip('Your profile'));
    expect(find.byType(ActivityCalendar), findsOneWidget);
    expect(cell(today).hitTestable(), findsOneWidget);
    expect(cell(today.addDays(1)), findsNothing);
    expect(find.text('2 to-dos'), findsOneWidget);
    await tap(tester, cell(today.addDays(-1)));
    expect(find.text('Nothing recorded on this day'), findsOneWidget);
  });

  testWidgets('a past day shows what was done, and a day ahead can be planned',
      (tester) async {
    await done({today.addDays(-3): 1});
    await open(tester);
    await tap(tester, cell(today.addDays(-3)));
    expect(find.text('1 to-do'), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsNothing);
    await tap(tester, find.byTooltip('Day before'));
    expect(find.text('Nothing recorded on this day'), findsOneWidget);

    await tap(tester, cell(Day(2026, 7, 20)));
    expect(find.text('Monday, July 20, 2026'), findsOneWidget);
    await tester.enterText(find.byType(TextField).hitTestable(), 'Exam');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Exam'), findsOneWidget);
    await tap(tester, find.text('Month'));
    expect(find.byKey(const ValueKey('dot-2026-07-20')), findsOneWidget);
    expect(find.byKey(const ValueKey('done-2026-07-12')), findsOneWidget);
    await tap(tester, find.text('12'));
    expect(find.text('1 to-do'), findsOneWidget);

    // A day that is out of sight comes into sight.
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('31'));
    await tap(tester, find.text('Year'));
    expect(cell(Day(2026, 10, 31)).hitTestable(), findsOneWidget);
    await tap(tester, find.byTooltip('Day after'));
    expect(cell(Day(2026, 11, 1)).hitTestable(), findsOneWidget);
    for (var i = 0; i < 15; i++) {
      await tap(tester, find.byTooltip('Day after'));
    }
    expect(cell(Day(2026, 11, 16)).hitTestable(), findsOneWidget);
  });

  testWidgets('a to-do gets its dates in the month', (tester) async {
    await open(tester, year: false);
    Finder chip(String text) => find
        .descendant(of: find.byType(Wrap), matching: find.text(text))
        .hitTestable();
    final field = find.byType(TextField).hitTestable();
    await tap(tester, find.text('20')); // the tapped day is filled in
    expect(chip('Mon, Jul 20'), findsOneWidget);
    await tester.enterText(field, 'Stretch');
    await tap(tester, chip('Every day until…'));
    expect(find.text('Last day, which is included'), findsOneWidget);
    await tap(tester, find.text('24').hitTestable().last);
    await tap(tester, find.text('OK'));
    expect(chip('From Mon, Jul 20'), findsOneWidget);
    expect(chip('Every day until Fri, Jul 24'), findsOneWidget);
    // Another first day.
    await tap(tester, chip('From Mon, Jul 20'));
    await tap(tester, find.text('22').hitTestable().last);
    await tap(tester, find.text('OK'));
    await tap(tester, find.byTooltip('Add to-do').hitTestable());
    final rule = (await saved()).repeats.single;
    expect((rule.start, rule.until), (Day(2026, 7, 22), Day(2026, 7, 24)));
    for (final (d, there) in [(21, false), (22, true), (24, true), (25, false)]) {
      expect(find.byKey(ValueKey('dot-2026-07-$d')),
          there ? findsOneWidget : findsNothing);
    }

    // Back to one day, and then another day.
    await tester.enterText(field, 'Dentist');
    await tap(tester, chip('Every day until…'));
    await tap(tester, find.text('23').hitTestable().last);
    await tap(tester, find.text('OK'));
    await tap(tester, find.byTooltip('Only one day'));
    await tap(tester, chip('Mon, Jul 20'));
    await tap(tester, find.text('28').hitTestable().last);
    await tap(tester, find.text('OK'));
    await tap(tester, find.byTooltip('Add to-do').hitTestable());
    expect((await saved()).single.day, Day(2026, 7, 28));

    // Editing it changes its date.
    await tap(tester, find.text('28'));
    await tap(tester, find.byTooltip('Edit to-do').hitTestable());
    await tap(tester, find.widgetWithText(OutlinedButton, 'Tue, Jul 28'));
    await tap(tester, find.text('30').hitTestable().last);
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Save'));
    expect((await saved()).single.day, Day(2026, 7, 30));
  });

  testWidgets('goes back to the first day with something done',
      (tester) async {
    await done({Day(2024, 2, 29): 1});
    await open(tester);
    await tester.drag(find.byType(DayGrid), const Offset(9000, 0));
    await tester.pumpAndSettle();
    expect(cell(Day(2024, 2, 29)), findsOneWidget);
    expect(cell(Day(2024, 2, 28)), findsNothing);
  });

  testWidgets('unreadable progress is said, and the calendar still shows',
      (tester) async {
    store.saved['levels'] = 'broken';
    await open(tester);
    expect(find.textContaining("can't glow"), findsOneWidget);
    expect(cell(today), findsOneWidget);
    expect(find.text('Nothing recorded on this day'), findsNothing);
    expect(store.saved['levels'], 'broken');
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    await done({for (var i = 0; i < 20; i++) today.addDays(-i): i});
    for (final scale in [1.0, 2.0]) {
      for (final year in [false, true]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester,
            size: const Size(320, 2400), textScale: scale, year: year);
        expect(tester.takeException(), isNull, reason: '$year at $scale');
        await tap(tester, find.text('Every day until…').hitTestable());
        await tap(tester, find.text('OK'));
        expect(tester.takeException(), isNull, reason: 'dates at $scale');
      }
    }
  });
}
