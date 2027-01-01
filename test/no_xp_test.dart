import 'dart:convert';

import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/levels.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/xp_config.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/missions.dart';
import 'package:flutter_application_1/skills/skill_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// The app as it is while XP and bosses are switched off.
void main() {
  final today = Day(2026, 12, 23);
  late FakeStore store;

  setUp(() => store = FakeStore());

  Map<String, Object?> award(Day day, int xp) => {'day': '$day', 'xp': xp};

  Map<String, Object?> skill(String id, String name, List<String> steps,
          {int done = 0}) =>
      {
        'id': id,
        'name': name,
        'levels': [
          [
            for (final (i, s) in steps.indexed)
              {
                'id': '$i',
                'text': s,
                'challenge': false,
                if (i < done) 'award': award(today.addDays(-1), 40),
              },
          ],
        ],
        'resources': <Object>[],
      };

  /// What someone who used XP, bosses and the old courses has saved.
  Future<void> saveOldData() async {
    await store.write('tasks', {
      'version': 1,
      'items': [
        {'id': 'a', 'title': 'Buy rice', 'day': '$today'},
        {
          'id': 'b',
          'title': 'Laundry',
          'day': '$today',
          'doneOn': '$today',
          'award': award(today, 10),
        },
      ],
    });
    await store.write('levels', {
      'version': 1,
      'challenges': {levels.first.id: award(today.addDays(-2), 200)},
      'steps': {
        levels.first.id: [for (final s in levels.first.steps) s.id],
      },
      'stepAwards': {
        levels.first.id: {
          for (final s in levels.first.steps)
            s.id: award(today.addDays(-3), 40),
        },
      },
      'checklists': [levels.first.id],
    });
    await store.write('skills', {
      'version': 1,
      'skills': [
        skill('s', 'Guitar', ['Chords', 'Strumming', 'A song'], done: 1),
      ],
      'kept': <String, Object>{},
    });
    final workout = {
      'id': 'w',
      'name': 'Push',
      'exercises': [
        {'name': 'x', 'sets': 1, 'amount': 1},
      ],
    };
    await store.write('forge', {
      'version': 1,
      'workouts': [workout],
      'once': [
        {'id': 'o', 'workout': 'w', 'day': '$today'},
      ],
    });
  }

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Size size = const Size(390, 4000),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(retry: (_, _) => null, overrides: [
      jsonStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 15)),
      reminderPlatformProvider.overrideWithValue(FakePhone()),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) => tap(
      tester,
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text(name)));

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  test('the switch is off', () {
    expect(xpAndBossesOn, isFalse);
    expect(ProviderContainer().read(xpOnProvider), isFalse);
  });

  testWidgets('no screen says anything about XP, bosses or the old courses',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await saveOldData();
    await open(tester);
    final words = RegExp(
      [
        r'\bXP\b', 'boss', 'level up', 'mission day', r'\blevel \d', //
        r'extra \d+%',
        for (final l in levels) ...[
          RegExp.escape(l.name),
          if (l.title.isNotEmpty) RegExp.escape(l.title),
        ],
      ].join('|'),
      caseSensitive: false,
    );
    void check(String screen) {
      final found = [
        for (final w in find
            .textContaining(words, findRichText: true, skipOffstage: false)
            .evaluate())
          w.widget,
        for (final w in find.bySemanticsLabel(words).evaluate()) w.widget,
        for (final w in tester.widgetList<Tooltip>(
            find.byType(Tooltip, skipOffstage: false)))
          if (words.hasMatch(w.message ?? '')) w,
      ];
      expect(found, isEmpty, reason: screen);
      expect(tester.takeException(), isNull, reason: screen);
    }

    check('Today');
    await tap(tester, find.widgetWithText(TaskCard, 'Buy rice'));
    expect(find.text('Done!'), findsWidgets);
    check('a finished to-do');
    await tap(tester, find.text('Drink water'));
    check('a finished quest');
    await tap(tester, find.byTooltip('Edit to-do').first);
    check('editing a to-do');
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.byTooltip('Edit daily quests'));
    check('quests');
    await back(tester);
    await tap(tester, find.text('Weekly recap'));
    expect(find.text('Things done'), findsOneWidget);
    check('recap');
    await tap(tester, find.byTooltip('Earlier week'));
    check('recap of last week');
    await back(tester);
    await tap(tester, find.byTooltip(RegExp('left today')));
    check('the bell');
    await back(tester);

    await tap(tester, find.text('Start'));
    await tap(tester, find.text('Finish'));
    expect(find.text('Stop this workout?'), findsOneWidget);
    check('stopping a workout');
    await tap(tester, find.text('Keep going'));
    await tap(tester, find.text('Set 1'));
    await tap(tester, find.text('Finish workout'));
    expect(find.text('Workout done!'), findsOneWidget);
    check('a finished workout');

    await tab(tester, 'The Forge');
    check('The Forge');
    await tap(tester, find.widgetWithText(FilledButton, 'Start'));
    await tap(tester, find.text('Save'));
    await tap(tester, find.widgetWithText(FilledButton, 'Done'));
    await tap(tester, find.text('+10'));
    check('a pushup record');
    await tap(tester, find.text('Pushups').first);
    check('pushups');
    await back(tester);
    await tab(tester, 'Calendar');
    check('month');
    await tap(tester, find.text('Year'));
    check('year');
    // The boss was the only thing on this day.
    await tap(tester, find.byKey(ValueKey('grid-${today.addDays(-2)}')));
    expect(find.text('Nothing recorded on this day'), findsOneWidget);
    check('a day with a boss');

    await tab(tester, 'Skill Tree');
    check('Skill Tree');
    await tap(tester, find.text('Guitar'));
    check('a skill');
    await tap(tester, find.text('Strumming'));
    check('a ticked step');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Edit skill'));
    check('editing a skill');
    await back(tester);
    await back(tester);
    await tap(tester, find.text('Add a skill'));
    check('adding a skill');
    await tap(tester, find.text('Add from a file instead'));
    check('adding from a file');
    await back(tester);
    await back(tester);

    await tab(tester, 'Today');
    await tap(tester, find.byTooltip('Your profile'));
    check('profile');
    await tap(tester, find.text('Medicine and reminders'));
    check('medicine');
    semantics.dispose();
  });

  testWidgets('old XP, bosses and ticks stay saved, and XP goes on quietly',
      (tester) async {
    await saveOldData();
    final before = store.saved['levels'];
    final total = (await XpRepository(store).load()).total;
    final c = await open(tester);
    for (final name in ['Calendar', 'The Forge', 'Skill Tree', 'Today']) {
      await tab(tester, name);
    }
    await tap(tester, find.widgetWithText(TaskCard, 'Buy rice'));
    expect(store.saved['levels'], before);
    expect((await c.read(savedLevelsProvider.future)).challenges,
        contains(levels.first.id));
    expect((await XpRepository(store).load()).total, greaterThan(total));
  });

  testWidgets('the Skill Tree has only own skills, and none at first',
      (tester) async {
    await open(tester);
    await tab(tester, 'Skill Tree');
    expect(find.text('What do you want to learn?'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add a skill'), findsOneWidget);

    await saveOldData();
    await open(tester);
    await tab(tester, 'Skill Tree');
    expect(find.text('Guitar'), findsOneWidget);
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.text('Add a skill'), findsOneWidget);
    expect(find.text(levels.first.name), findsNothing);
    expect((await SavedSkills.load(store)).skills.single.name, 'Guitar');
  });

  testWidgets('unreadable skills are said and never overwritten',
      (tester) async {
    store.saved['skills'] = 'broken';
    await open(tester);
    expect(find.textContaining("saved skills couldn't be opened"),
        findsOneWidget);
    expect(find.text('No to-dos yet. Add one'), findsOneWidget);
    await tab(tester, 'Skill Tree');
    expect(find.textContaining("saved skills couldn't be opened"),
        findsOneWidget);
    expect(find.text('Add a skill'), findsNothing);
    expect(store.saved['skills'], 'broken');
  });

  group('Today', () {
    testWidgets('has to-dos, the workout and skill steps in three groups',
        (tester) async {
      await saveOldData();
      await open(tester);
      final order = [
        for (final text in [
          'To-dos', 'Buy rice', 'Workout', 'Push', 'Strumming', 'Daily quests', //
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(order, [...order]..sort());
      expect(find.text('A song'), findsNothing, reason: 'only the next step');
      expect(find.text('Chords'), findsNothing, reason: 'ticked yesterday');

      // Each can be done from here, and nothing is there twice.
      await tap(tester, find.text('Buy rice'));
      expect(find.text('2 of 2 done'), findsOneWidget);
      await tap(tester, find.text('Strumming'));
      expect(find.text('A song'), findsOneWidget);
      expect(find.text('Strumming'), findsOneWidget);
      var saved = (await SavedSkills.load(store)).skills.single;
      expect(saved.done, 2);
      await tap(
          tester,
          find.descendant(
              of: find.byKey(const ValueKey('done-s-1')),
              matching: find.text('Undo')));
      saved = (await SavedSkills.load(store)).skills.single;
      expect(saved.done, 1);
      await tap(tester, find.text('Start'));
      expect(find.text('0 of 1 sets done'), findsOneWidget);
    });

    testWidgets('an empty group is one line that adds something',
        (tester) async {
      await open(tester);
      expect(find.text('Plan a workout'), findsOneWidget);
      await tap(tester, find.text('No skills yet. Add one'));
      expect(find.widgetWithText(AppBar, 'Add a skill'), findsOneWidget);
      await back(tester);
      await tap(tester, find.text('No to-dos yet. Add one'));
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('shows a few skills, with a way to all of them',
        (tester) async {
      await store.write('skills', {
        'version': 1,
        'skills': [
          for (var i = 0; i < 5; i++) skill('$i', 'Skill $i', ['First of $i']),
        ],
        'kept': <String, Object>{},
      });
      await open(tester);
      expect(find.textContaining('First of'), findsNWidgets(3));
      await tap(tester, find.text('See all skills'));
      expect(find.text('Skill 4'), findsOneWidget);
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      await saveOldData();
      for (final scale in [1.0, 1.5, 2.0]) {
        await open(tester, size: const Size(320, 6000), textScale: scale);
        expect(tester.takeException(), isNull, reason: 'Today $scale');
        await tap(tester, find.byTooltip('Your profile'));
        expect(tester.takeException(), isNull, reason: 'profile $scale');
        await back(tester);
        await tap(tester, find.text('Weekly recap'));
        expect(tester.takeException(), isNull, reason: 'recap $scale');
      }
    });
  });

  test('the saved data is as the app wrote it before', () async {
    await saveOldData();
    final skills = await SavedSkills.load(store);
    final before = jsonDecode(store.saved['skills']!);
    await skills.save(store);
    expect(jsonDecode(store.saved['skills']!), before);
  });
}
