import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final today = Day(2026, 12, 22);
  late DateTime now;
  late FakeStore store;

  setUp(() {
    now = DateTime(2026, 12, 22, 23, 50);
    store = FakeStore();
  });

  Future<void> openApp(WidgetTester tester, [List<Task> tasks = const []]) async {
    tester.view.physicalSize = const Size(390, 2400); // tall, so that everything is built
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (tasks.isNotEmpty) await TaskRepository(store).save(tasks);
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
      ],
      child: const LifeTrackApp(),
    ));
    await tester.pumpAndSettle();
  }

  Future<List<Task>> saved() => TaskRepository(store).load();

  testWidgets('adds a task for today and ticks it with one tap', (tester) async {
    await openApp(tester);
    await tester.enterText(find.byType(TextField), 'Water plants');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect((await saved()).single.day, today);

    await tester.tap(find.text('Water plants'));
    await tester.pumpAndSettle();
    expect((await saved()).single.isDone, isTrue);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('a task for a picked date is in the calendar, not on Today',
      (tester) async {
    await openApp(tester);
    await tester.enterText(find.byType(TextField), 'Dentist');
    await tester.tap(find.byTooltip('Choose a date or repeat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('28'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to-do'));
    await tester.pumpAndSettle();
    expect((await saved()).single.day, Day(2026, 12, 28));
    expect(find.text('Dentist'), findsNothing);

    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dot-2026-12-28')), findsOneWidget);
    await tester.tap(find.text('28'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Edit to-do'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit to-do'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'Dentist 10am');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await saved()).single.title, 'Dentist 10am');
  });

  testWidgets('earlier tasks can be moved to today or dropped with undo',
      (tester) async {
    await openApp(tester, [
      Task(id: 'a', title: 'Laundry', day: today.addDays(-2)),
      Task(id: 'b', title: 'Old idea', day: today.addDays(-1)),
    ]);
    expect(find.text('2 to-dos from earlier days'), findsOneWidget);
    expect(find.textContaining(RegExp('overdue|late', caseSensitive: false)),
        findsNothing);

    await tester.tap(find.text('Move or drop?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to today').first);
    await tester.pumpAndSettle();
    expect((await saved()).first.day, today);

    await tester.ensureVisible(find.text('Drop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drop'));
    await tester.pumpAndSettle();
    expect((await saved()).single.title, 'Laundry');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await saved(), hasLength(2));
  });

  testWidgets('Today rolls over at midnight while the app is open',
      (tester) async {
    await openApp(tester, [
      Task(id: 'a', title: 'Tonight', day: today),
      Task(id: 'b', title: 'Tomorrow thing', day: today.addDays(1)),
    ]);
    expect(find.text('Tomorrow thing'), findsNothing);
    now = DateTime(2026, 12, 23, 0, 0, 5);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow thing'), findsOneWidget);
    expect(find.text('1 to-do from an earlier day'), findsOneWidget);
  });

  testWidgets('unreadable data shows a message and is left alone',
      (tester) async {
    store.saved['tasks'] = 'broken';
    await openApp(tester);
    expect(find.text('Try again'), findsOneWidget);
    expect(store.saved['tasks'], 'broken');
  });
}
