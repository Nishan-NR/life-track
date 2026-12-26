import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/forge/health.dart';
import 'package:flutter_application_1/forge/health_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 26);
  late DateTime now;
  late FakeStore store;
  late FakeHealth phone;

  setUp(() {
    now = DateTime.utc(2026, 12, 26, 10); // 15:45 in Kathmandu
    store = FakeStore();
    phone = FakeHealth();
  });

  ProviderContainer container() {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => now),
      zoneProvider.overrideWithValue(NamedZone('Asia/Kathmandu')),
      healthPlatformProvider.overrideWithValue(phone),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<HealthData> saved() => HealthRepository(store).load();

  test('asks for nothing until the user connects', () async {
    final c = container();
    expect((await c.read(healthProvider.future)).status, HealthStatus.off);
    await c.read(healthProvider.notifier).sync();
    expect(phone.asked, 0);
    expect(phone.reads, isEmpty);
    expect(store.saved, isEmpty);
  });

  test('connecting reads 30 local days, today only until now', () async {
    phone.onSteps = (from, to) => 1000;
    phone.onMeters = (from, to) => 700;
    phone.found = [
      HealthRun(
          id: 'r',
          startedAt: now.subtract(const Duration(hours: 2)),
          endedAt: now.subtract(const Duration(hours: 1)),
          meters: 9000),
    ];
    final c = container();
    expect(await c.read(healthProvider.notifier).connect(), isTrue);
    final data = c.read(healthProvider).value!;
    expect(data.status, HealthStatus.on);
    expect(data.days, hasLength(30));
    expect(data.days[day]!.steps, 1000);
    expect(phone.reads.last.to, now);
    // Midnight in Kathmandu is 18:15 UTC.
    expect(phone.reads.last.from, DateTime.utc(2026, 12, 25, 18, 15));
    expect((await saved()).runs.single.meters, 9000);
    expect((await saved()).through, day);
  });

  test('later only reads what is new, and fills a gap', () async {
    final c = container();
    await c.read(healthProvider.notifier).connect();
    phone.reads.clear();
    now = now.add(const Duration(days: 5));
    await c.read(healthProvider.notifier).sync();
    expect(phone.reads, hasLength(8), reason: '2 days again, and 6 more');
  });

  test('nothing found never wipes what was saved', () async {
    phone.onSteps = (_, _) => 5000;
    phone.found = [
      HealthRun(
          id: 'r', startedAt: now, endedAt: now.add(const Duration(hours: 1))),
    ];
    final c = container();
    await c.read(healthProvider.notifier).connect();
    phone
      ..onSteps = ((_, _) => 0)
      ..found = [];
    await c.read(healthProvider.notifier).sync();
    expect(c.read(healthProvider).value!.days[day]!.steps, 5000);
    expect((await saved()).days[day]!.steps, 5000);
    expect((await saved()).runs, hasLength(1));
  });

  test('works with only steps allowed, and not at all with none', () async {
    phone.allowed = (steps: false, distance: false, runs: false);
    final c = container();
    expect(await c.read(healthProvider.notifier).connect(), isFalse);
    expect((await saved()).connected, isFalse);
    phone
      ..allowed = (steps: true, distance: false, runs: false)
      ..onSteps = ((_, _) => 300)
      ..onMeters = ((_, _) => throw StateError('not allowed'));
    expect(await c.read(healthProvider.notifier).connect(), isTrue);
    final data = c.read(healthProvider).value!;
    expect(data.problem, isFalse);
    expect(data.days[day]!.steps, 300);
    expect(phone.runReads, 0);
  });

  test('access taken away shows as off, and the history stays', () async {
    phone.onSteps = (_, _) => 300;
    final c = container();
    await c.read(healthProvider.notifier).connect();
    phone.allowed = (steps: false, distance: false, runs: false);
    await c.read(healthProvider.notifier).sync();
    final data = c.read(healthProvider).value!;
    expect(data.status, HealthStatus.off);
    expect(data.days, hasLength(30));
  });

  test('a problem halfway keeps what was read and goes on later', () async {
    final stop = day.addDays(-10);
    phone.onSteps = (from, _) =>
        from.isBefore(DateTime.utc(stop.year, stop.month, stop.day))
            ? 100
            : throw StateError('too many requests');
    final c = container();
    await c.read(healthProvider.notifier).connect();
    var data = c.read(healthProvider).value!;
    expect(data.problem, isTrue);
    expect(data.days, isNotEmpty);
    expect(data.through!.isBefore(day), isTrue);
    phone.onSteps = (_, _) => 100;
    await c.read(healthProvider.notifier).sync();
    data = c.read(healthProvider).value!;
    expect(data.problem, isFalse);
    expect(data.days, hasLength(30));
  });

  test('a connected app reads by itself when it opens', () async {
    await container().read(healthProvider.notifier).connect();
    phone.reads.clear();
    final c = container();
    c.listen(healthProvider, (_, _) {});
    await c.read(healthProvider.future);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(phone.reads, isNotEmpty);
  });
}
