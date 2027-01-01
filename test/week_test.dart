import 'package:flutter_application_1/core/day.dart';
import 'package:flutter_application_1/core/today.dart';
import 'package:flutter_application_1/data/json_store.dart';
import 'package:flutter_application_1/levels/levels_controller.dart';
import 'package:flutter_application_1/levels/week_recap.dart';
import 'package:flutter_application_1/levels/xp.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/medicine/medicine_controller.dart';
import 'package:flutter_application_1/screens/dashboard_cards.dart';
import 'package:flutter_application_1/screens/week_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final friday = Day(2027, 1, 1);

  test('weeks go from Sunday to Saturday, also over a new year', () {
    for (final (day, sunday) in [
      (friday, Day(2026, 12, 27)),
      (Day(2027, 1, 2), Day(2026, 12, 27)),
      (Day(2027, 1, 3), Day(2027, 1, 3)),
      (Day(2028, 3, 1), Day(2028, 2, 27)),
    ]) {
      expect(day.sunday, sunday);
      expect(WeekRecap(const XpLedger(), day).start, sunday);
      expect(WeekRecap(const XpLedger(), day).end, sunday.addDays(6));
    }
  });

  test('counts each week once, and all weeks add up to the total', () {
    XpAward on(int days, int xp) => XpAward(friday.addDays(days), xp);
    final ledger = XpLedger(
      tasks: [on(0, 10), on(-5, 7), on(-6, 5), on(-300, 4)],
      doses: [on(1, 10)],
      workouts: [on(0, 25), on(0, 0), on(-6, 25)],
      steps: [on(-2, 40)],
      bosses: [on(-6, 200)],
      quests: [on(0, 5)],
    );
    final now = WeekRecap(ledger, friday);
    expect((now.xp, now.workouts, now.bosses), (97, 2, 0));
    expect([for (final d in now.days) now.xpOn(d)], [7, 0, 0, 40, 0, 40, 10]);
    final before = WeekRecap(ledger, friday.addDays(-7));
    expect((before.xp, before.workouts, before.bosses), (230, 1, 1));

    var sum = 0;
    final first = WeekRecap.firstWeek(ledger, friday);
    for (var d = first; !d.isAfter(friday); d = d.addDays(7)) {
      sum += WeekRecap(ledger, d).xp;
    }
    expect(sum, ledger.total);
    expect(WeekRecap.firstWeek(const XpLedger(), friday), friday.sunday);
  });

  group('screen', () {
    late FakeStore store;
    setUp(() => store = FakeStore());

    Future<ProviderContainer> open(
      WidgetTester tester, {
      double width = 390,
      double textScale = 1,
    }) async {
      tester.view.physicalSize = Size(width, 6000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final c = ProviderContainer(retry: (_, _) => null, overrides: [
        // These are about the XP that is switched off for now.
        xpOnProvider.overrideWithValue(true),
        jsonStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 9)),
        reminderPlatformProvider.overrideWithValue(FakePhone()),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
          UncontrolledProviderScope(container: c, child: const LifeTrackApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WeekStrip));
      await tester.pumpAndSettle();
      return c;
    }

    Finder says(String text) => find.descendant(
        of: find.byType(WeekScreen), matching: find.text(text));

    testWidgets('opens from the strip and goes back to earlier weeks',
        (tester) async {
      store.saved['xp_kept/medicine/x'] =
          '{"2027-01-01":40,"2026-12-30":80,"2026-12-15":1230}';
      final c = await open(tester);
      expect(says('This week'), findsOneWidget);
      expect(says('Dec 27 to Jan 2, 2027'), findsOneWidget);
      expect(says('120'), findsOneWidget);
      double bar(Day d) =>
          tester.getSize(find.byKey(ValueKey('bar-$d'))).height;
      expect(bar(Day(2026, 12, 30)), 120);
      expect(bar(friday), 62, reason: 'half, above a small minimum');
      expect(bar(Day(2026, 12, 29)), 0);

      Future<void> earlier() async {
        await tester.tap(find.byTooltip('Earlier week'));
        await tester.pumpAndSettle();
      }

      await earlier();
      expect(says('Last week'), findsOneWidget);
      await earlier();
      expect(says('2 weeks ago'), findsOneWidget);
      expect(says('Dec 13 to Dec 19, 2026'), findsOneWidget);
      expect(says('1230'), findsNWidgets(2));
      expect(
          tester
              .widget<IconButton>(find.widgetWithIcon(
                  IconButton, Icons.chevron_left))
              .onPressed,
          isNull);
      expect((await c.read(xpLedgerProvider.future)).total, 1350);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Later week'));
        await tester.pumpAndSettle();
      }
      expect(says('This week'), findsOneWidget);
    });

    testWidgets('follows an undo', (tester) async {
      final c = await open(tester);
      await c
          .read(savedLevelsProvider.notifier)
          .setStep('level-1', 'git', ticked: true);
      await tester.pumpAndSettle();
      expect(says('40'), findsNWidgets(2));
      await c
          .read(savedLevelsProvider.notifier)
          .setStep('level-1', 'git', ticked: false);
      await tester.pumpAndSettle();
      expect(says('40'), findsNothing);
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      store.saved['xp_kept/medicine/x'] =
          '{"2027-01-01":1240,"2026-12-30":12080}';
      for (final scale in [1.0, 1.5, 2.0]) {
        await open(tester, width: 320, textScale: scale);
        expect(tester.takeException(), isNull, reason: '$scale');
      }
    });
  });
}
