import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../theme/app_theme.dart';
import 'activity_widgets.dart';
import 'back.dart';
import 'forge_screen.dart';
import 'home_shell.dart';
import 'medicine_editor.dart';
import 'neon.dart';
import 'pushup_widgets.dart';
import 'skill_editor.dart';
import 'task_widgets.dart';

/// The one button on Today for adding anything.
class AddButton extends ConsumerWidget {
  const AddButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () async {
          final add = await showModalBottomSheet<_Add>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => const _AddSheet(),
          );
          if (add == null || !context.mounted) return;
          switch (add) {
            case _Add.todo:
              ref.read(addMissionFocusProvider).requestFocus();
            case _Add.workout:
              await Navigator.push(
                context,
                sectionRoute<void>(
                  Section.forge,
                  (_) => const AddWorkoutScreen(),
                ),
              );
            case _Add.pushups:
              await openPushups(context);
            case _Add.skill:
              await addSkill(context);
            case _Add.medicine:
              await openMedicineEditor(context);
          }
        },
      );
}

enum _Add {
  todo(Section.today, Icons.check_circle_outline, 'To-do',
      'For today, a date, or every day'),
  workout(Section.forge, Icons.fitness_center, 'Workout',
      'Start one now, or plan it'),
  pushups(Section.forge, Icons.accessibility_new, 'Pushups',
      'Your daily count'),
  skill(Section.skills, Icons.account_tree_outlined, 'Skill',
      'Something to learn, in small steps'),
  medicine(Section.medicine, Icons.medication_outlined, 'Medicine',
      'With reminders at your times');

  const _Add(this.section, this.icon, this.label, this.about);

  final Section section;
  final IconData icon;
  final String label;
  final String about;
}

class _AddSheet extends StatelessWidget {
  const _AddSheet();

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'What do you want to add?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final add in _Add.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(add.icon, color: add.section.accent),
                  title: Text(add.label),
                  subtitle: Text(add.about),
                  onTap: () => Navigator.pop(context, add),
                ),
            ],
          ),
        ),
      );
}

/// Every way to do a workout: one at any time, or one of the user's own, now or
/// on a date.
class AddWorkoutScreen extends ConsumerWidget {
  const AddWorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forge = ref.watch(forgeProvider);
    final workouts = forge.value?.plan.workouts ?? const [];
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Add a workout'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (ref.watch(activityProvider).hasError)
                  LoadProblem(
                    what: 'workouts',
                    onRetry: () => ref.invalidate(activityProvider),
                  )
                else ...const [
                  SectionTitle('Start now'),
                  ActivityGrid(),
                ],
                const SectionTitle('Your workouts'),
                if (forge.hasError)
                  LoadProblem(
                    what: 'planned workouts',
                    onRetry: () => ref.invalidate(forgeProvider),
                  )
                else ...[
                  for (final w in workouts)
                    WorkoutTile(w, key: ValueKey(w.id)),
                  const NewWorkoutCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
