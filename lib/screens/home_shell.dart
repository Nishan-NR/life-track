import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import '../today/today_plan.dart';
import 'avatar.dart';
import 'calendar_screen.dart';
import 'forge_screen.dart';
import 'missions.dart';
import 'profile_screen.dart';
import 'skill_tree_screen.dart';
import 'today_screen.dart';

/// The tabs, in order. To add one, add it here and give it a page in
/// [HomeShell].
enum HomeTab {
  today('Today', Icons.bolt_outlined),
  calendar('Calendar', Icons.calendar_month_outlined),
  forge('The Forge', Icons.fitness_center),
  skillTree('Skill Tree', Icons.account_tree_outlined);

  const HomeTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

final homeTabProvider =
    NotifierProvider<HomeTabNotifier, HomeTab>(HomeTabNotifier.new);

class HomeTabNotifier extends Notifier<HomeTab> {
  @override
  HomeTab build() => HomeTab.today;

  void show(HomeTab tab) => state = tab;
}

/// The route name of a form, which keeps what was typed there.
const formRoute = 'form';

final appNavigator = GlobalKey<NavigatorState>();

/// Goes to Today from anywhere, for when a reminder is tapped. An open
/// form stays, so that nothing typed there is lost.
void openToday(ProviderContainer container) {
  container.read(homeTabProvider.notifier).show(HomeTab.today);
  appNavigator.currentState?.popUntil(
    (route) => route.isFirst || route.settings.name == formRoute,
  );
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    final tasks = ref.watch(tasksProvider);
    return Scaffold(
      appBar: AppBar(
        leading: tab == HomeTab.today ? const _Avatar() : null,
        title: Text(tab.label),
        actions: [
          if (tab == HomeTab.today) const _Bell(),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: IndexedStack(
              index: tab.index,
              children: [
                for (final t in HomeTab.values)
                  switch (t) {
                    HomeTab.today => const TodayScreen(),
                    HomeTab.calendar => switch (tasks) {
                        AsyncValue(:final value?) => CalendarScreen(value),
                        _ => TasksUnavailable(tasks),
                      },
                    HomeTab.forge => const ForgeScreen(),
                    HomeTab.skillTree => const SkillTreeScreen(),
                  },
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab.index,
        onDestinationSelected: (i) =>
            ref.read(homeTabProvider.notifier).show(HomeTab.values[i]),
        destinations: [
          for (final t in HomeTab.values)
            NavigationDestination(icon: Icon(t.icon), label: t.label),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Your profile',
        padding: EdgeInsets.zero,
        icon: const AvatarFrame(size: 40),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
        ),
      );
}

/// Shows how much is left today, and opens the list.
class _Bell extends ConsumerWidget {
  const _Bell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = ref.watch(todayPlanProvider.select((p) => p.leftWithWorkouts));
    return IconButton(
      tooltip: leftLabel(left),
      icon: Badge(
        isLabelVisible: left > 0,
        label: ExcludeSemantics(child: Text('$left')),
        backgroundColor: AppColors.cyan,
        textColor: AppColors.onCyan,
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const TodayListScreen()),
      ),
    );
  }
}

/// Shown while tasks load, or if they cannot be read.
class TasksUnavailable extends ConsumerWidget {
  const TasksUnavailable(this.tasks, {super.key});

  final AsyncValue<Object?> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) => tasks.hasError
      ? LoadProblem(
          what: 'tasks',
          onRetry: () => ref.invalidate(tasksProvider),
        )
      : const Center(child: CircularProgressIndicator());
}

class LoadProblem extends StatelessWidget {
  const LoadProblem({super.key, required this.what, required this.onRetry});

  final String what;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Your saved $what couldn't be opened. "
              'Nothing has been changed or deleted.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
}
