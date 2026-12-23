import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../tasks/task.dart';
import '../tasks/task_rules.dart';
import '../tasks/tasks_controller.dart';
import 'dose_widgets.dart';
import 'home_shell.dart';
import 'task_actions.dart';
import 'task_widgets.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen(this.tasks, {super.key});

  final AsyncValue<List<Task>> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = this.tasks.value;
    if (tasks == null) {
      return ListView(
        children: [const TodayDoses(), TasksUnavailable(this.tasks)],
      );
    }
    final today = ref.watch(todayProvider);
    final focus = tasks.focusOn(today);
    final open = tasks.openOn(today);
    final finished = tasks.finishedOn(today);
    final earlier = tasks.toMoveOrDrop(today);
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        const QuickAdd(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              const TodayDoses(),
              if (focus.isNotEmpty)
                Card.filled(
                  color: colors.primaryContainer,
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Heading('Focus'),
                      for (final t in focus) TaskTile(t, key: ValueKey(t.id)),
                    ],
                  ),
                ),
              for (final t in open) TaskTile(t, key: ValueKey(t.id)),
              if (focus.isEmpty && open.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    finished.isEmpty
                        ? 'Nothing planned for today.'
                        : "That's everything for today.",
                    textAlign: TextAlign.center,
                  ),
                ),
              if (finished.isNotEmpty) ...[
                const _Heading('Done'),
                for (final t in finished) TaskTile(t, key: ValueKey(t.id)),
              ],
              if (earlier.isNotEmpty) _MoveOrDrop(earlier, today),
            ],
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

class _MoveOrDrop extends ConsumerWidget {
  const _MoveOrDrop(this.tasks, this.today);

  final List<Task> tasks;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(tasksProvider.notifier);

    Future<void> move(Task task, Day day) => saveChange(
          context,
          controller.edit(task.id, title: task.title, day: day),
        );

    return Card.outlined(
      margin: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        title: const Text('Move or drop?'),
        subtitle: Text(
          tasks.length == 1
              ? '1 task from an earlier day'
              : '${tasks.length} tasks from earlier days',
        ),
        children: [
          for (final t in tasks)
            Column(
              key: ValueKey(t.id),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TaskTile(t),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => move(t, today),
                        child: const Text('Move to today'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final day = await pickDay(context, ref);
                          if (day != null && context.mounted) {
                            await move(t, day);
                          }
                        },
                        child: const Text('Pick a date'),
                      ),
                      TextButton(
                        onPressed: () => dropTask(context, ref, t),
                        child: const Text('Drop'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
