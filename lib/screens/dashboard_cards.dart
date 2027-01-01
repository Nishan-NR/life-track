import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/nepali_date.dart';
import '../core/today.dart';
import '../forge/forge_controller.dart';
import '../levels/level_progress.dart';
import '../levels/levels_controller.dart';
import '../medicine/medicine_controller.dart';
import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import 'boss.dart';
import 'neon.dart';
import 'skill_tree_screen.dart';
import 'week_screen.dart';
import 'year_grid.dart';

/// The streak and today's date in both calendars. With XP switched on, also the
/// level, the XP and the way to the boss.
class PlayerCard extends ConsumerWidget {
  const PlayerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(xpOnProvider)) return const _DayCard();
    final today = ref.watch(todayProvider);
    final progress = ref.watch(levelProgressProvider);
    final now = progress.value;
    final ledger = ref.watch(xpLedgerProvider).value;
    final level = now?.current;
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);

    return NeonCard(
      glow: AppColors.violet,
      color: AppColors.accentCard,
      corner: context.corner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ref.watch(tasksProvider).hasError ||
              ref.watch(medicineProvider).hasError ||
              ref.watch(forgeProvider).hasError)
            // The cards below say what is wrong and how to try again.
            const Text("Your XP can't be shown right now.")
          else if (progress.hasError)
            const ProgressProblem()
          else if (now != null && ledger != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Pill(
                  level == null
                      ? 'All levels done'
                      : ['LEVEL ${now.index + 1}', if (level.title.isNotEmpty) level.title]
                          .join(' · '),
                  color: AppColors.violet,
                  icon: Icons.bolt,
                ),
                Pill(
                  streakLabel(ledger.streakOn(today)),
                  color: context.accent,
                  icon: Icons.local_fire_department,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              level?.name ?? 'You beat every boss',
              style: text.headlineMedium!.copyWith(
                fontWeight: FontWeight.w800,
                shadows: neonGlow(AppColors.violet, strength: 2),
              ),
            ),
            const SizedBox(height: 8),
            if (level != null)
              GlowBar(
                value: now.xpInLevel / level.xp,
                label: 'XP in this level',
                height: 14,
              ),
            const SizedBox(height: 6),
            Text(
              level == null
                  ? '${now.totalXp} XP in total'
                  : xpLabel(now, level),
              style: text.titleSmall,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            MaterialLocalizations.of(context)
                .formatFullDate(today.toDateTime()),
            style: text.titleSmall,
          ),
          Text(nepaliDateLabel(today), style: quiet),
          if (now != null && level != null && ledger != null) ...[
            const SizedBox(height: 10),
            BossButton(now),
          ],
        ],
      ),
    );
  }
}

/// The card on top of Today while XP is switched off.
class _DayCard extends ConsumerWidget {
  const _DayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final ledger = ref.watch(xpLedgerProvider);
    final text = Theme.of(context).textTheme;
    return NeonCard(
      glow: AppColors.violet,
      color: AppColors.accentCard,
      corner: context.corner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            MaterialLocalizations.of(context)
                .formatFullDate(today.toDateTime()),
            style: text.titleLarge!.copyWith(
              fontWeight: FontWeight.w800,
              shadows: neonGlow(AppColors.violet, strength: 2),
            ),
          ),
          Text(
            nepaliDateLabel(today),
            style: text.bodyMedium!.copyWith(color: AppColors.quietText),
          ),
          const SizedBox(height: 8),
          if (ref.watch(tasksProvider).hasError ||
              ref.watch(medicineProvider).hasError ||
              ref.watch(forgeProvider).hasError)
            // The cards below say what is wrong and how to try again.
            const Text("Your streak can't be shown right now.")
          else if (ledger.hasError)
            const ProgressProblem()
          else if (ledger.value case final ledger?)
            Pill(
              streakLabel(ledger.streakOn(today)),
              color: context.accent,
              icon: Icons.local_fire_department,
            ),
        ],
      ),
    );
  }
}

/// The last 7 days, brighter for more finished things, or for more XP. The
/// number is also written out. A tap opens the weekly recap.
class WeekStrip extends ConsumerWidget {
  const WeekStrip({super.key});

  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final xpOn = ref.watch(xpOnProvider);
    final ledger = ref.watch(xpLedgerProvider).value;
    final things = ref.watch(dayActivityProvider).value;
    if (ledger == null || things == null) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    int amount(Day day) => xpOn ? ledger.xpOn(day) : things[day]?.total ?? 0;
    return Column(children: [
      const SectionTitle('Last 7 days'),
      NeonCard(
      onTap: () => openWeek(context),
      tapHint: 'open the weekly recap',
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 6; i >= 0; i--)
                _day(
                  context,
                  today.addDays(-i),
                  amount(today.addDays(-i)),
                  xpOn: xpOn,
                  isToday: i == 0,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Weekly recap',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall!
                      .copyWith(color: context.accent),
                ),
              ),
              Icon(Icons.chevron_right, color: context.accent),
            ],
          ),
        ],
      ),
    ),
    ]);
  }

  Widget _day(
    BuildContext context,
    Day day,
    int amount, {
    required bool xpOn,
    required bool isToday,
  }) {
    final text = Theme.of(context).textTheme;
    final strength = xpOn
        ? xpGlow(amount)
        : amount == 0
            ? 0.0
            : activityGlow(amount);
    final name = isToday ? 'Today' : _names[day.weekday - 1];
    return Expanded(
      child: Semantics(
        label: '$name, ${xpOn ? '$amount XP' : thingsLabel(amount)}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            children: [
              Container(
                key: ValueKey('glow-$day'),
                height: 30,
                decoration: BoxDecoration(
                  color: xpOn ? xpColor(amount) : livedColor(amount),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isToday ? context.accent : AppColors.divider,
                    width: isToday ? 2 : 1,
                  ),
                  boxShadow: strength == 0
                      ? null
                      : neonGlow(AppColors.violet, strength: strength),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(child: Text('$amount', style: text.titleSmall)),
              FittedBox(
                child: Text(
                  name,
                  style: text.bodySmall!.copyWith(color: AppColors.quietText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String streakLabel(int days) =>
    days == 0 ? 'Start a streak' : '$days day streak';

String xpLabel(LevelProgress progress, Level level) =>
    '${progress.xpInLevel < level.xp ? progress.xpInLevel : level.xp} '
    'of ${level.xp} XP';

String stepsLabel(LevelProgress progress, Level level) =>
    '${progress.stepsDone} of ${level.steps.length} steps done';
