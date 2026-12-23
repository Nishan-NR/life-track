import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/today.dart';
import '../levels/level_progress.dart';
import '../levels/levels_controller.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart' show challengeXp;
import '../medicine/medicine_controller.dart';
import '../tasks/tasks_controller.dart';
import 'home_shell.dart';
import 'task_actions.dart';

/// Opens a link in the browser. Returns false if it can't. Tests override this.
final openLinkProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);

class LevelScreen extends ConsumerWidget {
  const LevelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(levelProgressProvider);
    final ledger = ref.watch(xpLedgerProvider).value;
    if (progress.hasError) {
      return LoadProblem(
        what: 'XP',
        onRetry: () {
          ref.invalidate(tasksProvider);
          ref.invalidate(medicineProvider);
          ref.invalidate(savedLevelsProvider);
          ref.invalidate(xpLedgerProvider);
        },
      );
    }
    final now = progress.value;
    if (now == null || ledger == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final current = now.current;
    final previous = now.previous;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _LevelCard(now),
        _Streak(ledger),
        if (current != null) ...[
          _ChallengeCard(now, current),
          if (current.steps.isNotEmpty) _Checklist(now, current),
          if (current.resources.isNotEmpty) _Resources(current.resources),
        ],
        if (previous != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_circle),
            title: Text('Level ${now.index} challenge done'),
            subtitle: Text(previous.name),
            trailing: TextButton(
              onPressed: () => _undoChallenge(context, ref, previous),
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
    return Card.filled(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Level ${progress.index + 1}', style: text.titleMedium),
            Text(level.name, style: text.headlineSmall),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: (progress.xpInLevel / level.xp).clamp(0, 1),
              minHeight: 12,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: colors.surface,
              semanticsLabel: 'XP in this level',
            ),
            const SizedBox(height: 8),
            Text(
              extra >= 0
                  ? '${level.xp} of ${level.xp} XP'
                  : '${progress.xpInLevel} of ${level.xp} XP',
              style: text.titleSmall,
            ),
            if (extra > 0) Text('$extra extra XP saved for the next level'),
            Text('${progress.totalXp} XP in total'),
          ],
        ),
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
      title: Text(streak == 1 ? '1 day streak' : '$streak day streak'),
      subtitle: Text(
        [
          ledger.isActiveOn(today)
              ? 'Today counts.'
              : 'One task or dose adds today. A missed day only pauses it.',
          if (bonus > 0) 'You get $bonus% extra XP.',
        ].join(' '),
      ),
    );
  }
}

class _ChallengeCard extends ConsumerWidget {
  const _ChallengeCard(this.progress, this.level);

  final LevelProgress progress;
  final Level level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Level challenge', style: text.titleSmall),
            const SizedBox(height: 8),
            Text(level.challenge, style: text.bodyLarge),
            const SizedBox(height: 8),
            Text(
              progress.xpToGo > 0
                  ? 'You can mark it as done after ${progress.xpToGo} more XP.'
                  : progress.checklistMissing
                      ? 'Tick every step below first.'
                      : 'Ready when you are. It gives $challengeXp XP.',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: progress.challengeOpen
                  ? () => _finishChallenge(context, ref, progress)
                  : null,
              child: const Text('Mark as done'),
            ),
          ],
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
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                progress.checklistRequired
                    ? 'Steps to get there'
                    : 'Steps to get there (optional)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final step in level.steps)
              CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(step.text),
                value: progress.isTicked(level, step),
                onChanged: (ticked) => saveChange(
                  context,
                  ref
                      .read(savedLevelsProvider.notifier)
                      .setStep(level.id, step.id, ticked: ticked!),
                ),
              ),
          ],
        ),
      );
}

class _Resources extends ConsumerWidget {
  const _Resources(this.resources);

  final List<Resource> resources;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card.outlined(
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

Future<void> _finishChallenge(
  BuildContext context,
  WidgetRef ref,
  LevelProgress progress,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final change = ref
      .read(savedLevelsProvider.notifier)
      .finishChallenge(progress.current!.id);
  if (!await saveChange(context, change) || !await change) return;
  final next = progress.upcoming.firstOrNull;
  showNote(
    messenger,
    next == null
        ? '+$challengeXp XP. You finished every level!'
        : '+$challengeXp XP. Level ${progress.index + 2} unlocked: '
            '${next.name}',
  );
}

Future<void> _undoChallenge(
  BuildContext context,
  WidgetRef ref,
  Level level,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final change =
      ref.read(savedLevelsProvider.notifier).undoChallenge(level.id);
  if (!await saveChange(context, change) || !await change) return;
  showNote(messenger, 'Back to ${level.name}. Your other XP is still here.');
}
