import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../levels/levels_controller.dart';
import '../skills/skill.dart';
import '../skills/skills_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'neon.dart';
import 'skill_editor.dart';
import 'skill_import_screen.dart';
import 'skill_tree_screen.dart';
import 'skill_widgets.dart';
import 'task_actions.dart';

Future<void> openSkill(BuildContext context, String id) => Navigator.push(
      context,
      sectionRoute<void>(Section.skills, (_) => SkillScreen(id)),
    );

/// One of the user's own skills, with all its levels.
class SkillScreen extends ConsumerWidget {
  const SkillScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skill = ref.watch(skillsProvider).value?.find(id);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(skill?.name ?? 'Skill'),
        actions: [
          if (skill != null)
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => editSkill(context, skill),
                  child: const Text('Edit skill'),
                ),
                PopupMenuItem(
                  value: () => addSkillFromFile(context),
                  child: const Text('Update from a file'),
                ),
                PopupMenuItem(
                  value: () => _remove(context, ref, skill),
                  child: const Text('Remove skill'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: skill == null
                ? const Text('This skill was removed.')
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      Text(
                        skillLabel(skill),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      GlowBar(
                        value: skill.done / skill.total,
                        label: 'Progress in ${skill.name}',
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Change name or steps'),
                          onPressed: () => editSkill(context, skill),
                        ),
                      ),
                      if (skill.levels.length > 1) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Tick everything in a level to open the next one.',
                        ),
                      ],
                      const SizedBox(height: 8),
                      for (var i = 0; i < skill.levels.length; i++)
                        SkillLevelCard(
                          skill,
                          i,
                          onTap: (item) => toggleSkillItem(context, ref, skill, item),
                        ),
                      if (skill.resources.isNotEmpty)
                        ResourceList(skill.resources),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Ticks a topic or challenge, or unticks it.
Future<void> toggleSkillItem(
  BuildContext context,
  WidgetRef ref,
  Skill skill,
  SkillItem item,
) {
  final controller = ref.read(skillsProvider.notifier);
  final done = !item.isDone;
  // What is new since this tick, or null.
  Future<String?> news() async {
    final now = (await ref.read(skillsProvider.future)).find(skill.id);
    if (now == null || now.index <= skill.index) return null;
    return now.isDone
        ? 'You finished ${now.levels.length == 1 ? '' : 'every level of '}'
            '${now.name}!'
        : 'Level ${now.index + 1} of ${now.name} is open!';
  }

  return saveForXp(
    context,
    controller.setDone(skill.id, item.id, done: done),
    undo: done
        ? () => controller.setDone(skill.id, item.id, done: false)
        : null,
    plain: () async => await news() ?? 'Done!',
    note: (award) async =>
        ['+${award.xp} XP', ?await news()].join('. '),
  );
}

Future<void> _remove(BuildContext context, WidgetRef ref, Skill skill) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final xpOn = ref.read(xpOnProvider);
  final change = ref.read(skillsProvider.notifier).remove(skill.id);
  if (!await saveChange(context, change)) return;
  final undo = await change;
  if (navigator.mounted) navigator.pop();
  showNote(
    messenger,
    'Removed "${skill.name}"${xpOn ? '. Its XP is still yours.' : ''}',
    action: undoAction(messenger, undo),
  );
}
