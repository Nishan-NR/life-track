import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/medicine/medicine_data.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/reminders/reminder_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), nine = ClockTime(21, 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final zone = NamedZone('Asia/Kathmandu');
  final day = Day(2026, 12, 22);
  late DateTime now;
  late JsonStore store;
  late FakePhone phone;

  setUp(() {
    now = zone.instant(day, const ClockTime(7, 0));
    store = FakeStore();
    phone = FakePhone();
  });

  MedicineDetails details(List<ClockTime> times, {String name = 'Mine'}) =>
      MedicineDetails(
          name: name,
          note: 'one, with food',
          times: times,
          weekdays: const [1, 2, 3, 4, 5, 6, 7]);

  ProviderContainer container([ReminderPlatform? platform]) {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      zoneProvider.overrideWithValue(zone),
      reminderPlatformProvider.overrideWithValue(platform ?? phone),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<MedicineData> saved() => MedicineRepository(store).load();

  group('controller', () {
    test('everything survives a restart through the real storage class',
        () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      store = SharedPreferencesJsonStore();
      final first = container();
      final controller = first.read(medicineProvider.notifier);
      await controller.add(details([eight, nine]));
      final id = first.read(medicineProvider).requireValue.medicines.single.id;
      now = zone.instant(day, const ClockTime(8, 3));
      await controller.answer(DoseKey(id, day, eight), DoseAnswer.taken);
      await controller.snooze(DoseKey(id, day, nine));
      await controller.setShowNames(true);
      first.dispose();

      final data = await container().read(medicineProvider.future);
      expect(data.medicines.single.latest.details.note, 'one, with food');
      expect(data.dosesOn(day), hasLength(2));
      expect(data.records[DoseKey(id, day, eight)]!.wall,
          day.at(const ClockTime(8, 3)));
      expect(data.records[DoseKey(id, day, nine)]!.snoozedUntil,
          zone.instant(day, const ClockTime(8, 13)));
      expect(data.showNames, isTrue);
    });

    test('an edit from tomorrow leaves today alone', () async {
      final c = container();
      final controller = c.read(medicineProvider.notifier);
      await controller.add(details([eight, nine]));
      final id = c.read(medicineProvider).requireValue.medicines.single.id;
      now = zone.instant(day, const ClockTime(8, 30));
      await controller.edit(id, details([const ClockTime(9, 0)]),
          fromTomorrow: true);
      final data = await saved();
      List<ClockTime> times(Day d) =>
          [for (final x in data.dosesOn(d)) x.key.time];
      expect(times(day), [eight, nine]);
      expect(times(day.addDays(1)), [const ClockTime(9, 0)]);
    });

    test('delete can keep or remove the history', () async {
      final c = container();
      final controller = c.read(medicineProvider.notifier);
      await controller.add(details([eight], name: 'One'));
      await controller.add(details([eight], name: 'Two'));
      final [one, two] = c.read(medicineProvider).requireValue.medicines;
      now = zone.instant(day, const ClockTime(8, 1));
      for (final m in [one, two]) {
        await controller.answer(DoseKey(m.id, day, eight), DoseAnswer.taken);
      }
      await controller.delete(one.id, withHistory: false);
      await controller.delete(two.id, withHistory: true);
      final data = await saved();
      expect(data.current, isEmpty);
      expect(data.dosesOn(day).single.key.medicineId, one.id);
      expect(data.records.keys.single.medicineId, one.id);
    });

    test('an answer from a reminder button shows after a refresh', () async {
      final c = container();
      final controller = c.read(medicineProvider.notifier);
      await controller.add(details([eight]));
      final id = c.read(medicineProvider).requireValue.medicines.single.id;
      now = zone.instant(day, const ClockTime(8, 1));
      // As the background code does: its own service on the same storage.
      final service = c.read(doseServiceProvider);
      await service.answerFromReminder([DoseKey(id, day, eight)],
          () => service.answered(DoseAnswer.taken));
      expect(c.read(medicineProvider).requireValue.records, isEmpty);
      await controller.refresh();
      expect(c.read(medicineProvider).requireValue.records, hasLength(1));
    });

    test('a failure to set reminders is reported, and nothing is lost',
        () async {
      phone.failing = true;
      final c = container();
      await c.read(medicineProvider.notifier).add(details([eight]));
      await pumpEventQueue();
      expect(c.read(reminderHealthProvider), isNull);
      expect((await saved()).medicines, hasLength(1));
    });

    test('damaged data is reported and never overwritten', () async {
      final fake = store as FakeStore;
      for (final (key, text) in [
        ('medicines', '{"version":9}'),
        ('medicines', '[]'),
        ('dose/x', '{}'),
      ]) {
        fake.saved
          ..clear()
          ..[key] = text;
        await expectLater(
            container().read(medicineProvider.notifier).add(details([eight])),
            throwsFormatException,
            reason: text);
        expect(fake.saved, {key: text});
      }
    });
  });

  group('screens', () {
    Future<void> openApp(WidgetTester tester, [ReminderPlatform? platform]) async {
      tester.view.physicalSize = const Size(360, 2400); // tall, so that everything is built
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container(platform), child: const LifeTrackApp()));
      await tester.pumpAndSettle();
    }

    Future<void> addMine(List<ClockTime> times) =>
        MedicineRepository(store).saveMedicines([
          Medicine(id: 'm', plans: [
            MedicinePlan(
                from: day.addDays(-1).at(nine), details: details(times)),
          ]),
        ]);

    testWidgets('adds a medicine, with nothing filled in for the user',
        (tester) async {
      await openApp(tester);
      await tester.tap(find.byTooltip('Your profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medicine and reminders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add medicine'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Add a name first.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Mine');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Add at least one time.'), findsOneWidget);

      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((await saved()).current.single.latest.details.name, 'Mine');
      expect(phone.medicineAlarms, isNotEmpty);
    });

    testWidgets('Taken shows the time, hides the buttons and can be undone',
        (tester) async {
      await addMine([eight, nine]);
      now = zone.instant(day, const ClockTime(8, 5));
      await openApp(tester);
      expect(find.text('Due now'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Taken').first);
      await tester.pumpAndSettle();
      expect(find.text('Taken at 8:05 AM'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Taken'), findsOneWidget,
          reason: 'only the evening dose still has a button');

      await tester.tap(find.widgetWithText(TextButton, 'Undo').first);
      await tester.pumpAndSettle();
      expect(find.text('Due now'), findsOneWidget);
      expect((await saved()).records, isEmpty);
    });

    testWidgets('an unanswered dose is neutral and gives no dosing advice',
        (tester) async {
      await addMine([eight]);
      now = zone.instant(day, const ClockTime(11, 0));
      await openApp(tester);
      expect(find.text('Not recorded'), findsOneWidget);
      expect(find.textContaining('doctor'), findsOneWidget);
      expect(find.textContaining(RegExp('missed|overdue', caseSensitive: false)),
          findsNothing);

      await tester.tap(find.text('Taken'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earlier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // the planned time is offered
      await tester.pumpAndSettle();
      expect(find.text('Taken at 8:00 AM'), findsOneWidget);
    });

    testWidgets('warns when reminders are blocked, and asks on request',
        (tester) async {
      await addMine([eight]);
      phone.healthNow = ReminderHealth.blocked;
      await openApp(tester);
      expect(find.textContaining("Reminders can't ring yet"), findsOneWidget);
      await tester.tap(find.textContaining("Reminders can't ring yet"));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow reminders'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Reminders can't ring yet"), findsNothing);
    });

    testWidgets('on a computer, says that reminders only ring on the phone',
        (tester) async {
      await addMine([eight]);
      await openApp(tester, const NoReminders());
      expect(find.textContaining('only ring on an Android phone'),
          findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Taken'));
      await tester.pumpAndSettle();
      expect(find.text('Taken at 7:00 AM'), findsOneWidget);
    });

    testWidgets('changing times asks when to start, tomorrow by default',
        (tester) async {
      await addMine([eight, nine]);
      await openApp(tester);
      await tester.tap(find.byTooltip('Your profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medicine and reminders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mine').last);
      await tester.pumpAndSettle();
      expect(find.text('Start the new schedule'), findsNothing);
      await tester.tap(find.byTooltip('Remove 9:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text("Today's doses stay as they are."), findsOneWidget);
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final data = await saved();
      expect(data.dosesOn(day), hasLength(2));
      expect(data.dosesOn(day.addDays(1)), hasLength(1));
    });

    testWidgets('history shows past doses and can correct one', (tester) async {
      await addMine([eight, nine]);
      now = zone.instant(day, const ClockTime(12, 0));
      await openApp(tester);
      await tester.tap(find.byTooltip('Your profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medicine and reminders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      // Last night's 9 PM and this morning's 8 AM, but not tonight's.
      expect(find.textContaining('Not recorded'), findsNWidgets(2));
      await tester.tap(find.text('8:00 AM  Mine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skipped'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not recorded'), findsOneWidget);
      expect((await saved()).records[DoseKey('m', day, eight)]!.answer,
          DoseAnswer.skipped);
    });

    testWidgets('damaged tasks do not hide the medicines', (tester) async {
      await addMine([eight]);
      (store as FakeStore).saved['tasks'] = 'broken';
      await openApp(tester);
      expect(find.textContaining("saved to-dos couldn't"), findsOneWidget);
      expect(find.textContaining('Mine'), findsOneWidget);
    });
  });
}
