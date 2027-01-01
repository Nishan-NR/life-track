import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/levels_controller.dart';
import '../levels/week_recap.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'neon.dart';
import 'skill_tree_screen.dart';
import 'year_grid.dart';

void openWeek(BuildContext context) => Navigator.push(
      context,
      sectionRoute<void>(Section.today, (_) => const WeekScreen()),
    );

/// This week in numbers, and the weeks before it.
class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key});

  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  /// The Sunday of the chosen week, or null to stay on this week.
  Day? _chosen;

  @override
  Widget build(BuildContext context) {
    final xpOn = ref.watch(xpOnProvider);
    final xp = ref.watch(xpLedgerProvider);
    final ledger = xp.value;
    final things = xpOn ? null : ref.watch(dayActivityProvider).value;
    final Widget body;
    if (xp.hasError) {
      body = const Center(child: ProgressProblem());
    } else if (ledger == null || (!xpOn && things == null)) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final today = ref.watch(todayProvider);
      final recap = WeekRecap(ledger, _chosen ?? today, things: things);
      final first = WeekRecap.firstWeek(ledger, today);
      void go(int weeks) => setState(() {
            final next = recap.start.addDays(7 * weeks);
            _chosen = next == today.sunday ? null : next;
          });
      body = ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _Weeks(
            recap,
            today,
            onEarlier: recap.start.isAfter(first) ? () => go(-1) : null,
            onLater: recap.start.isBefore(today.sunday) ? () => go(1) : null,
          ),
          NeonCard(
            glow: AppColors.violet,
            color: AppColors.accentCard,
            corner: context.corner,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stat(
                    '${recap.xp}',
                    xpOn
                        ? 'XP'
                        : recap.xp == 1
                            ? 'Thing done'
                            : 'Things done',
                    AppColors.violet,
                  ),
                ),
                Expanded(
                  child: Stat(
                    '${recap.workouts}',
                    recap.workouts == 1 ? 'Workout' : 'Workouts',
                    context.accent,
                  ),
                ),
                if (xpOn)
                  Expanded(
                    child: Stat(
                      '${recap.bosses}',
                      recap.bosses == 1 ? 'Boss beaten' : 'Bosses beaten',
                      AppColors.green,
                    ),
                  ),
              ],
            ),
          ),
          SectionTitle(xpOn ? 'XP each day' : 'Things done each day'),
          NeonCard(child: _Bars(recap, today, xpOn: xpOn)),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Weekly recap'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Which week it is, with a way to the ones before and after.
class _Weeks extends StatelessWidget {
  const _Weeks(this.recap, this.today, {this.onEarlier, this.onLater});

  final WeekRecap recap;
  final Day today;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final format = MaterialLocalizations.of(context);
    String date(Day day) => format.formatShortMonthDay(day.toDateTime());
    final year = recap.end.year == today.year && recap.start.year == today.year
        ? ''
        : ', ${recap.end.year}';
    final range = '${date(recap.start)} to ${date(recap.end)}$year';
    final name = switch (recap.start.daysUntil(today.sunday)) {
      0 => 'This week',
      7 => 'Last week',
      final days => '${days ~/ 7} weeks ago',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Earlier week',
            icon: const Icon(Icons.chevron_left),
            onPressed: onEarlier,
          ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: text.titleLarge!
                        .copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    range,
                    textAlign: TextAlign.center,
                    style:
                        text.bodyMedium!.copyWith(color: AppColors.quietText),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Later week',
            icon: const Icon(Icons.chevron_right),
            onPressed: onLater,
          ),
        ],
      ),
    );
  }
}

/// A bar for each day, with its XP or number of finished things above it. Days
/// still to come have none.
class _Bars extends StatelessWidget {
  const _Bars(this.recap, this.today, {required this.xpOn});

  final WeekRecap recap;
  final Day today;
  final bool xpOn;

  static const _height = 120.0;
  static const _names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final most = recap.days
        .map(recap.xpOn)
        .reduce((a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final day in recap.days)
          Expanded(child: _bar(context, day, most)),
      ],
    );
  }

  Widget _bar(BuildContext context, Day day, int most) {
    final text = Theme.of(context).textTheme;
    final xp = recap.xpOn(day);
    final toCome = day.isAfter(today);
    final name = MaterialLocalizations.of(context)
        .formatFullDate(day.toDateTime());
    return Semantics(
      label: toCome ? '$name, still to come' : '$name, ${xpOn ? '$xp XP' : thingsLabel(xp)}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(toCome ? ' ' : '$xp', style: text.titleSmall),
          ),
          const SizedBox(height: 4),
          Container(
            key: ValueKey('bar-$day'),
            width: 22,
            // Never so low that a little XP looks like none.
            height: xp <= 0 ? 0 : 4 + (_height - 4) * xp / most,
            decoration: const BoxDecoration(
              color: AppColors.violet,
              borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.outline),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              day == today ? 'Today' : _names[day.weekday % 7],
              style: text.bodySmall!.copyWith(
                color: day == today ? context.accent : AppColors.quietText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
