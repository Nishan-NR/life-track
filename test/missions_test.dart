import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/reminders/reminder_platform.dart';
import 'package:flutter_application_1/screens/boss.dart';
import 'package:flutter_application_1/screens/home_shell.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), nine = ClockTime(21, 0);

void main() {
  final day = Day(2026, 12, 23); // a Wednesday
  late DateTime now;
  late FakeStore store;
  late _Phone phone;

  setUp(() {
    now = DateTime(2026, 12, 23, 15, 20);
    store = FakeStore();
    phone = _Phone();
  });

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
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      reminderPlatformProvider.overrideWithValue(phone),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> saveMedicine({
    List<ClockTime> times = const [eight, nine],
    List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
    DateTime? from,
  }) =>
      MedicineRepository(store).saveMedicines([
        Medicine(id: 'm', plans: [
          MedicinePlan(
            from: from ?? day.addDays(-1).at(const ClockTime(22, 0)),
            details: MedicineDetails(
                name: 'Sample', times: times, weekdays: weekdays),
          ),
        ]),
      ]);

  Future<void> saveTask({bool done = false}) => TaskRepository(store).save([
        Task(id: 'a', title: 'Buy rice', day: day, doneOn: done ? day : null),
      ]);

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final title = find.text('To-dos');
  final entry = find.text('Medicine and reminders');
  final page = find.widgetWithText(AppBar, 'Medicine and reminders');

  Future<void> openMedicine(WidgetTester tester) async {
    await tap(tester, find.byTooltip('Your profile'));
    await tap(tester, entry);
  }

  testWidgets('medicine settings are on the profile, never on Today',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (medicine, xpBroken) in [
      (false, false), (true, false), (false, true), (true, true), //
    ]) {
      store.saved.clear();
      if (medicine) await saveMedicine();
      if (xpBroken) store.saved['levels'] = 'broken';
      // The height of Nishan's phone: no scrolling to find it.
      await open(tester, size: const Size(377, 831));
      expect(entry, findsNothing);
      final avatar = find.byTooltip('Your profile');
      expect(tester.getSemantics(avatar),
          isSemantics(tooltip: 'Your profile', isButton: true, hasTapAction: true));
      await tap(tester, avatar);
      expect(entry.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(entry).dy, lessThan(780));
      await tap(tester, entry);
      expect(page, findsOneWidget);
      expect(find.text('Add medicine'), findsOneWidget);
      expect(find.text('Sample'), medicine ? findsOneWidget : findsNothing);
      if (xpBroken) expect(store.saved['levels'], 'broken');
    }
    semantics.dispose();
  });

  testWidgets('with no to-dos, one line starts adding one', (tester) async {
    await open(tester);
    expect(title, findsOneWidget);
    expect(entry, findsNothing);
    expect(find.text('No to-dos yet. Add one'), findsOneWidget);
    expect(find.textContaining('Next medicine'), findsNothing);

    await tap(tester, find.text('No to-dos yet. Add one'));
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('Buy rice');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TaskCard, 'Buy rice'), findsOneWidget);
    expect(find.text('No to-dos yet. Add one'), findsNothing);
    expect(find.text('0 of 1 done'), findsOneWidget);
  });

  testWidgets('shows only tasks, only medicine, or both', (tester) async {
    for (final (task, medicine) in [(true, false), (false, true), (true, true)]) {
      store.saved.clear();
      if (task) await saveTask();
      if (medicine) await saveMedicine();
      await open(tester);
      expect(title, findsOneWidget);
      expect(entry, findsNothing);
      expect(find.byType(TaskCard), findsNWidgets(task ? 1 : 0));
      expect(find.byType(DoseCard), findsNWidgets(medicine ? 2 : 0));
      expect(find.text('No to-dos yet. Add one'), findsNothing);
    }
  });

  testWidgets('a day without a dose says when the next one is', (tester) async {
    await saveMedicine(times: [eight], weekdays: [DateTime.friday]);
    await open(tester);
    expect(find.byType(DoseCard), findsNothing);
    expect(find.textContaining('Sample'), findsNothing);
    expect(find.textContaining('Next medicine: '), findsOneWidget);
    expect(find.textContaining('8:00 AM'), findsOneWidget);
  });

  testWidgets('a medicine added after its time is not a dose today, and says so',
      (tester) async {
    final c = await open(tester);
    await c.read(medicineProvider.notifier).add(MedicineDetails(
        name: 'Sample', times: [eight], weekdays: [1, 2, 3, 4, 5, 6, 7]));
    await tester.pumpAndSettle();
    expect(find.byType(DoseCard), findsNothing);
    expect(find.text('Next medicine: Tomorrow, 8:00 AM'), findsOneWidget);

    final id = c.read(medicineProvider).requireValue.current.single.id;
    await c.read(medicineProvider.notifier).setPaused(id, true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Next medicine'), findsNothing);
  });

  testWidgets('finished missions stay, and the section says all is done',
      (tester) async {
    await saveTask(done: true);
    await open(tester);
    expect(find.text("That's everything for today."), findsOneWidget);
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(find.widgetWithText(TaskCard, 'Buy rice'), findsOneWidget);
    expect(find.text('Add a to-do'), findsOneWidget, reason: 'the field only');
    expect(entry, findsNothing);
  });

  testWidgets("missions are on screen on Nishan's phone without scrolling",
      (tester) async {
    await tester.runAsync(loadPhoneFont);
    // HONOR BRP-NX1: 1224 x 2700 at 3.25, with room for the system bars.
    // The most that can be above them: the warning and the day card.
    await saveMedicine();
    store.saved['forge'] = '{"version":1,"workouts":[{"id":"w","name":"Push",'
        '"exercises":[{"name":"x","sets":1,"amount":1}]}],'
        '"once":[{"id":"o","workout":"w","day":"$day"}]}';
    phone.healthNow = ReminderHealth.blocked;
    tester.view.padding = const FakeViewPadding(top: 36, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 36, bottom: 48);
    await open(tester, size: const Size(377, 831));
    final bottom = tester.getTopLeft(find.byType(NavigationBar)).dy;
    expect(find.byType(BossButton), findsNothing);
    expect(find.text('Start a streak').hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(title).dy, lessThan(bottom));
    final dose = find.widgetWithText(FilledButton, 'Taken').first;
    expect(tester.getBottomLeft(dose).dy, lessThan(bottom));
  });

  testWidgets('fits a small screen with large text', (tester) async {
    phone.healthNow = ReminderHealth.blocked;
    for (final scale in [1.5, 2.0]) {
      for (final full in [false, true]) {
        store.saved.clear();
        await saveMedicine(weekdays: full ? [3] : [5]);
        if (full) await saveTask();
        await open(tester, size: const Size(320, 5000), textScale: scale);
        expect(tester.takeException(), isNull, reason: 'Today $scale $full');
        await openMedicine(tester);
        expect(tester.takeException(), isNull, reason: 'medicine page $scale');
        expect(page, findsOneWidget);
      }
      await open(tester, size: const Size(320, 568), textScale: scale);
      await tester.scrollUntilVisible(title, 100,
          scrollable: find.byType(Scrollable).hitTestable().last);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('there is no Medicine tab', (tester) async {
    await open(tester);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Medicine')),
        findsNothing);
    for (final (tab, content) in [
      ('Calendar', find.byType(CalendarDatePicker)),
      ('The Forge', find.text('New workout')),
      ('Skill Tree', find.text('What do you want to learn?')),
      ('Today', title),
    ]) {
      await tap(
          tester,
          find.descendant(
              of: find.byType(NavigationBar), matching: find.text(tab)));
      if (tab != 'Calendar') expect(content.hitTestable(), findsOneWidget);
      expect(find.widgetWithText(AppBar, tab), findsOneWidget);
    }
  });

  testWidgets('every medicine function is on one page', (tester) async {
    await saveMedicine();
    await open(tester);
    await openMedicine(tester);
    expect(page, findsOneWidget);
    expect(find.text('Reminders are allowed'), findsOneWidget);
    expect(find.text('Show names in reminders'), findsOneWidget);

    await tap(tester, find.text('Send a test reminder'));
    expect(phone.tests, 1);
    expect(find.text('Test reminder set.'), findsOneWidget);

    await tap(tester, find.text('Add medicine'));
    expect(find.widgetWithText(AppBar, 'Add medicine'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('History'));
    expect(find.text('Medicine history'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final menu = find.byTooltip('More for Sample').hitTestable();
    await tap(tester, menu);
    await tap(tester, find.text('Edit'));
    expect(find.text('Edit medicine'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, menu);
    await tap(tester, find.text('Pause'));
    expect(find.text('Paused'), findsOneWidget);
    await tap(tester, menu);
    await tap(tester, find.text('Resume'));
    expect(find.text('Paused'), findsNothing);
    await tap(tester, menu);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete, keep history'));
    expect((await MedicineRepository(store).load()).current, isEmpty);
  });

  testWidgets('a dose leads to its medicine without being recorded',
      (tester) async {
    await saveMedicine(times: [eight]);
    await open(tester);
    await tap(tester, find.byTooltip('More for Sample'));
    await tap(tester, find.text('Edit this medicine'));
    expect(find.text('Edit medicine'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('More for Sample'));
    await tap(tester, find.widgetWithText(PopupMenuItem<void Function()>,
        'Medicine and reminders'));
    expect(page, findsOneWidget);
    expect((await MedicineRepository(store).load()).records, isEmpty);
  });

  testWidgets('the warning leads to the fix, and the test waits for it',
      (tester) async {
    await saveMedicine();
    phone.healthNow = ReminderHealth.blocked;
    await open(tester);
    await tap(tester, find.text("Reminders can't ring yet"));
    expect(page, findsOneWidget);
    await tap(tester, find.text('Send a test reminder'));
    expect(phone.tests, 0);
    await tap(tester, find.text('Allow reminders'));
    await tap(tester, find.text('Send a test reminder'));
    expect(phone.tests, 1);
  });

  testWidgets('tapping a reminder opens Today from anywhere', (tester) async {
    await saveMedicine();
    final c = await open(tester);
    await tap(tester, find.text('Skill Tree').last);
    openToday(c);
    await tester.pumpAndSettle();
    expect(title.hitTestable(), findsOneWidget);

    await openMedicine(tester);
    await tap(tester, find.text('History'));
    openToday(c);
    await tester.pumpAndSettle();
    expect(title.hitTestable(), findsOneWidget);
    expect(page, findsNothing);
  });

  testWidgets('tapping a reminder keeps an open medicine form', (tester) async {
    final c = await open(tester);
    await openMedicine(tester);
    await tap(tester, find.text('Add medicine'));
    await tester.enterText(find.byType(TextField).first, 'Half typed');
    await tap(tester, find.text('Add time')); // a dialog on top of the form
    openToday(c);
    await tester.pumpAndSettle();
    expect(find.text('Half typed'), findsOneWidget);
    expect(find.text('OK'), findsNothing);
  });
}

class _Phone extends FakePhone {
  int tests = 0;

  @override
  Future<void> scheduleTest(DateTime at) async => tests++;
}
