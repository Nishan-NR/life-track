import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/today.dart';
import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../levels/level_progress.dart';
import '../levels/levels_controller.dart';
import '../levels/streak_log.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart' show challengeXp, stepXp;
import '../medicine/medicine_controller.dart';
import '../quests/quests.dart';
import '../skills/skills_controller.dart';
import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import 'boss.dart';
import 'dashboard_cards.dart';
import 'home_shell.dart';
import 'level_up_screen.dart';
import 'neon.dart';
import 'skill_editor.dart';
import 'skill_import_screen.dart';
import 'skill_widgets.dart';
import 'task_actions.dart';

/// Opens a link in the browser. Returns false if it can't. Tests override this.
final openLinkProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);

/// Reads everything that XP comes from again.
void reloadXp(WidgetRef ref) {
  ref.invalidate(tasksProvider);
  ref.invalidate(medicineProvider);
  ref.invalidate(forgeProvider);
  ref.invalidate(activityProvider);
  ref.invalidate(questsProvider);
  ref.invalidate(streakLogProvider);
  ref.invalidate(savedLevelsProvider);
  ref.invalidate(skillsProvider);
  ref.invalidate(xpLedgerProvider);
}

/// Shown where XP or progress can't be opened.
class ProgressProblem extends ConsumerWidget {
  const ProgressProblem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => LoadProblem(
        what: ref.watch(xpOnProvider) ? 'XP' : 'progress',
        onRetry: () => reloadXp(ref),
      );
}

/// The skills the user added. With XP switched on, also the built-in courses
/// with their levels and bosses.
class SkillTreeScreen extends ConsumerWidget {
  const SkillTreeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(xpOnProvider)) return const _CourseTree();
    final skills = ref.watch(skillsProvider);
    if (skills.hasError) {
      return LoadProblem(
        what: 'skills',
        onRetry: () => ref.invalidate(skillsProvider),
      );
    }
    return switch (skills.value?.skills) {
      null => const Center(child: CircularProgressIndicator()),
      [] => const _NoSkills(),
      _ => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: const [YourSkills()],
        ),
    };
  }
}

class _NoSkills extends StatelessWidget {
  const _NoSkills();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_tree_outlined,
              size: 56,
              color: context.accent,
            ),
            const SizedBox(height: 16),
            Text(
              'What do you want to learn?',
              textAlign: TextAlign.center,
              style: text.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Add a skill and split it into small steps to tick.',
              textAlign: TextAlign.center,
              style: text.bodyLarge!.copyWith(color: AppColors.quietText),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add a skill'),
              onPressed: () => addSkill(context),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Add from a file'),
              onPressed: () => addSkillFromFile(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseTree extends ConsumerStatefulWidget {
  const _CourseTree();

  @override
  ConsumerState<_CourseTree> createState() => _CourseTreeState();
}

class _CourseTreeState extends ConsumerState<_CourseTree> {
  final _boss = GlobalKey();

  void _showBoss() {
    final boss = _boss.currentContext;
    if (boss != null) Scrollable.ensureVisible(boss);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bossRequestProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showBoss());
    });
    final progress = ref.watch(levelProgressProvider);
    final ledger = ref.watch(xpLedgerProvider).value;
    if (progress.hasError) {
      return const ProgressProblem();
    }
    final now = progress.value;
    if (now == null || ledger == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final current = now.current;
    final previous = now.previous;

    // Not a lazy list, so that the boss can always be scrolled to.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LevelCard(now),
          _Streak(ledger),
          const YourSkills(),
          if (current != null) ...[
            _BossCard(now, current, key: _boss),
            if (current.steps.isNotEmpty) _Checklist(now, current),
            if (current.resources.isNotEmpty)
              ResourceList(current.resources),
          ],
          if (previous != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle, color: AppColors.green),
              title: Text('Level ${now.index} boss beaten'),
              subtitle: Text(previous.name),
              trailing: TextButton(
                onPressed: () => _undoBoss(context, ref, previous),
                child: const Text('Undo'),
              ),
            ),
          if (now.upcoming.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Text(
                'Coming up',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final (i, level) in now.upcoming.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_outline),
                title: Text('Level ${now.index + 2 + i}: ${level.name}'),
                subtitle: Text('${level.xp} XP'),
              ),
          ],
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.progress);

  final LevelProgress progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final level = progress.current;
    if (level == null) {
      return Card.filled(
        color: colors.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('All levels done', style: text.headlineSmall),
              const SizedBox(height: 8),
              Text('${progress.totalXp} XP in total'),
            ],
          ),
        ),
      );
    }
    final extra = progress.xpInLevel - level.xp;
    return NeonCard(
      glow: AppColors.violet,
      color: AppColors.accentCard,
      corner: context.corner,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Level ${progress.index + 1}', style: text.titleMedium),
          Text(level.name, style: text.headlineSmall),
          const SizedBox(height: 16),
          GlowBar(value: progress.xpInLevel / level.xp, label: 'XP in this level'),
          const SizedBox(height: 8),
          Text(xpLabel(progress, level), style: text.titleSmall),
          if (extra > 0) Text('$extra extra XP saved for the next level'),
          Text('${progress.totalXp} XP in total'),
        ],
      ),
    );
  }
}

class _Streak extends ConsumerWidget {
  const _Streak(this.ledger);

