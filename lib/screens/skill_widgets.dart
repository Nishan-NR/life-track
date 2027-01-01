import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../levels/levels_controller.dart';
import '../levels/xp_config.dart' show skillChallengeXp, skillTopicXp;
import '../skills/skill.dart';
import '../skills/skills_controller.dart';
import '../theme/app_theme.dart';
import 'neon.dart';
import 'skill_editor.dart';
import 'skill_import_screen.dart';
import 'skill_screen.dart';

/// Such as "Level 2 of 3, 5 of 9 done". A skill with a single level has no
/// level numbers.
String skillLabel(Skill skill) => [
      if (skill.levels.length > 1)
        skill.isDone
            ? 'All levels done'
            : 'Level ${skill.index + 1} of ${skill.levels.length}',
      '${skill.done} of ${skill.total} done',
    ].join(', ');

/// The skills the user added, and the way to add one.
class YourSkills extends ConsumerWidget {
  const YourSkills({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skills = ref.watch(skillsProvider).value?.skills ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Your skills'),
        for (final skill in skills) _SkillCard(skill, key: ValueKey(skill.id)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add a skill'),
              onPressed: () => addSkill(context),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Add from a file'),
              onPressed: () => addSkillFromFile(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard(this.skill, {super.key});

  final Skill skill;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return NeonCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      onTap: () => openSkill(context, skill.id),
      tapHint: 'open this skill',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(skill.name, style: text.titleMedium),
                Text(
                  skillLabel(skill),
                  style: text.bodyMedium!.copyWith(color: AppColors.quietText),
                ),
                const SizedBox(height: 8),
                GlowBar(
                  value: skill.done / skill.total,
                  label: 'Progress in ${skill.name}',
                  height: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, color: AppColors.quietText),
        ],
      ),
    );
  }
}

/// One level of a skill, with its topics and challenges. Without an [onTap],
/// it only shows them.
class SkillLevelCard extends ConsumerWidget {
  const SkillLevelCard(
    this.skill,
    this.index, {
    super.key,
    this.onTap,
    this.preview = false,
  });

  final Skill skill;
  final int index;
  final void Function(SkillItem item)? onTap;

  /// Shows everything, before the skill is added.
  final bool preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsXp = !preview && ref.watch(xpOnProvider);
    final level = skill.levels[index];
    final isCurrent = index == skill.index;
    final isLocked = index > skill.index;
    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        // Opens the next level by itself when it is reached.
        key: ValueKey('$index/$isCurrent'),
        initiallyExpanded: preview || isCurrent,
        shape: const Border(),
        leading: preview || skill.levels.length == 1
            ? null
            : Icon(
                level.isDone
                    ? Icons.check_circle
                    : isLocked
                        ? Icons.lock_outline
                        : Icons.lock_open,
                color: level.isDone ? AppColors.green : context.accent,
              ),
        title: Text(
          skill.levels.length == 1 ? 'Steps' : 'Level ${index + 1}',
        ),
        subtitle: !preview && skill.levels.length == 1
            ? null
            : Text(
                preview
                    ? '${countLabel(level.topics.length, 'topic')}, '
                        '${countLabel(level.challenges.length, 'challenge')}'
                    : '${level.done} of ${level.items.length} done',
              ),
        // So that the titles use the whole width.
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Without challenges there is only one kind, which needs no title.
          if (level.topics.isNotEmpty &&
              (showsXp || level.challenges.isNotEmpty))
            _GroupTitle('Topics', showsXp ? '$skillTopicXp XP each' : null),
          for (final item in level.topics) _tile(context, item, isLocked),
          if (level.challenges.isNotEmpty)
            _GroupTitle(
              'Challenges',
              showsXp ? '$skillChallengeXp XP each' : null,
            ),
          for (final item in level.challenges) _tile(context, item, isLocked),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, SkillItem item, bool isLocked) {
    final size = item.size;
    final onTap = this.onTap;
    final subtitle = size == null ? null : Text(size.label);
    if (preview) {
      return ListTile(
        dense: true,
        leading: Icon(
          item.isDone
              ? Icons.check_circle
              : item.isChallenge
                  ? Icons.emoji_events_outlined
                  : Icons.menu_book_outlined,
          color: item.isDone
              ? AppColors.green
              : item.isChallenge
                  ? context.accent
                  : AppColors.quietText,
        ),
        title: Text(item.text),
        subtitle: subtitle,
      );
    }
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: AppColors.green,
      checkColor: AppColors.onGreen,
      title: Text(item.text),
      subtitle: subtitle,
      value: item.isDone,
      // A finished item can always be unticked, also if an earlier level was
      // opened again.
      onChanged: onTap == null || (isLocked && !item.isDone)
          ? null
          : (_) => onTap(item),
    );
  }
}

String countLabel(int count, String what) =>
    '$count $what${count == 1 ? '' : 's'}';

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text, this.trailing);

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .labelLarge!
        .copyWith(color: context.accent);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(text, style: style),
          if (trailing != null) Text(trailing!, style: style),
        ],
      ),
    );
  }
}
