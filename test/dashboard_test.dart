import 'dart:async';

import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/nepali_date.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/reminders/reminder_platform.dart';
import 'package:flutter_application_1/screens/dashboard_cards.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/today/today_plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), nine = ClockTime(21, 0);

void main() {
  test('Nepali dates match published calendars', () {
    // New years from news reports, and holidays and month starts from
    // hamropatro.com, merokalam.com and vedicmarga.com, read 2026-12-23.
    for (final (day, label) in [
      (Day(2025, 4, 14), '1 Baisakh 2082 BS'), // new year
      (Day(2026, 4, 13), '30 Chaitra 2082 BS'),
      (Day(2026, 4, 14), '1 Baisakh 2083 BS'), // new year
      (Day(2026, 5, 14), '31 Baisakh 2083 BS'),
      (Day(2026, 5, 15), '1 Jestha 2083 BS'),
      (Day(2026, 6, 20), '6 Asar 2083 BS'),
      (Day(2026, 9, 14), '29 Bhadra 2083 BS'),
      (Day(2026, 9, 19), '3 Ashwin 2083 BS'),
      (Day(2026, 12, 4), '18 Mangsir 2083 BS'),
      (Day(2026, 12, 16), '1 Poush 2083 BS'),
      (Day(2026, 12, 23), '8 Poush 2083 BS'),
      (Day(2026, 12, 31), '16 Poush 2083 BS'),
      (Day(2027, 1, 14), '30 Poush 2083 BS'),
      (Day(2027, 2, 11), '28 Magh 2083 BS'),
      (Day(2027, 3, 8), '24 Falgun 2083 BS'),
      (Day(2027, 3, 15), '1 Chaitra 2083 BS'),
      (Day(2027, 4, 13), '30 Chaitra 2083 BS'),
    ]) {
      expect(nepaliDateLabel(day), label, reason: '$day');
    }
  });

  group('screens', () {
    final day = Day(2026, 12, 23);
    final zone = NamedZone('Asia/Kathmandu');
    late DateTime wall;
    late FakeStore store;
    late FakePhone phone;

    setUp(() {
      wall = DateTime(2026, 12, 23, 8, 5);
      store = FakeStore();
      phone = FakePhone();
    });

    Future<ProviderContainer> open(
      WidgetTester tester, {
      Size size = const Size(390, 2600), // tall, so that everything is built
      double textScale = 1,
      bool reduceMotion = false,
    }) async {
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
        clockProvider.overrideWithValue(
            () => zone.instant(Day.of(wall), ClockTime(wall.hour, wall.minute))),
        todayProvider.overrideWith(() => _Today(() => wall)),
        zoneProvider.overrideWithValue(zone),
        reminderPlatformProvider.overrideWithValue(phone),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(
          UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> saveMedicine({Set<int>? weekdays, List<ClockTime>? times}) =>
        MedicineRepository(store).saveMedicines([
          Medicine(id: 'm', plans: [
            MedicinePlan(
              from: day.addDays(-1).at(const ClockTime(22, 0)),
              details: MedicineDetails(
                name: 'Sample',
                times: times ?? const [eight, nine],
                weekdays: [...?weekdays, if (weekdays == null) ...[1, 2, 3, 4, 5, 6, 7]],
              ),
            ),
          ]),
        ]);

    Future<void> saveTasks() => TaskRepository(store).save([
          Task(id: 'a', title: 'Plain', day: day),
          Task(id: 'b', title: 'Star', day: day, highlighted: true),
          Task(id: 'c', title: 'Tomorrow', day: day.addDays(1)),
          Task(id: 'd', title: 'Earlier', day: day.addDays(-1)),
        ]);

    Future<Map<DoseKey, DoseRecord>> records() async =>
        (await MedicineRepository(store).load()).records;

    double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

    testWidgets('shows both dates, and they change at midnight', (tester) async {
      wall = DateTime(2026, 4, 13, 23, 59);
      await open(tester);
      expect(find.text('Monday, April 13, 2026'), findsOneWidget);
      expect(find.text('30 Chaitra 2082 BS'), findsOneWidget);
      wall = DateTime(2026, 4, 14, 0, 0, 1);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Tuesday, April 14, 2026'), findsOneWidget);
      expect(find.text('1 Baisakh 2083 BS'), findsOneWidget);
    });

    testWidgets('the bell counts what is left, and lists it in time order',
        (tester) async {
      await saveTasks();
      await saveMedicine();
      final c = await open(tester);
      expect(c.read(todayPlanProvider).left, 4, reason: '2 doses and 2 tasks');
      await tester.tap(find.byTooltip('4 left today'));
      await tester.pumpAndSettle();
      final list = find.byType(TodayListScreen);
      Finder on(String text) =>
          find.descendant(of: list, matching: find.textContaining(text));
      expect(top(tester, on('8:00 AM')), lessThan(top(tester, on('9:00 PM'))));
      expect(top(tester, on('9:00 PM')), lessThan(top(tester, on('Star'))));
      expect(top(tester, on('Star')), lessThan(top(tester, on('Plain'))));
      expect(on('Tomorrow'), findsNothing);
      expect(on('Earlier'), findsNothing);

      await tester.tap(on('Star'));
      await tester.pumpAndSettle();
      expect(on('3 left today'), findsOneWidget);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await tester.pumpAndSettle();
      expect(on('4 left today'), findsOneWidget);
    });

    testWidgets('medicine shows only on days with a dose', (tester) async {
      await saveMedicine(weekdays: {4}); // Thursdays, and this is a Wednesday
      await open(tester);
      expect(find.textContaining('Sample'), findsNothing);
      expect(find.byTooltip('Nothing left today'), findsOneWidget);
      wall = DateTime(2026, 12, 24, 8, 5);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sample'), findsNWidgets(2));
    });

    testWidgets('quick taps record one dose, and keep the first time',
        (tester) async {
      await saveMedicine(times: [eight]);
      final c = await open(tester);
      final card = find.textContaining('Sample');
      await tester.tap(card);
      await tester.tap(card);
      wall = DateTime(2026, 12, 23, 8, 20);
      await tester.tap(find.text('Taken'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Taken at 8:05 AM'), findsOneWidget);
      expect(await records(), hasLength(1));

      // Even a late tap from a screen that is out of date changes nothing.
      final key = (await records()).keys.single;
      final before = {...store.saved};
      final controller = c.read(medicineProvider.notifier);
      expect(
          await controller.answer(key, DoseAnswer.taken, onlyIfOpen: true),
          isNull);
      await controller.answer(key, DoseAnswer.skipped, onlyIfOpen: true);
      await controller.snooze(key);
      expect(store.saved, before);

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(store.saved, before, reason: 'a finished card cannot be tapped');
      await tester.tap(find.widgetWithText(TextButton, 'Undo').first);
      await tester.pumpAndSettle();
      expect(await records(), isEmpty);
      expect(find.text('Due now'), findsOneWidget);
    });

    testWidgets('a second tap on the same spot does not tick the next task',
        (tester) async {
      for (final reduce in [false, true]) {
        await TaskRepository(store).save([
          for (final id in ['1', '2', '3'])
            Task(id: id, title: 'Job $id', day: day),
        ]);
        await tester.pumpWidget(const SizedBox());
        await open(tester, reduceMotion: reduce);
        final spot = tester.getCenter(find.text('Job 1'));
        await tester.tapAt(spot);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(spot);
        await tester.pumpAndSettle();
        final done = [
          for (final t in await TaskRepository(store).load())
            if (t.isDone) t.id,
        ];
        expect(done, ['1'], reason: 'reduced motion: $reduce');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        await tester.tapAt(spot);
        await tester.pumpAndSettle();
        expect((await TaskRepository(store).load()).where((t) => t.isDone),
            hasLength(2));
        await tester.pump(const Duration(seconds: 1));
      }
    });

    testWidgets('Skip and Snooze can be undone', (tester) async {
      await saveMedicine(times: [eight]);
      await open(tester);
      for (final (button, status) in [
        ('Skip', 'Skipped at 8:05 AM'),
        ('Snooze', 'Snoozed until 8:15 AM'),
      ]) {
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
        expect(find.text(status), findsOneWidget);
        await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
        await tester.pumpAndSettle();
        expect(await records(), isEmpty, reason: button);
      }
    });

    testWidgets('a dose for later is only recorded with its button',
        (tester) async {
      await saveMedicine(times: [nine]);
      await open(tester);
      await tester.tap(find.textContaining('Sample'));
      await tester.pumpAndSettle();
      expect(await records(), isEmpty);
      await tester.tap(find.text('Taken'));
      await tester.pumpAndSettle();
      expect(await records(), hasLength(1));
    });

    testWidgets('one mission is marked as next', (tester) async {
      await saveTasks();
      await saveMedicine(times: [eight]);
      await open(tester);
      Finder next(String text) => find.descendant(
          of: find.ancestor(
              of: find.textContaining(text), matching: find.byType(InkWell)),
          matching: find.text('Next'));
      expect(find.text('Next'), findsOneWidget);
      expect(next('Sample'), findsOneWidget);
      await tester.tap(find.textContaining('Sample'));
      await tester.pumpAndSettle();
      expect(next('Star'), findsOneWidget);
    });

    testWidgets('the week strip shows the XP and glows more for more',
        (tester) async {
      store.saved['xp_kept/medicine/x'] = '{"${day.addDays(-1)}":100,'
          '"${day.addDays(-3)}":30,"${day.addDays(-9)}":55}';
      await open(tester);
      final strip = find.byType(WeekStrip);
      Finder on(String t) => find.descendant(of: strip, matching: find.text(t));
      expect(on('100'), findsOneWidget);
      expect(on('30'), findsOneWidget);
      expect(on('0'), findsNWidgets(5));
      expect(on('55'), findsNothing, reason: 'more than 7 days ago');
      expect(on('Today'), findsOneWidget);
      double light(int ago) {
        final box = tester.widget<Container>(
            find.byKey(ValueKey('glow-${day.addDays(-ago)}')));
        return (box.decoration! as BoxDecoration).color!.computeLuminance();
      }

      expect(light(1), greaterThan(light(3)));
      expect(light(3), greaterThan(light(2)));
      expect(light(2), AppColors.background.computeLuminance());
    });

    testWidgets('the reminder warning is first on the page', (tester) async {
      await saveMedicine();
      phone.healthNow = ReminderHealth.blocked;
      await open(tester, size: const Size(360, 740));
      final warning = find.textContaining("Reminders can't ring yet");
      expect(top(tester, warning), lessThan(200));
      expect(top(tester, warning),
          lessThan(top(tester, find.byType(PlayerCard))));
    });

    testWidgets('damaged XP does not hide the missions', (tester) async {
      await saveTasks();
      store.saved['levels'] = 'broken';
      await open(tester);
      expect(find.textContaining("saved XP couldn't be opened"), findsWidgets);
      await tester.tap(find.text('Plain'));
      await tester.pumpAndSettle();
      expect((await TaskRepository(store).load()).first.isDone, isTrue);
      expect(store.saved['levels'], 'broken');
    });

    testWidgets('a short burst plays once, but not with reduced motion',
        (tester) async {
      for (final reduce in [false, true]) {
        await TaskRepository(store).save([Task(id: 'a', title: 'Go', day: day)]);
        await tester.pumpWidget(const SizedBox());
        await open(tester, reduceMotion: reduce);
        await tester.tap(find.text('Go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        // The message says it as well.
        expect(find.text('+10 XP'), findsNWidgets(reduce ? 1 : 2));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('+10 XP'), findsOneWidget);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      await saveTasks();
      await saveMedicine();
      store.saved['xp_kept/medicine/x'] = '{"$day":240}';
      phone.healthNow = ReminderHealth.blocked;
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final hour in [8, 12]) {
          wall = DateTime(2026, 12, 23, hour, 5);
          await tester.pumpWidget(const SizedBox());
          await open(tester, size: const Size(320, 5000), textScale: scale);
          expect(tester.takeException(), isNull, reason: '$scale at $hour');
          await tester.tap(find.byTooltip('4 left today'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'list, $scale');
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Skill Tree').last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'tree, $scale');
        }
      }
    });
  });
}

/// Follows a clock that shows wall time, whatever this computer's time zone.
class _Today extends TodayNotifier {
  _Today(this.clock);

  final DateTime Function() clock;

  @override
  Day build() {
    final timer = Timer.periodic(
        const Duration(seconds: 30), (_) => state = Day.of(clock()));
    ref.onDispose(timer.cancel);
    return Day.of(clock());
  }
}