  final XpLedger ledger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final streak = ledger.streakOn(today);
    final bonus = ledger.bonusOn(today);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.local_fire_department_outlined),
      title: Text(streakLabel(streak)),
      subtitle: Text(
        [
          ledger.isActiveOn(today)
              ? 'Today counts.'
              : 'One to-do, dose, workout, quest or learning step adds today. A missed day only pauses it.',
          if (ledger.fullBonusOn(today) > bonus)
            bonus > 0
                ? 'You get $bonus% extra XP today, and more again on your next '
                    'active day.'
                : 'Your extra XP is back on your next active day.'
          else if (bonus > 0)
            'You get $bonus% extra XP.',
        ].join(' '),
      ),
    );
  }
}

class _BossCard extends ConsumerWidget {
  const _BossCard(this.progress, this.level, {super.key});

  final LevelProgress progress;
  final Level level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final open = progress.bossOpen;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: BossGlow(
        open: open,
        radius: BorderRadius.circular(16),
        child: NeonCard(
          glow: AppColors.violet,
          corner: open ? AppColors.playerCard : null,
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    open ? Icons.lock_open : Icons.lock,
                    color: AppColors.violet,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      open ? 'Fight the boss' : 'Boss challenge',
                      style: text.titleLarge!.copyWith(
                        fontWeight: FontWeight.w800,
                        shadows: neonGlow(AppColors.violet, strength: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(level.challenge, style: text.bodyLarge),
              const SizedBox(height: 8),
              Text('Beating it gives $challengeXp XP and opens the next level.'),
              const SizedBox(height: 12),
              if (open)
                FilledButton(
                  onPressed: () => _beatBoss(context, ref, progress),
                  child: const Text('Mark as beaten'),
                )
              else
                Text(
                  'Locked: ${bossToGo(progress)}',
                  style: text.titleMedium!.copyWith(color: AppColors.violet),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Checklist extends ConsumerWidget {
  const _Checklist(this.progress, this.level);

  final LevelProgress progress;
  final Level level;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card.outlined(
        margin: const EdgeInsets.symmetric(vertical: 6),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Steps to the boss',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '${stepsLabel(progress, level)}. Each new step gives '
                '$stepXp XP.',
              ),
            ),
            for (final step in level.steps)
              _StepTile(level, step, ticked: progress.isTicked(level, step)),
          ],
        ),
      );
}

class _StepTile extends ConsumerWidget {
  const _StepTile(this.level, this.step, {required this.ticked});

  final Level level;
  final LevelStep step;
  final bool ticked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(savedLevelsProvider.notifier);
    Future<XpAward?> set(bool ticked) =>
        controller.setStep(level.id, step.id, ticked: ticked);
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: AppColors.green,
      checkColor: AppColors.onGreen,
      title: Text(step.text),
      value: ticked,
      onChanged: (_) => saveForXp(
        context,
        set(!ticked),
        done: ticked ? null : 'Done!',
        undo: ticked ? null : () => set(false),
      ),
    );
  }
}

/// Links to learn from. They open in the browser.
class ResourceList extends ConsumerWidget {
  const ResourceList(this.resources, {super.key});

  final List<Resource> resources;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card.outlined(
        margin: const EdgeInsets.symmetric(vertical: 6),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Where to learn',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final r in resources)
              ListTile(
                title: Text(r.label),
                subtitle: Text(r.url.replaceFirst('https://', '')),
                trailing: const Icon(
                  Icons.open_in_new,
                  semanticLabel: 'Opens in your browser',
                ),
                onTap: () => _openLink(context, ref, r),
              ),
          ],
        ),
      );
}

Future<void> _openLink(
  BuildContext context,
  WidgetRef ref,
  Resource resource,
) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await ref.read(openLinkProvider)(Uri.parse(resource.url));
  } catch (e) {
    debugPrint('Opening a link failed: $e');
  }
  if (!opened) {
    showNote(
      messenger,
      "That link couldn't be opened. You can type the address in your browser: "
      '${resource.url}',
      duration: const Duration(seconds: 10),
    );
  }
}

Future<void> _beatBoss(
  BuildContext context,
  WidgetRef ref,
  LevelProgress progress,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final burst = Burst.over(context);
  final controller = ref.read(savedLevelsProvider.notifier);
  final id = progress.current!.id;
  final change = controller.beatBoss(id);
  if (!await saveChange(context, change) || await change == null) return;
  final next = progress.upcoming.firstOrNull;
  if (next == null) {
    burst.play('Boss beaten!');
  } else {
    final now = await ref.read(levelProgressProvider.future);
    // Undo comes afterwards, so that its time doesn't run out unseen.
    if (navigator.mounted) await showLevelUp(navigator, now);
    if (!messenger.mounted) return;
  }
  showNote(
    messenger,
    action: undoAction(messenger, () => controller.undoBoss(id)),
    duration: const Duration(seconds: 5),
    next == null
        ? '+$challengeXp XP. You finished every level!'
        : '+$challengeXp XP. Level ${progress.index + 2} unlocked: '
            '${next.name}',
  );
}

Future<void> _undoBoss(
  BuildContext context,
  WidgetRef ref,
  Level level,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final change =
      ref.read(savedLevelsProvider.notifier).undoBoss(level.id);
  if (!await saveChange(context, change) || !await change) return;
  showNote(messenger, 'Back to ${level.name}. Your other XP is still here.');
}
