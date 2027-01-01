import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../levels/levels_controller.dart';
import '../levels/xp_config.dart';
import '../quests/quests.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'task_actions.dart';

/// Today's small quests, below the missions. They are not missions, and the
/// bell doesn't count them.
class DailyQuests extends ConsumerWidget {
  const DailyQuests({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quests = ref.watch(questsProvider);
    if (quests.hasError) {
      return LoadProblem(
        what: 'daily quests',
        onRetry: () => ref.invalidate(questsProvider),
      );
    }
    final data = quests.value;
    if (data == null) return const SizedBox.shrink();
    void edit() => Navigator.push(
          context,
          sectionRoute<void>(Section.today, (_) => const QuestsScreen()),
        );
    if (!data.isOn || data.quests.isEmpty) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            icon: const Icon(Icons.wb_sunny_outlined),
            label: Text(
              data.isOn ? 'Add daily quests' : 'Turn on daily quests',
            ),
            onPressed: edit,
          ),
        ),
      );
    }
    return Column(
      children: [
        Row(
          children: [
            const Expanded(child: SectionTitle('Daily quests')),
            Padding(
              padding: const EdgeInsets.only(top: 12, right: 16),
              child: IconButton(
                tooltip: 'Edit daily quests',
                icon: const Icon(Icons.edit_outlined),
                onPressed: edit,
              ),
            ),
          ],
        ),
        NeonCard(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final q in data.quests)
                _QuestRow(q, data, key: ValueKey(q.id)),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuestRow extends ConsumerWidget {
  const _QuestRow(this.quest, this.data, {super.key});

  final Quest quest;
  final QuestData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final done = data.isDone(quest, today);
    final xp = done
        ? data.done[today]![quest.id]!.xp
        : ref.watch(xpLedgerProvider).value?.forQuest(today).xp;
    final controller = ref.read(questsProvider.notifier);
    final xpOn = ref.watch(xpOnProvider);
    final pill = xp == null || !xpOn
        ? null
        : Pill(
            xp == 0 ? 'Streak only' : '$xp XP',
            color: done ? AppColors.green : AppColors.violet,
          );
    // With large text there is no room for it beside the name.
    final below = MediaQuery.textScalerOf(context).scale(10) > 13;

    Future<void> tick() => saveForXp(
          context,
          controller.setDone(quest.id, done: true),
          // The day is kept, so that Undo also works just after midnight.
          undo: () => controller.setDone(quest.id, done: false, day: today),
          note: (award) async => award.xp == 0
              ? "Done! You already have today's $dailyTaskXpLimit XP from "
                  'to-dos and quests. This still counts for your streak.'
              : '+${award.xp} XP',
        );

    return Semantics(
      onTapHint: done ? null : 'mark as done',
      child: InkWell(
        onTap: done ? null : tick,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Icon(
                  done ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: done ? AppColors.green : AppColors.outline,
                  semanticLabel: done ? 'Done' : 'Not done yet',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quest.name,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              decoration:
                                  done ? TextDecoration.lineThrough : null,
                              color: done ? AppColors.quietText : null,
                            ),
                      ),
                      if (below) ?pill,
                    ],
                  ),
                ),
                if (!below) ...[const SizedBox(width: 8), ?pill],
                if (done)
                  TextButton(
                    onPressed: () => saveForXp(
                      context,
                      controller.setDone(quest.id, done: false),
                    ),
                    child: const Text('Undo'),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the quests are chosen.
class QuestsScreen extends ConsumerWidget {
  const QuestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(questsProvider).value;
    final controller = ref.read(questsProvider.notifier);
    final xpOn = ref.watch(xpOnProvider);
    final quiet = Theme.of(context)
        .textTheme
        .bodyMedium!
        .copyWith(color: AppColors.quietText);

    Future<void> remove(Quest quest, int index) async {
      final messenger = ScaffoldMessenger.of(context);
      if (!await saveChange(context, controller.remove(quest.id))) return;
      showNote(
        messenger,
        'Removed "${quest.name}"',
        action: undoAction(messenger, () => controller.restore(quest, index)),
      );
    }

    Future<void> name([Quest? quest]) async {
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(quest?.name),
      );
      if (name == null || !context.mounted) return;
      await saveChange(
        context,
        quest == null
            ? controller.add(name)
            : controller.rename(quest.id, name),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Daily quests'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: data == null
                ? const CircularProgressIndicator()
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Text(
                          'Small things for every day'
                          '${xpOn ? ', $questXp XP each' : ''}. They '
                          'start fresh each morning, and a quest you leave '
                          'just passes. You tick them yourself: the app does '
                          'not measure steps or anything else.',
                          style: quiet,
                        ),
                      ),
                      SwitchListTile(
                        title: const Text('Show on Today'),
                        value: data.isOn,
                        onChanged: (on) =>
                            saveChange(context, controller.setOn(on)),
                      ),
                      for (final (i, q) in data.quests.indexed)
                        ListTile(
                          key: ValueKey(q.id),
                          title: Text(q.name),
                          onTap: () => name(q),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Change ${q.name}',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => name(q),
                              ),
                              IconButton(
                                tooltip: 'Remove ${q.name}',
                                icon: const Icon(Icons.close),
                                onPressed: () => remove(q, i),
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: data.quests.length < questsPerDay
                            ? FilledButton.icon(
                                icon: const Icon(Icons.add),
                                label: const Text('Add a quest'),
                                onPressed: name,
                              )
                            : Text(
                                'Up to $questsPerDay, so that it stays small. '
                                'Change or remove one to make room.',
                                style: quiet,
                              ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.name);

  /// Null for a new quest.
  final String? name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      return setState(() => _problem = 'Add a name first.');
    }
    Navigator.pop(context, _name.text);
  }

  @override
  Widget build(BuildContext context) => TextGuard([_name], child: AlertDialog(
        scrollable: true,
        title: Text(widget.name == null ? 'New quest' : 'Change quest'),
        content: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Quest',
            error: _problem == null ? null : ProblemText(_problem!),
          ),
          onSubmitted: (_) => _save(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ));
}
