import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tasks/task_book.dart';
import '../tasks/tasks_controller.dart';
import '../theme/app_theme.dart';
import '../today/today_plan.dart';
import 'add_menu.dart';
import 'avatar.dart';
import 'back.dart';
import 'calendar_screen.dart';
import 'forge_screen.dart';
import 'missions.dart';
import 'profile_screen.dart';
import 'skill_tree_screen.dart';
import 'today_screen.dart';

/// The tabs, in order. To add one, add it here and give it a page in
/// [HomeShell].
enum HomeTab {
  today('Today', Icons.bolt_outlined, Section.today),
  calendar('Calendar', Icons.calendar_month_outlined, Section.calendar),
  forge('The Forge', Icons.fitness_center, Section.forge),
  skillTree('Skill Tree', Icons.account_tree_outlined, Section.skills);

  const HomeTab(this.label, this.icon, this.section);

  final String label;
  final IconData icon;
  final Section section;
}

final homeTabProvider =
    NotifierProvider<HomeTabNotifier, HomeTab>(HomeTabNotifier.new);

class HomeTabNotifier extends Notifier<HomeTab> {
  /// The tabs to go back to, the last one first to leave. Each tab is in it once
  /// at most, so going back always ends at Today.
  final _before = <HomeTab>[];

  @override
  HomeTab build() => HomeTab.today;

  void show(HomeTab tab) {
    if (tab == state) return;
    if (tab == HomeTab.today) {
      _before.clear();
    } else {
      _before.remove(tab);
      if (state != HomeTab.today) _before.add(state);
    }
    state = tab;
  }

  /// One step back: from the year to the month, or else to the tab before.
  void back() {
    if (state == HomeTab.calendar && ref.read(calendarYearProvider)) {
      return ref.read(calendarYearProvider.notifier).show(false);
    }
    state = _before.isEmpty ? HomeTab.today : _before.removeLast();
  }
}

/// Whether the Calendar shows the year and not the month.
final calendarYearProvider =
    NotifierProvider<CalendarYearNotifier, bool>(CalendarYearNotifier.new);

class CalendarYearNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void show(bool year) => state = year;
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
    return PopScope(
      // Back leaves the app only on Today.
      canPop: tab == HomeTab.today,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) ref.read(homeTabProvider.notifier).back();
      },
      child: SectionTheme(tab.section, child: _scaffold(ref, tab, tasks)),
    );
  }

  Widget _scaffold(WidgetRef ref, HomeTab tab, AsyncValue<TaskBook> tasks) {
    return Scaffold(
      appBar: AppBar(
        leading:
            tab == HomeTab.today ? const _Avatar() : const AppBackButton(),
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
                  SectionTheme(t.section, child: switch (t) {
                    HomeTab.today => const TodayScreen(),
                    HomeTab.calendar => switch (tasks) {
                        AsyncValue(:final value?) => CalendarScreen(value),
                        _ => TasksUnavailable(tasks),
                      },
                    HomeTab.forge => const ForgeScreen(),
                    HomeTab.skillTree => const SkillTreeScreen(),
                  }),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: tab == HomeTab.today && tasks.hasValue
          ? const AddButton()
          : null,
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

Future<void> openProfile(BuildContext context) => Navigator.push(
      context,
      sectionRoute<void>(Section.today, (_) => const ProfileScreen()),
    );

class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Your profile',
        padding: EdgeInsets.zero,
        icon: const AvatarFrame(size: 40),
        onPressed: () => openProfile(context),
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
        backgroundColor: context.accent,
        textColor: context.onAccent,
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => Navigator.push(
        context,
        sectionRoute<void>(Section.today, (_) => const TodayListScreen()),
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
          what: 'to-dos',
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
            const Icon(Icons.error_outline, size: 32),
            const SizedBox(height: 8),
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
