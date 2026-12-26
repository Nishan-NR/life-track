import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/tasks/task_repository.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final today = Day(2026, 12, 22);

  ProviderContainer openApp(JsonStore store) {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => today.toDateTime()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('starts empty', () async {
    expect(await openApp(FakeStore()).read(tasksProvider.future), isEmpty);
  });

  test('tasks survive a restart through the real storage class', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    final first = openApp(SharedPreferencesJsonStore());
    final controller = first.read(tasksProvider.notifier);
    await controller.add('  Call "Mum" ☎ ', today);
    await controller.add('Dentist', Day(2027, 3, 5));
    final id = first.read(tasksProvider).requireValue.first.id;
    await controller.toggleHighlight(id);
    await controller.setDone(id, done: true);
    first.dispose();

    final tasks = await openApp(SharedPreferencesJsonStore())
        .read(tasksProvider.future);
    expect(tasks, hasLength(2));
    expect(tasks[0].title, 'Call "Mum" ☎');
    expect(tasks[0].highlighted, isTrue);
    expect(tasks[0].doneOn, today);
    expect(tasks[1].day, Day(2027, 3, 5));
    expect(tasks[1].isDone, isFalse);
  });

  test('edits, drops and undo are saved', () async {
    final store = FakeStore();
    final app = openApp(store);
    final controller = app.read(tasksProvider.notifier);
    await controller.add('A', today);
    await controller.add('B', today);
    final [a, b] = app.read(tasksProvider).requireValue;
    await controller.edit(a.id, title: 'A2', day: today.addDays(4));
    await controller.drop(b.id);

    final saved = await TaskRepository(store).load();
    expect(saved.single.title, 'A2');
    expect(saved.single.day, today.addDays(4));

    await controller.restore(b);
    expect(await TaskRepository(store).load(), hasLength(2));
  });

  test('changes made at the same moment are all kept', () async {
    final store = FakeStore();
    final controller = openApp(store).read(tasksProvider.notifier);
    await Future.wait([
      for (var i = 0; i < 20; i++) controller.add('Task $i', today),
    ]);
    expect(await TaskRepository(store).load(), hasLength(20));
  });

  test('a fourth highlight is refused', () async {
    final app = openApp(FakeStore());
    final controller = app.read(tasksProvider.notifier);
    for (var i = 0; i < 4; i++) {
      await controller.add('Task $i', today);
    }
    for (final t in app.read(tasksProvider).requireValue) {
      await controller.toggleHighlight(t.id);
    }
    final tasks = app.read(tasksProvider).requireValue;
    expect([for (final t in tasks) t.highlighted], [true, true, true, false]);
  });

  test('a failed save is reported, and later saves still work', () async {
    final store = FakeStore()..failWrites = true;
    final app = openApp(store);
    final controller = app.read(tasksProvider.notifier);
    await expectLater(controller.add('A', today), throwsException);
    expect(app.read(tasksProvider).requireValue, isEmpty);

    store.failWrites = false;
    await controller.add('B', today);
    expect((await TaskRepository(store).load()).single.title, 'B');
  });

  test('damaged or newer data is never overwritten', () async {
    for (final text in ['[1]', '{"version":3,"items":[]}', '{"version":1}', '{']) {
      final store = FakeStore()..saved['tasks'] = text;
      final controller = openApp(store).read(tasksProvider.notifier);
      await expectLater(controller.add('A', today), throwsFormatException,
          reason: text);
      expect(store.saved['tasks'], text);
    }
  });
}
