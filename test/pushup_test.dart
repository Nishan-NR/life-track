import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/pushup_controller.dart';
import 'package:flutter_application_1/forge/pushups.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 23);
  late DateTime now;
  late FakeStore store;
  late ProviderContainer c;

  ProviderContainer open() {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    now = DateTime(2026, 12, 23, 15);
    store = FakeStore();
    c = open();
  });

  PushupController control() => c.read(pushupProvider.notifier);
  Pushups state() => c.read(pushupProvider).requireValue;

  void goTo(Day d) {
    now = DateTime(d.year, d.month, d.day, 9);
    c.invalidate(todayProvider);
  }

  test('a new best moves the count halfway, and halves go up', () {
    expect(halfwayUp(20, 30), 25);
    expect(halfwayUp(25, 35), 30);
    expect(halfwayUp(20, 31), 26);
    for (var count = 1; count < 60; count++) {
      for (var best = count + 1; best < 90; best++) {
        final next = halfwayUp(count, best);
        expect(next, greaterThan(count));
        expect(next, lessThanOrEqualTo(best));
      }
    }
  });

  test('20 a day, then 30 in one day: 25 from tomorrow. Then 35: 30', () async {
    await control().begin(20);
    await control().add(30);
    expect(state().best, 30);
    expect(state().countOn(day), 20, reason: 'today stays');
    expect(state().countOn(day.addDays(1)), 25);
    expect(state().raiseAfter(day), (best: 30, from: 20, to: 25));
    goTo(day.addDays(1));
    await control().add(35);
    expect(state().best, 35);
    expect(state().countOn(day.addDays(2)), 30);
  });

  test('several goes in one day count together, from the final total', () async {
    await control().begin(20);
    for (final (add, next) in [(10, 20), (10, 20), (5, 23), (5, 25)]) {
      await control().add(add);
      expect(state().countOn(day.addDays(1)), next);
    }
    expect(state().days[day]!.goal, 20);
  });

  test('only a higher number is a new best', () async {
    await control().begin(20);
    await control().add(20);
    expect(state().best, isNull);
    await control().add(10);
    for (final (i, total) in [30, 29, 25, 30].indexed) {
      goTo(day.addDays(i + 1));
      await control().add(total);
      expect(state().best, 30);
      expect(state().records.keys, [day]);
      expect(state().countOn(day.addDays(i + 2)), 25);
    }
  });

  test('undo and corrections work everything out again', () async {
    await control().begin(20);
    await control().add(20);
    await control().add(10);
    await control().undo();
    expect(state().best, isNull);
    expect(state().countOn(day.addDays(1)), 20);
    expect(state().days[day]!.done, isTrue);
    await control().undo();
    expect(state().days, isEmpty);

    await control().add(40);
    goTo(day.addDays(1));
    expect(state().countOn(day.addDays(1)), 30);
    await control().setTotal(day, 30);
    expect(state().best, 30);
    expect(state().countOn(day.addDays(1)), 25);
    await control().setTotal(day, 12);
    expect(state().best, isNull);
    expect(state().countOn(day.addDays(1)), 20);
    expect(state().days[day]!.done, isFalse);
  });

  test('a count chosen by hand is never overwritten', () async {
    await control().begin(20);
    await control().add(30);
    await control().setCount(40);
    expect(state().countOn(day), 20, reason: 'today is already reached');
    expect(state().countOn(day.addDays(1)), 40);
    await control().add(20);
    expect(state().countOn(day.addDays(1)), 40);
    goTo(day.addDays(1));
    await control().setTotal(day, 60);
    expect(state().countOn(day.addDays(1)), 40);
    // Beating the best, but not a count that was set higher.
    await control().setCount(70);
    await control().add(65);
    expect(state().best, 65);
    expect(state().countOn(day.addDays(2)), 70);
  });

  test('a changed count holds for today until today is reached', () async {
    await control().begin(20);
    await control().add(12);
    await control().setCount(10);
    expect(state().countOn(day), 10);
    expect(state().days[day]!.done, isTrue);
  });

  test('keeps the old count with one tap', () async {
    await control().begin(20);
    await control().add(30);
    await control().keepCount(day);
    expect(state().best, 30);
    expect(state().countOn(day.addDays(1)), 20);
    expect(state().raiseAfter(day), isNull);
  });

  test('midnight starts a fresh day, and missed days change nothing', () async {
    await control().begin(20);
    now = DateTime(2026, 12, 23, 23, 59);
    await control().add(15);
    now = DateTime(2026, 12, 24, 0, 1);
    c.invalidate(todayProvider);
    await control().add(15);
    expect(state().totalOn(day), 15);
    expect(state().totalOn(day.addDays(1)), 15);
    expect(state().best, isNull, reason: 'two days, not one');
    goTo(day.addDays(30));
    expect(state().countOn(day.addDays(30)), 20);
  });

  test('Done adds what is missing, and the day counts once', () async {
    await control().begin(20);
    await control().add(5);
    await control().complete();
    expect(state().totalOn(day), 20);
    await control().add(30);
    final ledger = await XpRepository(store).load();
    expect(ledger.pushups, hasLength(1));
    expect(ledger.activityByDay[day]!.pushups, 1);
    expect(ledger.activityByDay[day]!.total, 1);
    await control().setTotal(day, 3);
    expect((await XpRepository(store).load()).pushups, isEmpty);
  });

  test('pause, remove, and undo that', () async {
    await control().begin(20);
    await control().add(30);
    await control().setPaused(true);
    expect(state().due, isFalse);
    await control().setPaused(false);
    final before = state();
    final after = await control().remove();
    expect(state().due, isFalse);
    expect(state().best, 30);
    await control().restore(before, after);
    expect(state().due, isTrue);
  });

  test('is saved, and quick taps all count', () async {
    await control().begin(20);
    await Future.wait([for (var i = 0; i < 6; i++) control().add(5)]);
    c = open();
    final read = await c.read(pushupProvider.future);
    expect(read.totalOn(day), 30);
    expect(read.best, 30);
    expect(read.countOn(day.addDays(1)), 25);
  });

  test('unreadable data is never overwritten', () async {
    for (final broken in ['broken', '{"version":9}', '{"version":1}']) {
      store.saved['pushups'] = broken;
      c = open();
      await expectLater(control().begin(20), throwsFormatException);
      await expectLater(control().add(5), throwsFormatException);
      expect(store.saved['pushups'], broken);
    }
  });
}
