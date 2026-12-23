import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tasks/tasks_controller.dart';
import 'calendar_screen.dart';
import 'level_screen.dart';
import 'medicine_screen.dart';
import 'today_screen.dart';

/// The open tab: Today, Calendar, Medicine or Level.
final homeTabProvider =
    NotifierProvider<HomeTabNotifier, int>(HomeTabNotifier.new);

class HomeTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void show(int tab) => state = tab;
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  static const _titles = ['Today', 'Calendar', 'Medicine', 'Level'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    final tasks = ref.watch(tasksProvider);
    return Scaffold(
      appBar: AppBar(title: Text(_titles[tab])),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: IndexedStack(
              index: tab,
              children: [
                // Problems with tasks must not hide today's medicine.
                TodayScreen(tasks),
                switch (tasks) {
                  AsyncValue(:final value?) => CalendarScreen(value),
                  _ => TasksUnavailable(tasks),
                },
                const MedicineScreen(),
                const LevelScreen(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: ref.read(homeTabProvider.notifier).show,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Calendar',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            label: 'Medicine',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            label: 'Level',
          ),
        ],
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
