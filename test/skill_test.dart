import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/xp_config.dart';
import 'package:flutter_application_1/levels/xp_repository.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/skills/skill.dart';
import 'package:flutter_application_1/skills/skill_file.dart';
import 'package:flutter_application_1/skills/skill_files.dart';
import 'package:flutter_application_1/skills/skill_planner.dart';
import 'package:flutter_application_1/skills/skill_repository.dart';
import 'package:flutter_application_1/skills/skills_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

class FakeFiles implements SkillFiles {
  ({String name, String text})? next;
  Object? error;
  final saved = <String, String>{};

  @override
  Future<({String name, String text})?> open() async {
    if (error case final error?) throw error;
    return next;
  }

  @override
  Future<bool> save(String name, String text) async {
    if (error case final error?) throw error;
    saved[name] = text;
    return true;
  }
}

Skill plan(String text, {String? file}) =>
    planSkill(parseSkillFile(text, fileName: file), id: 'x');

List<String> texts(Iterable<SkillItem> items) => [for (final i in items) i.text];

void main() {
  final template = File(skillTemplate).readAsStringSync();
  final example = File(skillExample).readAsStringSync();

  String fill({
    String name = '',
    String topics = '',
    String challenges = '',
    String levels = '',
    String links = '',
  }) {
    final answers = [name, topics, challenges, levels, links];
    return const LineSplitter().convert(template).map((line) {
      final number = RegExp(r'^(\d)\. ').firstMatch(line)?[1];
      return number == null
          ? line
          : '$line\n${answers[int.parse(number) - 1]}';
    }).join('\n');
  }

  Matcher problem(String part) => throwsA(isA<SkillFileProblem>()
      .having((p) => p.message, 'message', contains(part)));

  group('the file', () {
    test('an empty question file says what is missing', () {
      expect(() => parseSkillFile(template), problem('name of the skill'));
      expect(() => parseSkillFile(fill(name: 'Chess')),
          problem('no topics or challenges'));
      expect(() => parseSkillFile(''), problem('name of the skill'));
    });

    test('all answers are read', () {
      final a = parseSkillFile(fill(
        name: 'Web design',
        topics: '- Links\n2. Colour\n* [ ] Type\n\ncolour.\nC#\nC++\nC',
        challenges: 'Make a page (HARD)\nDraw a logo [easy]\nCopy a site',
        levels: '3 levels',
        links: 'MDN: https://developer.mozilla.org/x\n'
            'https://web.dev\na book at home',
      ));
      expect(a.name, 'Web design');
      expect(a.topics, ['Links', 'Colour', 'Type', 'C#', 'C++', 'C'],
          reason: 'a repeated topic counts once');
      expect(a.challenges, [
        (text: 'Make a page', size: ChallengeSize.hard),
        (text: 'Draw a logo', size: ChallengeSize.easy),
        (text: 'Copy a site', size: null),
      ]);
      expect(a.levels, 3);
      expect([for (final r in a.resources) (r.label, r.url)], [
        ('MDN', 'https://developer.mozilla.org/x'),
        ('web.dev', 'https://web.dev'),
      ]);
    });

    test('short headings and a plain list of topics work too', () {
      final a = parseSkillFile(
          'Skill: Chess\r\n## Topics:\r\n- Pins\r\n- Forks\r\nLevels: 2\r\n'
          'Challenges:\r\nWin a game');
      expect((a.name, a.topics.length, a.levels), ('Chess', 2, 2));
      final list = parseSkillFile('Pins\n\nForks\n', fileName: 'my_chess.txt');
      expect((list.name, list.topics.length), ('my chess', 2));
    });

    test('limits are explained', () {
      expect(() => parseSkillFile(fill(name: 'A', topics: 'b', levels: '99')),
          problem('from 1 to 20'));
      expect(() => parseSkillFile(fill(name: 'A', topics: 'b', levels: 'many')),
          problem('from 1 to 20'));
      expect(() => parseSkillFile(fill(name: 'A', topics: 'x' * 400)),
          problem('very long'));
      expect(
          () => parseSkillFile(fill(
              name: 'A', topics: [for (var i = 0; i < 501; i++) 't$i'].join('\n'))),
          problem('more than 500'));
    });

    test('text from any editor is read, and other files are refused', () {
      const text = 'Skill: गितार é';
      List<int> utf16(Endian endian) => [
            for (final c in '\uFEFF$text'.codeUnits)
              ...(ByteData(2)..setUint16(0, c, endian)).buffer.asUint8List(),
          ];
      for (final bytes in [
        utf8.encode(text),
        [0xEF, 0xBB, 0xBF, ...utf8.encode(text)],
        utf16(Endian.little),
        utf16(Endian.big),
      ]) {
        expect(readSkillText(Uint8List.fromList(bytes)), text);
      }
      for (final bytes in [
        latin1.encode('PK\u0003\u0004 docx'),
        latin1.encode('%PDF-1.7'),
        [1, 0, 2],
      ]) {
        expect(() => readSkillText(Uint8List.fromList(bytes)),
            problem('plain text'));
      }
      expect(() => readSkillText(Uint8List(mostSkillBytes + 1)),
          problem('too big'));
    });
  });

  group('the levels', () {
    test('the example goes from easy to hard', () {
      final skill = plan(example);
      expect(skill.name, 'Guitar');
      expect(skill.levels.length, 4);
      expect(skill.resources.single.label, 'JustinGuitar');
      int levelOf(String start) => skill.levels.indexWhere(
          (l) => l.items.any((i) => i.isChallenge && i.text.startsWith(start)));
      expect(levelOf('Tune the guitar'), 0);
      expect(levelOf('Play one song'), inInclusiveRange(1, 2));
      expect(levelOf('Play a riff'), greaterThanOrEqualTo(1));
      expect(levelOf('Play a song with barre'), 3);
      expect(levelOf('Work out a simple'), 3);
    });

    test('a challenge never comes before a topic it names', () {
      final skill = plan('Skill: A\nTopics:\nPins\nForks\nTraps\nEndgames\n'
          'Levels: 4\nChallenges:\nWin an endgame (easy)\nUse two pins (hard)');
      final last = skill.levels.last;
      expect(texts(last.topics), ['Endgames']);
      expect(texts(last.challenges), contains('Win an endgame'));
    });

    test('nothing is lost, and no level is empty, for any size', () {
      for (var t = 0; t <= 30; t++) {
        for (var c = 0; c <= 12; c++) {
          for (final levels in [null, 1, 3, 20]) {
            if (t + c == 0) continue;
            final skill = planSkill(
              SkillAnswers(
                name: 'A',
                topics: [for (var i = 0; i < t; i++) 'topic$i'],
                challenges: [
                  for (var i = 0; i < c; i++)
                    (
                      text: i.isEven ? 'do topic${i * 2}' : 'do $i',
                      size: i % 3 == 0 ? ChallengeSize.values[i % 2] : null,
                    ),
                ],
                levels: levels,
              ),
              id: 'x',
            );
            final why = '$t topics, $c challenges, $levels levels';
            expect(
                texts(skill.items.where((i) => !i.isChallenge)),
                [for (var i = 0; i < t; i++) 'topic$i'],
                reason: why);
            expect(skill.items.where((i) => i.text.startsWith('do ')).length, c,
                reason: why);
            expect(skill.levels.every((l) => l.challenges.isNotEmpty), isTrue,
                reason: why);
            expect({for (final i in skill.items) i.id}.length, skill.total);
            if (levels != null) {
              expect(skill.levels.length, lessThanOrEqualTo(levels));
            }
          }
        }
      }
    });
  });

  group('in the app', () {
    final day = Day(2026, 12, 23);
    late FakeStore store;
    late FakeFiles files;

    setUp(() {
      store = FakeStore();
      files = FakeFiles();
      // A file that another test loaded would never finish loading here.
      rootBundle.clear();
    });

    ProviderContainer container() {
      final c = ProviderContainer(retry: (_, _) => null, overrides: [
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 9)),
        skillFilesProvider.overrideWithValue(files),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<int> total() async => (await XpRepository(store).load()).total;

    const small = 'Skill: Chess\nTopics:\nPins\nForks\nChallenges:\n'
        'Win (easy)\nWin twice (hard)\nLevels: 2';

    test('ticking gives XP once and opens the next level', () async {
      final c = container();
      final skills = c.read(skillsProvider.notifier);
      final id = await skills.add(plan(small));
      Skill now() => c.read(skillsProvider).requireValue.find(id)!;
      String item(String text) =>
          now().items.firstWhere((i) => i.text == text).id;

      expect(await skills.setDone(id, item('Forks'), done: true), isNull,
          reason: 'level 2 is locked');
      final award = await skills.setDone(id, item('Pins'), done: true);
      expect((award!.day, award.xp), (day, skillTopicXp));
      expect(await skills.setDone(id, item('Pins'), done: true), isNull);
      await skills.setDone(id, item('Win'), done: true);
      expect(now().index, 1);
      expect(await total(), skillTopicXp + skillChallengeXp);
      final ledger = await c.read(xpLedgerProvider.future);
      expect(ledger.isActiveOn(day), isTrue);
      expect(ledger.activityByDay[day]!.summary, '2 learning steps');

      await skills.setDone(id, item('Win'), done: false);
      expect(now().index, 0);
      expect(await total(), skillTopicXp);
      // It is the same after the app was closed.
      final again = await container().read(skillsProvider.future);
      expect(again.find(id)!.done, 1);
    });

    test('an update keeps ticks, and removing keeps XP, with undo', () async {
      final c = container();
      final skills = c.read(skillsProvider.notifier);
      final id = await skills.add(plan(small));
      for (final i in c.read(skillsProvider).requireValue.skills.single
          .levels.first.items) {
        await skills.setDone(id, i.id, done: true);
      }
      final xp = await total();
      expect(
          await skills.add(plan(
              'Skill: CHESS\nTopics:\nOpenings\npins\nChallenges:\nWin twice')),
          id);
      final updated = c.read(skillsProvider).requireValue.skills.single;
      expect(texts(updated.items.where((i) => i.isDone)), ['pins']);
      expect(await total(), xp, reason: '"Win" is gone but its XP stays');

      final undo = await skills.remove(id);
      expect(c.read(skillsProvider).requireValue.skills, isEmpty);
      expect(await total(), xp);
      await undo();
      await undo();
      expect(c.read(skillsProvider).requireValue.skills.single.done, 1);
      expect(await total(), xp);
    });

    test('damaged skills are never overwritten', () async {
      store.saved['skills'] = '{"version":1,"skills":4}';
      await expectLater(container().read(skillsProvider.notifier).add(plan(small)),
          throwsFormatException);
      expect(store.saved['skills'], '{"version":1,"skills":4}');
    });

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(390, 3000),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container(), child: const LifeTrackApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skill Tree').last);
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('from the question file to a finished level', (tester) async {
      await open(tester);
      await tap(tester, find.text('Add a skill'));
      await tap(tester, find.text('Add from a file instead'));
      await tap(tester, find.text('Save question file'));
      expect(files.saved, {'my-skill.txt': template});
      await tap(tester, find.text('See an example'));
      expect(find.textContaining('Fingerpicking'), findsOneWidget);
      await tap(tester, find.text('Close'));

      files.next = (name: 'chess.txt', text: small);
      await tap(tester, find.text('Choose my file'));
      expect(find.text('2 levels, 2 topics, 2 challenges'), findsOneWidget);
      expect(store.saved['skills'], isNull, reason: 'only after Add skill');
      await tap(tester, find.widgetWithText(FilledButton, 'Add skill'));

      expect(find.widgetWithText(AppBar, 'Chess'), findsOneWidget);
      await tap(tester, find.text('Pins'));
      await tap(tester, find.text('Win'));
      expect(find.text('Level 2 of Chess is open!'), findsOneWidget);
      expect(find.text('Forks'), findsOneWidget, reason: 'it opened');

      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Remove skill'));
      expect(find.text('Chess'), findsNothing);
      await tap(tester, find.widgetWithText(SnackBarAction, 'Undo'));
      expect(find.text('Level 2 of 2, 2 of 4 done'), findsOneWidget);
    });

    testWidgets('problems can be put right without a file', (tester) async {
      await open(tester);
      await tap(tester, find.text('Add a skill'));
      await tap(tester, find.text('Add from a file instead'));
      await tap(tester, find.text('Choose my file')); // chose nothing
      files.error = const SkillFileProblem('Not text');
      await tap(tester, find.text('Choose my file'));
      expect(find.text('Not text'), findsOneWidget);
      files.error = Exception('no');
      await tap(tester, find.text('Choose my file'));
      expect(find.text("That file couldn't be opened."), findsOneWidget);

      await tap(tester, find.text('Answer here instead'));
      await tap(tester, find.text('Show the levels'));
      expect(find.textContaining('name of the skill is missing'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField).hitTestable(), small);
      await tap(tester, find.text('Show the levels'));
      store.failWrites = true;
      await tap(tester, find.widgetWithText(FilledButton, 'Add skill'));
      expect(find.textContaining("couldn't be saved"), findsOneWidget);
      store.failWrites = false;
      await tap(tester, find.widgetWithText(FilledButton, 'Add skill'));
      expect(find.widgetWithText(AppBar, 'Chess'), findsOneWidget);
    });

    testWidgets('typed in the app, then edited, ticked and removed',
        (tester) async {
      await open(tester);
      expect(find.text('What do you want to learn?'), findsOneWidget);
      await tap(tester, find.text('Add a skill'));
      Finder field(String label) => find.widgetWithText(TextField, label);
      final save = find.widgetWithText(FilledButton, 'Add skill');
      await tap(tester, save);
      expect(find.text('Give the skill a name.'), findsOneWidget);
      await tester.enterText(field('Skill'), 'Drawing');
      await tap(tester, save);
      expect(find.text('Add at least one step.'), findsOneWidget);
      await tester.enterText(field('Step 1'), 'Lines');
      // Enter goes on to the next step.
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await tester.enterText(field('Step 2'), 'Shapes');
      store.failWrites = true;
      await tap(tester, save);
      expect(find.textContaining("couldn't be saved"), findsOneWidget);
      store.failWrites = false;
      await tap(tester, save);

      expect(find.widgetWithText(AppBar, 'Drawing'), findsOneWidget);
      expect(find.text('0 of 2 done'), findsWidgets);
      expect(find.textContaining('Level'), findsNothing);
      await tap(tester, find.text('Lines'));
      expect(find.text('1 of 2 done'), findsWidgets);

      // A new name and text keep the tick.
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Edit skill'));
      await tester.enterText(field('Skill'), 'Sketching');
      await tester.enterText(field('Step 1'), 'Straight lines');
      await tap(tester, find.byTooltip('Remove step 2'));
      await tap(tester, find.text('Add a step'));
      await tester.enterText(field('Step 2'), 'Light and shadow');
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(find.widgetWithText(AppBar, 'Sketching'), findsOneWidget);
      expect(find.text('Shapes'), findsNothing);
      final skill = (await SavedSkills.load(store)).skills.single;
      expect(texts(skill.items), ['Straight lines', 'Light and shadow']);
      expect([for (final i in skill.items) i.isDone], [true, false]);
      await tap(tester, find.text('Light and shadow'));
      expect(find.text('You finished Sketching!'), findsOneWidget);

      // Leaving with changes asks first.
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Edit skill'));
      await tester.enterText(field('Skill'), 'X');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Discard'));
      expect(find.widgetWithText(AppBar, 'Sketching'), findsOneWidget);

      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Remove skill'));
      expect(find.text('What do you want to learn?'), findsOneWidget);
    });

    test('editing keeps levels, challenges and what removed steps recorded',
        () async {
      final c = container();
      final skills = c.read(skillsProvider.notifier);
      final id = await skills.add(plan(small));
      var skill = c.read(skillsProvider).requireValue.find(id)!;
      final pins = skill.levels.first.topics.first;
      await skills.setDone(id, pins.id, done: true);
      final before = await total();
      await skills.save(id, 'Chess', [
        [
          for (final i in skill.levels.first.items)
            if (i.id != pins.id) (id: i.id, text: i.text),
          (id: null, text: ' Castling '),
        ],
        [for (final i in skill.levels.last.items) (id: i.id, text: i.text)],
      ]);
      skill = c.read(skillsProvider).requireValue.find(id)!;
      expect(skill.levels, hasLength(2));
      expect(texts(skill.levels.first.items), ['Win', 'Castling']);
      expect(skill.items.first.isChallenge, isTrue);
      expect({for (final i in skill.items) i.id}, hasLength(skill.total));
      expect(await total(), before);
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      for (final scale in [1.0, 2.0]) {
        store = FakeStore();
        files.next = (name: 'guitar.txt', text: example);
        await tester.pumpWidget(const SizedBox());
        await open(tester, size: const Size(320, 4000), textScale: scale);
        await tap(tester, find.text('Add a skill'));
        expect(tester.takeException(), isNull, reason: 'editor $scale');
        await tap(tester, find.text('Add from a file instead'));
        expect(tester.takeException(), isNull, reason: 'add $scale');
        await tap(tester, find.text('Choose my file'));
        expect(tester.takeException(), isNull, reason: 'preview $scale');
        await tap(tester, find.widgetWithText(FilledButton, 'Add skill'));
        expect(tester.takeException(), isNull, reason: 'skill $scale');
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Guitar'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'tree $scale');
        await tap(tester, find.text('Guitar'));
        await tap(tester, find.byTooltip('More'));
        await tap(tester, find.text('Edit skill'));
        expect(tester.takeException(), isNull, reason: 'edit $scale');
      }
    });
  });
}
