import 'package:flutter_application_1/core/clock_time.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/core/zone.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/level_progress.dart';
import 'package:flutter_application_1/levels/levels.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/dose_record.dart';
import 'package:flutter_application_1/medicine/medicine.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/medicine/medicine_repository.dart';
import 'package:flutter_application_1/reminders/dose_service.dart';
import 'package:flutter_application_1/screens/skill_tree_screen.dart';
import 'package:flutter_application_1/tasks/task.dart';
import 'package:flutter_application_1/tasks/tasks_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

const eight = ClockTime(8, 0), nine = ClockTime(21, 0);

const testLevels = [
  Level(id: 'a', name: 'Aaa', xp: 30, challenge: 'Do A', steps: [LevelStep('s1', 'Step one'), LevelStep('s2', 'Step two')]),
  Level(id: 'b', name: 'Bbb', xp: 210, challenge: 'Do B'),
  Level(id: 'c', name: 'Ccc', xp: 500, challenge: 'Do C'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = Day(2026, 12, 22);
  final zone = NamedZone('Asia/Kathmandu');
  late DateTime wall; // what the clock shows
  late JsonStore store;
  late Future<bool> Function(Uri) openLink;

  void clockTo(Day d, int hour, [int minute = 0]) =>
      wall = DateTime(d.year, d.month, d.day, hour, minute);

  // Tasks use the clock's own date, and doses use the zone. Both show [wall].
  DateTime instant() =>
      zone.instant(Day.of(wall), ClockTime(wall.hour, wall.minute));

  setUp(() {
    clockTo(day, 9);
    store = FakeStore();
    openLink = (_) async => true;
  });

  ProviderContainer openApp([List<Level> list = testLevels]) {
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      // These are about the XP that is switched off for now.
      xpOnProvider.overrideWithValue(true),
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => wall),
      zoneProvider.overrideWithValue(zone),
      doseServiceProvider.overrideWith((ref) => DoseService(
            repository: ref.watch(medicineRepositoryProvider),
            xp: ref.watch(xpRepositoryProvider),
            platform: FakePhone(),
            clock: instant,
            zone: zone,
          )),
      levelListProvider.overrideWithValue(list),
      openLinkProvider.overrideWithValue(openLink),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<XpLedger> ledger() => XpRepository(store).load();
  Future<int> total() async => (await ledger()).total;

  Future<Task> addTask(ProviderContainer c,
      [Difficulty difficulty = Difficulty.medium]) async {
    await c
        .read(tasksProvider.notifier)
        .add('T', Day.of(wall), difficulty: difficulty);
    return c.read(tasksProvider).requireValue.last;
  }

  Future<XpAward?> tick(ProviderContainer c, Task t) =>
      c.read(tasksProvider.notifier).setDone(t.id,
          done: !c
              .read(tasksProvider)
              .requireValue
              .firstWhere((x) => x.id == t.id)
              .isDone);

  Future<void> saveMedicine([String id = 'm']) async {
    final old = (await MedicineRepository(store).load()).medicines;
    await MedicineRepository(store).saveMedicines([
      ...old,
      Medicine(id: id, plans: [
        MedicinePlan(
          from: day.addDays(-30).at(eight),
          details: MedicineDetails(
              name: 'Mine',
              times: const [eight, nine],
              weekdays: const [1, 2, 3, 4, 5, 6, 7]),
        ),
      ]),
    ]);
  }

  DoseKey dose(Day d, [ClockTime time = eight, String id = 'm']) =>
      DoseKey(id, d, time);

  group('XP maths', () {
    XpLedger active(int days) => XpLedger(
        tasks: [for (var i = 1; i <= days; i++) XpAward(day.addDays(-i), 0)],
        doses: const []);

    test('each difficulty and streak day gives the right whole number', () {
      // Streak days before today, then easy, medium, hard and a dose.
      for (final (days, easy, medium, hard) in [
        (0, 5, 10, 20),
        (1, 5, 11, 21), // 5%: 5.25, 10.5, 21
        (2, 6, 11, 22), // 10%: 5.5, 11, 22
        (3, 6, 12, 23), // 15%: 5.75, 11.5, 23
        (4, 6, 12, 24), // 20%
        (5, 6, 13, 25), // 25%: 6.25, 12.5, 25
        (40, 6, 13, 25), // no more than 25%
      ]) {
        final l = active(days);
        expect(
          [
            for (final d in Difficulty.values) l.forTask(d, day).xp,
            l.forDose(day).xp,
          ],
          [easy, medium, hard, medium],
          reason: '$days days before',
        );
      }
    });

    test('missed days pause the streak, and midnight starts a new day', () {
      final l = XpLedger(
        tasks: [XpAward(day, 10), XpAward(day, 10)],
        doses: [XpAward(day.addDays(-20), 10)],
      );
      expect(l.streakOn(day), 2);
      expect(l.streakOn(day.addDays(90)), 2);
      expect(l.bonusOn(day), 5, reason: 'today is already counted');
      expect(l.bonusOn(day.addDays(90)), 10, reason: 'that day would be third');
      expect(l.streakOn(day.addDays(-1)), 1);
    });
  });

  group('tasks', () {
    test('undo removes exactly what was given, and ticking again gives it once',
        () async {
      final c = openApp();
      final t = await addTask(c, Difficulty.hard);
      expect((await tick(c, t))!.xp, 20);
      await c.read(tasksProvider.notifier).edit(t.id,
          title: 'New', day: day.addDays(3), difficulty: Difficulty.easy);
      expect(await total(), 20, reason: 'editing changes nothing');
      expect(await tick(c, t), isNull);
      expect(await total(), 0);
      expect((await tick(c, t))!.xp, 5);
      expect(await total(), 5);
      expect(await openApp().read(tasksProvider.future), hasLength(1));
      expect(await total(), 5, reason: 'restarting changes nothing');
    });

    test('quick double taps cannot give XP twice', () async {
      final c = openApp();
      final t = await addTask(c);
      await Future.wait([tick(c, t), tick(c, t), tick(c, t)]);
      expect(await total(), 10);
    });

    test('dropping keeps earned XP, and restoring does not double it',
        () async {
      final c = openApp();
      final controller = c.read(tasksProvider.notifier);
      final t = await addTask(c);
      await tick(c, t);
      final done = c.read(tasksProvider).requireValue.single;
      await controller.drop(t.id);
      expect(await total(), 10);
      await controller.restore(done);
      expect(await total(), 10);
      await tick(c, t); // untick
      expect(await total(), 0);
      await controller.drop(t.id);
      expect(await total(), 0);
    });

    test('the daily limit includes the bonus and dropped tasks', () async {
      final c = openApp();
      await tick(c, await addTask(c)); // makes tomorrow a 5% day
      clockTo(day.addDays(1), 0, 1);
      c.invalidate(todayProvider);
      final given = <int>[];
      for (var i = 0; i < 6; i++) {
        final t = await addTask(c, Difficulty.hard);
        given.add((await tick(c, t))!.xp);
        await c.read(tasksProvider.notifier).drop(t.id);
      }
      expect(given, [21, 21, 21, 21, 16, 0]);
      expect((await ledger()).limitedXpOn(day.addDays(1)), 100);

      clockTo(day.addDays(2), 0, 1);
      c.invalidate(todayProvider);
      expect((await tick(c, await addTask(c)))!.xp, 11, reason: 'a new day');
    });

    test('medicine is outside the limit', () async {
      await saveMedicine();
      final c = openApp();
      for (var i = 0; i < 6; i++) {
        await tick(c, await addTask(c, Difficulty.hard));
      }
      final award = await c
          .read(medicineProvider.notifier)
          .answer(dose(day), DoseAnswer.taken);
      expect(award!.xp, 10);
      expect(await total(), 110);
    });

    test('a failed save gives no XP', () async {
      final c = openApp();
      final t = await addTask(c);
      (store as FakeStore).failWrites = true;
      await expectLater(tick(c, t), throwsException);
      expect(await total(), 0);
    });
  });

  group('doses', () {
    test('only Taken gives XP, once, and undo removes it', () async {
      await saveMedicine();
      final c = openApp();
      final controller = c.read(medicineProvider.notifier);
      expect(await controller.answer(dose(day), DoseAnswer.skipped), isNull);
      await controller.snooze(dose(day));
      expect(await total(), 0);
      expect((await controller.answer(dose(day), DoseAnswer.taken))!.xp, 10);
      expect(
          await controller.answer(dose(day), DoseAnswer.taken,
              at: zone.instant(day, const ClockTime(8, 30))),
          isNull,
          reason: 'only the time was corrected');
      expect(await total(), 10);
      await controller.answer(dose(day), DoseAnswer.skipped);
      expect(await total(), 0);
      await controller.answer(dose(day), DoseAnswer.taken);
      await controller.clear(dose(day));
      expect(await total(), 0);
    });

    test('a dose that was not planned gives none', () async {
      await saveMedicine();
      final award = await openApp()
          .read(medicineProvider.notifier)
          .answer(dose(day, const ClockTime(5, 0)), DoseAnswer.taken);
      expect(award, isNull);
      expect(await total(), 0);
    });

    test('deleting a medicine keeps its XP and streak, with or without history',
        () async {
      await saveMedicine();
      await saveMedicine('n');
      final c = openApp();
      final controller = c.read(medicineProvider.notifier);
      await controller.answer(dose(day), DoseAnswer.taken);
      await controller.answer(dose(day, nine), DoseAnswer.taken);
      await controller.answer(dose(day, eight, 'n'), DoseAnswer.taken);
      await controller.delete('m', withHistory: true);
      await controller.delete('n', withHistory: false);
      expect(await total(), 30);
      expect((await ledger()).streakOn(day), 1);
      expect((store as FakeStore).saved.keys.where((k) => k.startsWith('dose/m')),
          isEmpty);
      expect((store as FakeStore).saved['xp_kept/medicine/m'],
          '{"2026-12-22":20}');
    });

    test('damaged tasks do not stop a dose from being recorded', () async {
      await saveMedicine();
      (store as FakeStore).saved['tasks'] = 'broken';
      final award = await openApp()
          .read(medicineProvider.notifier)
          .answer(dose(day), DoseAnswer.taken);
      expect(award!.xp, 10);
      expect((store as FakeStore).saved['tasks'], 'broken');
    });

    test('damaged XP data does not stop a dose from being recorded', () async {
      await saveMedicine();
      (store as FakeStore).saved['xp_start'] = '[]';
      await openApp()
          .read(medicineProvider.notifier)
          .answer(dose(day), DoseAnswer.taken);
      expect((await MedicineRepository(store).load()).records, hasLength(1));
      expect((store as FakeStore).saved['xp_start'], '[]');
    });
  });

  group('reminder buttons with the app closed', () {
    // As the background code does: its own objects on the same storage.
    DoseService background() => DoseService(
          repository: MedicineRepository(store),
          xp: XpRepository(store),
          platform: FakePhone(),
          clock: instant,
          zone: zone,
        );

    test('Taken gives XP once, Skip and Snooze none', () async {
      await saveMedicine();
      final service = background();
      final morning = [dose(day)];
      await service.answerFromReminder(morning, service.snoozed);
      expect(await total(), 0);
      for (var i = 0; i < 3; i++) {
        await service.answerFromReminder(
            morning, () => service.answered(DoseAnswer.taken));
      }
      expect(await total(), 10);
      await service.answerFromReminder(
          [dose(day, nine)], () => service.answered(DoseAnswer.skipped));
      expect(await total(), 10);

      final c = openApp();
      await c.read(medicineProvider.future);
      expect((await c.read(levelProgressProvider.future)).totalXp, 10);
    });

    test('answers from the app and a button at the same time are both kept',
        () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      store = SharedPreferencesJsonStore();
      await saveMedicine();
      await saveMedicine('n');
      final c = openApp();
      await c.read(medicineProvider.future);
      final tasks = [for (var i = 0; i < 3; i++) await addTask(c)];
      final service = background();
      await Future.wait([
        for (final t in tasks) tick(c, t),
        // The same dose from both sides, and another from each.
        service.answerFromReminder([dose(day), dose(day, eight, 'n')],
            () => service.answered(DoseAnswer.taken)),
        c.read(medicineProvider.notifier).answer(dose(day), DoseAnswer.taken),
        c
            .read(medicineProvider.notifier)
            .answer(dose(day, nine), DoseAnswer.taken),
      ]);
      expect((await ledger()).tasks, hasLength(3));
      expect((await ledger()).doses, hasLength(3));
      expect(await total(), 60);
    });

    test('an open app shows XP from a button after a refresh', () async {
      await saveMedicine();
      final c = openApp();
      c.listen(levelProgressProvider, (_, _) {});
      expect((await c.read(levelProgressProvider.future)).totalXp, 0);
      final service = background();
      await service.answerFromReminder(
          [dose(day)], () => service.answered(DoseAnswer.taken));
      await c.read(medicineProvider.notifier).refresh();
      expect((await c.read(levelProgressProvider.future)).totalXp, 10);
    });
  });

  group('data from before XP', () {
    const oldTasks = '{"version":1,"items":['
        '{"id":"1","title":"Old done","day":"2026-12-22","doneOn":"2026-12-22"},'
        '{"id":"2","title":"Old open","day":"2026-12-22","highlighted":true}]}';
    const oldDose = '{"answer":"taken","at":"2026-12-22T02:20:00.000Z",'
        '"wall":"2026-12-22T08:05:00.000Z"}';

    test('loads unchanged, and old work gives no XP even if ticked again',
        () async {
      await saveMedicine();
      final saved = (store as FakeStore).saved
        ..['tasks'] = oldTasks
        ..['dose/${dose(day)}'] = oldDose;
      final before = {...saved};
      final c = openApp();
      final tasks = await c.read(tasksProvider.future);
      final medicine = await c.read(medicineProvider.future);
      expect((await c.read(levelProgressProvider.future)).totalXp, 0);
      expect({...saved}..remove('xp_start')..remove('streak_log'), before);
      expect([for (final t in tasks) t.difficulty],
          [Difficulty.medium, Difficulty.medium]);
      expect(medicine.records[dose(day)]!.wall, day.at(const ClockTime(8, 5)));

      for (var i = 0; i < 2; i++) {
        await tick(c, tasks[0]);
        expect(await tick(c, tasks[0]), isNull);
      }
      final controller = c.read(medicineProvider.notifier);
      await controller.clear(dose(day));
      expect(await controller.answer(dose(day), DoseAnswer.taken), isNull);
      expect(await controller.answer(dose(day.addDays(-1)), DoseAnswer.taken),
          isNull,
          reason: 'planned before XP began');
      expect(await total(), 0);

      expect((await tick(c, tasks[1]))!.xp, 10);
      expect((await controller.answer(dose(day, nine), DoseAnswer.taken))!.xp,
          10);
    });
  });

  group('levels', () {
    Future<LevelProgress> progress(ProviderContainer c) =>
        c.read(levelProgressProvider.future);

    LevelProgress at(int xp, Set<String> finished,
            {bool checklistRequired = false,
            Map<String, Set<String>> steps = const {}}) =>
        LevelProgress(
            levels: testLevels,
            finished: finished,
            tickedSteps: steps,
            totalXp: xp,
            checklistRequired: checklistRequired);

    /// The same levels without the checklist.
    final noSteps = [
      Level(id: 'a', name: 'Aaa', xp: 30, challenge: 'Do A'),
      ...testLevels.skip(1),
    ];

    test('needs both the XP and the challenge, and keeps extra XP', () {
      expect(at(29, {}).bossOpen, isFalse);
      expect(at(29, {}).xpToGo, 1);
      expect(at(30, {}).bossOpen, isTrue);
      final waiting = at(300, {});
      expect(waiting.current!.id, 'a', reason: 'XP alone is not enough');
      expect(waiting.xpInLevel, 300);
      final second = at(500, {'a'});
      expect(second.current!.id, 'b');
      expect(second.xpInLevel, 470);
      expect(second.bossOpen, isTrue);
      expect(at(5000, {'a', 'b', 'c'}).current, isNull);
      expect(at(5000, {'a', 'b', 'c'}).bossOpen, isFalse);
    });

    test('unticking work later never takes a level away', () {
      final p = at(10, {'a'});
      expect(p.current!.id, 'b');
      expect(p.xpInLevel, 0);
      expect(p.xpToGo, 230);
    });

    test('one setting makes the checklist required', () {
      bool open(Set<String> ticked) => at(30, {},
          checklistRequired: true, steps: {'a': ticked}).bossOpen;
      expect(open({'s1'}), isFalse);
      expect(open({'s1', 's2'}), isTrue);
      expect(at(270, {'a'}, checklistRequired: true).bossOpen, isTrue,
          reason: 'a level without steps');
    });

    test('the starter levels are complete', () {
      expect(levels, hasLength(10));
      expect({for (final l in levels) l.id}, hasLength(10));
      for (final l in levels) {
        expect(l.xp, greaterThan(0));
        expect(l.steps, isNotEmpty);
        for (final r in l.resources) {
          final link = Uri.parse(r.url);
          expect(link.scheme, 'https');
          expect(link.host, isNotEmpty);
        }
        expect({for (final s in l.steps) s.id}, hasLength(l.steps.length));
      }
    });

    test('the web path is in place, with XP needs and ids as before', () {
      expect([for (final l in levels) l.id],
          [for (var i = 1; i <= 10; i++) 'level-$i']);
      expect([for (final l in levels) l.xp],
          [150, 350, 400, 450, 500, 550, 600, 700, 800, 900]);
      expect([for (final l in levels) l.steps.length].take(5), [8, 6, 4, 8, 7]);
      expect([for (final l in levels) l.resources.length],
          [1, 1, 2, 2, 1, 0, 0, 0, 0, 0]);
    });

    test('ticks and progress saved with the old examples are safe', () async {
      const old = '{"version":1,'
          '"challenges":{"level-1":{"day":"2026-12-22","xp":200}},'
          '"steps":{"level-1":["Pick one tiny idea"],'
          '"level-2":["Choose the easiest one","Find out what it needs"]}}';
      (store as FakeStore).saved['levels'] = old;
      final c = openApp(levels);
      final p = await progress(c);
      expect(p.current!.id, 'level-2');
      expect(p.totalXp, 200);
      for (final l in levels.take(5)) {
        expect(l.steps.where((s) => p.isTicked(l, s)), isEmpty, reason: l.id);
      }
      expect((store as FakeStore).saved['levels'], old);

      await c
          .read(savedLevelsProvider.notifier)
          .setStep('level-2', 'props', ticked: true);
      final next = await progress(openApp(levels));
      expect([
        for (final s in levels[1].steps)
          if (next.isTicked(levels[1], s)) s.text,
      ], ['Props']);
      expect(next.current!.id, 'level-2');
      expect(next.totalXp, 240);
    });

    Future<ProviderContainer> withXp30() async {
      final c = openApp(noSteps);
      for (var i = 0; i < 3; i++) {
        await tick(c, await addTask(c));
      }
      return c;
    }

    test('a challenge gives 200 XP once, and is still done after a restart',
        () async {
      final c = await withXp30();
      final controller = c.read(savedLevelsProvider.notifier);
      expect(await controller.beatBoss('b'), isNull);
      final given = await Future.wait(
          [controller.beatBoss('a'), controller.beatBoss('a')]);
      expect([for (final a in given) a?.xp], [200, null]);
      final p = await progress(openApp(noSteps));
      expect(p.current!.id, 'b');
      expect(p.totalXp, 230);
      expect(p.xpInLevel, 200);
    });

    test('undoing a challenge goes back one level and keeps other XP',
        () async {
      final c = await withXp30();
      final controller = c.read(savedLevelsProvider.notifier);
      await controller.beatBoss('a');
      await tick(c, await addTask(c));
      await controller.beatBoss('b');
      expect((await progress(c)).current!.id, 'c');
      expect(await controller.undoBoss('a'), isFalse,
          reason: 'a later level is finished');
      expect(await controller.undoBoss('b'), isTrue);
      expect(await controller.undoBoss('a'), isTrue);
      final p = await progress(c);
      expect(p.current!.id, 'a');
      expect(p.totalXp, 40);
      expect(p.bossOpen, isTrue);
    });

    test('a step gives 40 XP once, and undo takes back exactly that', () async {
      final c = openApp();
      final controller = c.read(savedLevelsProvider.notifier);
      final given = await Future.wait([
        controller.setStep('a', 's1', ticked: true),
        controller.setStep('a', 's1', ticked: true),
      ]);
      expect([for (final a in given) a?.xp], [40, null]);
      await controller.setStep('a', 's2', ticked: true);
      await controller.setStep('a', 's1', ticked: false);
      final p = await progress(openApp());
      expect(p.isTicked(testLevels[0], testLevels[0].steps[0]), isFalse);
      expect(p.isTicked(testLevels[0], testLevels[0].steps[1]), isTrue);
      expect(p.totalXp, 40);
      await controller.setStep('a', 's1', ticked: true);
      expect((await progress(c)).totalXp, 80);
      expect((await ledger()).xpOn(day), 80);
    });

    test('step XP has no bonus or limit, and counts for the streak', () async {
      final c = openApp();
      await tick(c, await addTask(c));
      clockTo(day.addDays(1), 9);
      c.invalidate(todayProvider);
      final step = await c
          .read(savedLevelsProvider.notifier)
          .setStep('a', 's1', ticked: true);
      expect(step!.xp, 40, reason: 'no 5% bonus');
      final l = await ledger();
      expect(l.streakOn(day.addDays(1)), 2);
      expect(l.isActiveOn(day.addDays(1)), isTrue);
      expect(l.limitedXpOn(day.addDays(1)), 0);
    });

    test('steps ticked before this update stay ticked and never give XP',
        () async {
      const old = '{"version":1,"challenges":{},"steps":{"a":["s1"]}}';
      (store as FakeStore).saved['levels'] = old;
      final c = openApp();
      final p = await progress(c);
      expect(p.stepsDone, 1);
      expect(p.totalXp, 0);
      expect((await ledger()).streakOn(day), 0);
      expect((store as FakeStore).saved['levels'], old);

      final controller = c.read(savedLevelsProvider.notifier);
      for (var i = 0; i < 2; i++) {
        await controller.setStep('a', 's1', ticked: false);
        expect(await controller.setStep('a', 's1', ticked: true), isNull);
      }
      expect((await controller.setStep('a', 's2', ticked: true))!.xp, 40);
      expect((await progress(openApp())).totalXp, 40);
    });

    test('the boss needs every step, and unticking one locks it again',
        () async {
      final c = openApp();
      final controller = c.read(savedLevelsProvider.notifier);
      await controller.setStep('a', 's1', ticked: true);
      var p = await progress(c);
      expect((p.xpToGo, p.stepsToGo, p.bossOpen), (0, 1, false));
      expect(await controller.beatBoss('a'), isNull);

      await controller.setStep('a', 's2', ticked: true);
      expect((await progress(c)).bossOpen, isTrue);
      await controller.setStep('a', 's1', ticked: false);
      expect((await progress(c)).bossOpen, isFalse);
      expect(await controller.beatBoss('a'), isNull);

      await controller.setStep('a', 's1', ticked: true);
      expect((await controller.beatBoss('a'))!.xp, 200);
      p = await progress(openApp());
      expect(p.current!.id, 'b');
      expect(p.totalXp, 280);
      await controller.setStep('a', 's1', ticked: false);
      p = await progress(c);
      expect(p.current!.id, 'b', reason: 'a beaten boss stays beaten');
      expect(p.totalXp, 280);
    });

    test('a boss beaten before this update stays beaten without its steps',
        () async {
      (store as FakeStore).saved['levels'] = '{"version":1,"challenges":'
          '{"a":{"day":"2026-12-22","xp":200}},"steps":{"a":["s1"]}}';
      final p = await progress(openApp());
      expect(p.current!.id, 'b');
      expect(p.totalXp, 200);
    });

    test('damaged level data does not stop a task or dose', () async {
      await saveMedicine();
      (store as FakeStore).saved['levels'] = 'broken';
      final c = openApp();
      expect((await tick(c, await addTask(c)))!.xp, 10);
      expect(
          (await c
                  .read(medicineProvider.notifier)
                  .answer(dose(day), DoseAnswer.taken))!
              .xp,
          10);
      expect((store as FakeStore).saved['levels'], 'broken');
    });

    test('a tick stays with its step when steps are moved, reworded or removed',
        () async {
      await openApp()
          .read(savedLevelsProvider.notifier)
          .setStep('a', 's2', ticked: true);
      const changed = Level(id: 'a', name: 'Aaa', xp: 30, challenge: 'Do A',
          steps: [LevelStep('s2', 'New words'), LevelStep('s3', 'Extra')]);
      final p = await progress(openApp([changed]));
      expect([for (final s in changed.steps) p.isTicked(changed, s)],
          [true, false]);
    });

    test('damaged level data is reported and never overwritten', () async {
      for (final text in ['[1]', '{"version":2}', '{"version":1}', '{']) {
        store = FakeStore()..saved['levels'] = text;
        await expectLater(
            openApp()
                .read(savedLevelsProvider.notifier)
                .setStep('a', 's1', ticked: true),
            throwsFormatException,
            reason: text);
        expect((store as FakeStore).saved['levels'], text);
      }
    });
  });

  group('screens', () {
    Future<void> show(
      WidgetTester tester, {
      List<Level> list = testLevels,
      double width = 360, // a small phone
      double height = 2400, // tall, so that everything is built
    }) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: openApp(list), child: const LifeTrackApp()));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    /// The Skill Tree only builds what is near the visible part.
    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(finder, 120,
          scrollable: find
              .descendant(
                  of: find.byType(SkillTreeScreen), matching: find.byType(Scrollable))
              .first);
      await tester.pumpAndSettle();
    }

    testWidgets('one line still adds a medium task, and hard is two taps',
        (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextField), 'Quick');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Quick'));
      expect(find.text('+10 XP'), findsOneWidget);

      await tap(tester, find.byTooltip('Choose how hard it is'));
      await tap(tester, find.text('Hard, 20 XP'));
      await tester.enterText(find.byType(TextField), 'Big');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Hard'), findsNothing, reason: 'back to the default');
      await tap(tester, find.text('Big'));
      expect(find.text('+20 XP'), findsOneWidget);
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect(find.text('+20 XP'), findsNothing);
      expect(await total(), 10);
    });

    testWidgets('the difficulty can be changed while editing', (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextField), 'Thing');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Edit to-do'));
      await tap(
          tester,
          find.descendant(
              of: find.byType(AlertDialog), matching: find.text('Medium')));
      await tap(tester, find.text('Easy, 5 XP'));
      await tap(tester, find.text('Save'));
      await tap(tester, find.text('Thing'));
      expect(find.text('+5 XP'), findsOneWidget);
    });

    testWidgets('says kindly when the daily limit is reached', (tester) async {
      await show(tester);
      for (var i = 0; i < 6; i++) {
        await tap(tester, find.byTooltip('Choose how hard it is'));
        await tap(tester, find.text('Hard, 20 XP'));
        await tester.enterText(find.byType(TextField), 'Job $i');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        await tap(tester, find.text('Job $i'));
        if (i == 4) expect(find.textContaining('Great work!'), findsOneWidget);
      }
      expect(find.textContaining('still counts for your streak'), findsOneWidget);
    });

    testWidgets('a level can be finished and undone, with and without steps',
        (tester) async {
      await show(tester);
      for (final name in ['One', 'Two']) {
        await tap(tester, find.byTooltip('Choose how hard it is'));
        await tap(tester, find.text('Hard, 20 XP'));
        await tester.enterText(find.byType(TextField), name);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        await tap(tester, find.text(name));
      }
      await tap(tester, find.text('Skill Tree').last);
      expect(find.text('30 of 30 XP'), findsOneWidget);
      expect(find.text('10 extra XP saved for the next level'), findsOneWidget);
      expect(find.text('1 day streak'), findsOneWidget);
      final beat = find.widgetWithText(FilledButton, 'Mark as beaten');
      expect(find.text('Locked: 2 steps to go'), findsOneWidget);
      expect(beat, findsNothing);

      await tap(tester, find.text('Step one'));
      expect(find.text('+40 XP'), findsOneWidget);
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect(find.text('Locked: 2 steps to go'), findsOneWidget);
      await tap(tester, find.text('Step one'));
      expect(find.text('Locked: 1 step to go'), findsOneWidget);
      await tap(tester, find.text('Step two'));
      await tap(tester, beat);
      expect(find.text('Level up!'), findsOneWidget);
      await tester.tap(find.text("Let's go"));
      await tester.pumpAndSettle();
      expect(find.textContaining('Level 2 unlocked: Bbb'), findsOneWidget);
      expect(find.text('Bbb'), findsOneWidget);
      expect(find.text('Steps to the boss'), findsNothing);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(TextButton, 'Undo'));
      expect(find.text('Aaa'), findsOneWidget);
      expect(find.text('120 XP in total'), findsOneWidget);
    });

    testWidgets('learning links open, and a failure shows the address',
        (tester) async {
      final opened = <String>[];
      openLink = (link) async {
        opened.add('$link');
        if (opened.length == 2) return false;
        if (opened.length == 3) throw Exception('no browser');
        return true;
      };
      await show(tester, list: levels, width: 320, height: 740);
      await tap(tester, find.text('Skill Tree').last);
      for (final step in levels.first.steps) {
        await scrollTo(tester, find.text(step.text));
        await tap(tester, find.text(step.text));
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 6)); // the last "+40 XP"
      await tester.pumpAndSettle();
      final link = find.text('javascript.info');
      await scrollTo(tester, link);
      await tap(tester, link);
      expect(find.byType(SnackBar), findsNothing);
      for (var i = 0; i < 2; i++) {
        await tap(tester, link);
        expect(find.textContaining("link couldn't be opened"), findsOneWidget);
        await tester.pump(const Duration(seconds: 11));
        await tester.pumpAndSettle();
      }
      expect(opened, List.filled(3, 'https://javascript.info'));
    });

    testWidgets('every level fits a narrow phone, with or without links',
        (tester) async {
      for (var i = 0; i < levels.length; i++) {
        store = FakeStore();
        await store.write('levels', {
          'version': 1,
          'challenges': {
            for (final l in levels.take(i))
              l.id: {'day': '2026-12-22', 'xp': 200},
          },
          'steps': <String, Object?>{},
        });
        await tester.pumpWidget(const SizedBox());
        await show(tester, list: levels, width: 320, height: 740);
        await tap(tester, find.text('Skill Tree').last);
        expect(find.text(levels[i].name), findsOneWidget);
        for (final s in levels[i].steps) {
          await scrollTo(tester, find.text(s.text));
        }
        if (levels[i].resources.isNotEmpty) {
          await scrollTo(tester, find.text(levels[i].resources.last.label));
        } else {
          expect(find.text('Where to learn'), findsNothing);
        }
        await scrollTo(
            tester,
            i == 0
                ? find.text('Coming up')
                : find.text('Level $i boss beaten'));
        expect(tester.takeException(), isNull, reason: levels[i].name);
      }
    });

    testWidgets('unreadable data shows a message instead of a wrong level',
        (tester) async {
      (store as FakeStore).saved['levels'] = 'broken';
      await show(tester);
      await tap(tester, find.text('Skill Tree').last);
      expect(find.textContaining("saved XP couldn't be opened"), findsOneWidget);
    });
  });
}
