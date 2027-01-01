import 'package:material_ui/material_ui.dart';

import 'level_progress.dart';
import 'saved_levels.dart';
import 'xp.dart';
import 'xp_config.dart';

/// Something to collect on the profile.
class ProfileBadge {
  const ProfileBadge({
    required this.name,
    required this.how,
    required this.icon,
    required this.earned,
    this.needsXp = false,
  });

  final String name;

  /// How to earn it.
  final String how;
  final IconData icon;
  final bool Function(BadgeFacts) earned;

  /// Whether it is about levels, bosses or the built-in courses. Hidden while
  /// those are switched off.
  final bool needsXp;
}

/// The badges, in the order they are shown. Add, change or remove them here.
///
/// Badges are worked out from what is saved, so past work counts too and
/// undoing a tap takes back a badge that came from it. Deleting something
/// finished doesn't.
///
/// Please don't add badges for medicine, such as for the number of doses.
/// Medicine should never be a game to win.
final profileBadges = [
  ProfileBadge(
    name: 'First win',
    how: 'Finish your first to-do.',
    icon: Icons.flag,
    earned: (f) => f.xp.tasks.isNotEmpty,
  ),
  ProfileBadge(
    name: 'Curious mind',
    how: 'Tick your first Skill Tree step.',
    icon: Icons.lightbulb,
    earned: (f) => f.stepsTicked > 0 || f.xp.steps.isNotEmpty,
  ),
  ProfileBadge(
    name: 'Warming up',
    how: 'Get something done 3 days in a row.',
    icon: Icons.local_fire_department,
    earned: (f) => f.longestStreak >= 3,
  ),
  ProfileBadge(
    name: 'Full week',
    how: 'Get something done 7 days in a row.',
    icon: Icons.date_range,
    earned: (f) => f.longestStreak >= 7,
  ),
  ProfileBadge(
    name: 'All ticked',
    how: 'Finish a whole Skill Tree checklist.',
    icon: Icons.checklist,
    earned: (f) => f.checklistsFinished > 0,
    needsXp: true,
  ),
  ProfileBadge(
    name: 'Boss beater',
    how: 'Beat your first boss.',
    icon: Icons.emoji_events,
    earned: (f) => f.bossesBeaten >= 1,
    needsXp: true,
  ),
  ProfileBadge(
    name: 'High five',
    how: 'Reach level 5.',
    icon: Icons.star,
    earned: (f) => f.bossesBeaten >= 4,
    needsXp: true,
  ),
];

/// What badges can depend on.
class BadgeFacts {
  BadgeFacts({
    required this.xp,
    required SavedLevels saved,
    required List<Level> levels,
  })  : longestStreak = xp.longestStreak(maxGap: longestStreakMaxGap),
        stepsTicked =
            saved.steps.values.fold(0, (sum, ids) => sum + ids.length),
        checklistsFinished = {
          ...saved.checklists,
          for (final l in levels)
            if (saved.hasAllSteps(l)) l.id,
        }.length,
        bossesBeaten = saved.challenges.length;

  final XpLedger xp;

  /// The most days in a row with something done.
  final int longestStreak;
  final int stepsTicked;
  final int checklistsFinished;
  final int bossesBeaten;
}
