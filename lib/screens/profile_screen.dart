import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../levels/badges.dart';
import '../levels/level_progress.dart';
import '../levels/levels_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'avatar.dart';
import 'medicine_screen.dart';
import 'neon.dart';
import 'skill_tree_screen.dart';
import 'workout_calendar.dart';
import 'year_calendar.dart';
import 'year_grid.dart';

/// Active days, longest streak, the way to the medicine page, the workout
/// calendar, the last 12 months and badges. With XP switched on, also the level
/// and the XP.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(levelProgressProvider);
    final now = progress.value;
    final ledger = ref.watch(xpLedgerProvider).value;
    final saved = ref.watch(savedLevelsProvider).value;
    final Widget body;
    if (progress.hasError) {
      // Medicines have nothing to do with XP, so they stay in reach.
      body = ListView(
        children: const [
          _MedicineEntry(),
          ProgressProblem(),
        ],
      );
    } else if (now == null || ledger == null || saved == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final facts = BadgeFacts(
        xp: ledger,
        saved: saved,
        levels: ref.watch(levelListProvider),
      );
      final xpOn = ref.watch(xpOnProvider);
      final badges = [
        for (final b in profileBadges)
          if (xpOn || !b.needsXp) b,
      ];
      final earned = [for (final b in badges) b.earned(facts)];
      final today = ref.watch(todayProvider);
      body = ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _Header(
            xpOn ? now : null,
            facts.longestStreak,
            activeDays: ledger.streakOn(today),
          ),
          const _MedicineEntry(),
          const SectionTitle('Workouts'),
          const NeonCard(child: WorkoutCalendar()),
          if (xpOn) ...[
            const SectionTitle('XP in the last 12 months'),
            NeonCard(
              child: YearCalendar(today: today, xpByDay: ledger.xpByDay),
            ),
          ] else ...[
            const SectionTitle('Your last 12 months'),
            const NeonCard(child: _LastYear()),
          ],
          SectionTitle(
            'Badges',
            trailing: '${earned.where((e) => e).length} of ${earned.length}',
          ),
          for (final (i, badge) in badges.indexed)
            _BadgeCard(badge, earned: earned[i]),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Profile'),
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

/// The calendar of the Calendar tab, for days up to today.
class _LastYear extends ConsumerStatefulWidget {
  const _LastYear();

  @override
  ConsumerState<_LastYear> createState() => _LastYearState();
}

class _LastYearState extends ConsumerState<_LastYear> {
  Day? _selected;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    return ActivityCalendar(
      first: yearStart(today),
      last: today,
      today: today,
      selected: _selected ?? today,
      activity: ref.watch(dayActivityProvider).value ?? const {},
      onSelected: (day) => setState(() => _selected = day),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.progress, this.longestStreak, {required this.activeDays});

  /// Null while levels are switched off.
  final LevelProgress? progress;
  final int longestStreak;
  final int activeDays;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    final progress = this.progress;
    final level = progress?.current;
    return NeonCard(
      glow: AppColors.violet,
      color: AppColors.accentCard,
      corner: context.corner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Semantics(
              label: 'Your avatar',
              image: true,
              child: const AvatarFrame(size: 136),
            ),
          ),
          const SizedBox(height: 16),
          if (progress != null)
            Text(
              level == null ? 'All levels done' : 'Level ${progress.index + 1}',
              textAlign: TextAlign.center,
              style: text.headlineMedium!.copyWith(
                fontWeight: FontWeight.w800,
                shadows: neonGlow(AppColors.violet, strength: 2),
              ),
            ),
          if (level != null && level.title.isNotEmpty)
            Text(
              level.title,
              textAlign: TextAlign.center,
              style: text.titleLarge!.copyWith(color: AppColors.violet),
            ),
          if (level != null)
            Text(level.name, textAlign: TextAlign.center, style: quiet),
          if (progress != null) const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: progress == null
                    ? Stat(
                        '$activeDays',
                        activeDays == 1 ? 'Active day' : 'Active days',
                        AppColors.violet,
                      )
                    : Stat(
                        MaterialLocalizations.of(context)
                            .formatDecimal(progress.totalXp),
                        'Total XP',
                        AppColors.violet,
                      ),
              ),
              Expanded(
                child: Stat(
                  longestStreak == 1 ? '1 day' : '$longestStreak days',
                  'Longest streak',
                  context.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Longest streak is your most days in a row with something done. '
            'The streak on Today counts all your active days and never resets.',
            textAlign: TextAlign.center,
            style: text.bodySmall!.copyWith(color: AppColors.quietText),
          ),
        ],
      ),
    );
  }
}

/// The way to everything about medicines. It is here with or without any.
class _MedicineEntry extends StatelessWidget {
  const _MedicineEntry();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return NeonCard(
      onTap: () => openMedicinePage(context),
      tapHint: 'open Medicine and reminders',
      child: Row(
        children: [
          Icon(Icons.medication_outlined, color: context.accent),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Medicine and reminders', style: text.titleSmall),
                Text(
                  'Add or change medicines, history, test reminder',
                  style:
                      text.bodyMedium!.copyWith(color: AppColors.quietText),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.quietText),
        ],
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard(this.badge, {required this.earned});

  final ProfileBadge badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = earned ? AppColors.violet : AppColors.outline;
    return MergeSemantics(
      child: NeonCard(
        color: earned ? AppColors.accentCard : AppColors.card,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.background,
                border: Border.all(color: color, width: 2),
                boxShadow: earned ? neonGlow(AppColors.violet) : null,
              ),
              child: Icon(earned ? badge.icon : Icons.lock_outline, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(badge.name, style: text.titleSmall),
                  Text(
                    badge.how,
                    style: text.bodyMedium!
                        .copyWith(color: AppColors.quietText),
                  ),
                  const SizedBox(height: 4),
                  Pill(
                    earned ? 'Earned' : 'Not yet',
                    color: earned ? AppColors.green : AppColors.quietText,
                    icon: earned ? Icons.check : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
