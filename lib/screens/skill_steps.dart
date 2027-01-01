import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../skills/skill.dart';
import '../skills/skills_controller.dart';
import '../theme/app_theme.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'skill_editor.dart';
import 'skill_screen.dart';

/// How many skills show their next step on Today.
const _mostOnToday = 3;

/// The next open step of each skill on Today, and the steps ticked today.
class SkillSteps extends ConsumerWidget {
  const SkillSteps({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(skillsProvider);
    if (saved.hasError) {
      return LoadProblem(
        what: 'skills',
        onRetry: () => ref.invalidate(skillsProvider),
      );
    }
    final skills = saved.value?.skills;
    if (skills == null) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final open = [for (final s in skills) if (!s.isDone) s];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in open.take(_mostOnToday))
          _StepCard(
            s,
            s.levels[s.index].items.firstWhere((i) => !i.isDone),
            key: ValueKey('step-${s.id}'),
          ),
        if (open.isEmpty)
          AddLine(
            skills.isEmpty ? 'No skills yet. Add one' : 'Add another skill',
            onTap: () => addSkill(context),
          ),
        if (open.length > _mostOnToday)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton(
                onPressed: () => ref
                    .read(homeTabProvider.notifier)
                    .show(HomeTab.skillTree),
                child: const Text('See all skills'),
              ),
            ),
          ),
        for (final s in skills)
          for (final i in s.items)
            if (i.award?.day == today)
              _StepCard(s, i, key: ValueKey('done-${s.id}-${i.id}')),
      ],
    );
  }
}

/// One step that is ticked with a tap anywhere on it.
class _StepCard extends ConsumerWidget {
  const _StepCard(this.skill, this.item, {super.key});

  final Skill skill;
  final SkillItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final done = item.isDone;
    void toggle() => toggleSkillItem(context, ref, skill, item);
    return NeonCard(
      onTap: done ? null : toggle,
      tapHint: 'mark as done',
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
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
                  item.text,
                  style: text.titleSmall!.copyWith(
                    fontSize: 16,
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? AppColors.quietText : null,
                  ),
                ),
                Text(
                  skill.name,
                  style: text.bodyMedium!.copyWith(color: AppColors.quietText),
                ),
              ],
            ),
          ),
          if (done)
            TextButton(onPressed: toggle, child: const Text('Undo'))
          else
            IconButton(
              tooltip: 'Open ${skill.name}',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => openSkill(context, skill.id),
            ),
        ],
      ),
    );
  }
}
