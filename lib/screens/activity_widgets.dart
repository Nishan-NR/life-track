import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/activity.dart';
import '../forge/activity_controller.dart';
import '../forge/health.dart';
import '../forge/health_controller.dart';
import '../theme/app_theme.dart';
import 'activity_editor.dart';
import 'activity_screen.dart';
import 'exercise_checks.dart';
import 'forge_widgets.dart';
import 'neon.dart';
import 'task_actions.dart';

/// The icons a workout can have, by the name that is saved. A name can be added
/// but never taken out, since saved workouts use it.
const activityIcons = <String, IconData>{
  'run': Icons.directions_run,
  'walk': Icons.directions_walk,
  'bike': Icons.directions_bike,
  'jump': Icons.sports_gymnastics,
  'weights': Icons.fitness_center,
  'stretch': Icons.self_improvement,
  'swim': Icons.pool,
  'hike': Icons.hiking,
  'row': Icons.rowing,
  'fight': Icons.sports_mma,
  'football': Icons.sports_soccer,
  'basketball': Icons.sports_basketball,
  'volleyball': Icons.sports_volleyball,
  'cricket': Icons.sports_cricket,
  'tennis': Icons.sports_tennis,
  'whistle': Icons.sports,
  'skate': Icons.skateboarding,
  'dance': Icons.music_note,
  'stairs': Icons.stairs,
  'heart': Icons.favorite_outline,
  'timer': Icons.timer_outlined,
  'star': Icons.star_outline,
};

IconData activityIcon(String name) =>
    activityIcons[name] ?? Icons.fitness_center;

/// The name of the workout that is started, planned or not. Only one can be.
String? startedWorkout(WidgetRef ref) =>
    ref.read(activityProvider).value?.session?.activity.name ??
    startedPlannedWorkout(ref);

/// The six workouts and the user's own.
class ActivityGrid extends ConsumerWidget {
  const ActivityGrid({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(activityProvider).value;
    if (data == null) return const SizedBox.shrink();
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : 3;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final width =
              ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final a in data.setup.all)
                _Tile(
                  key: ValueKey('activity-${a.id}'),
                  width: width,
                  icon: activityIcon(a.icon),
                  name: a.name,
                  on: data.session?.activity.id == a.id,
                  onTap: () => openActivity(context, a.id),
                ),
              _Tile(
                width: width,
                icon: Icons.add,
                name: 'Add your own',
                onTap: () => openActivityEditor(context),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.width,
    required this.icon,
    required this.name,
    required this.onTap,
    this.on = false,
  });

  final double width;
  final IconData icon;
  final String name;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Semantics(
          button: true,
          child: NeonCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            glow: on ? context.accent : null,
            onTap: onTap,
            child: Column(
              children: [
                Icon(icon, color: context.accent, size: 30),
                const SizedBox(height: 8),
                // Room for two lines, so that all tiles are as tall.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: MediaQuery.textScalerOf(context).scale(40),
                  ),
                  child: Center(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The started workout, so it is found again after leaving its screen.
class OpenActivityCard extends ConsumerWidget {
  const OpenActivityCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(activityProvider).value?.session;
    if (session == null) return const SizedBox.shrink();
    return NeonCard(
      glow: context.accent,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActionRow(
            icon: activityIcon(session.activity.icon),
            title: session.activity.name,
            text: session.activity.tracking == Tracking.sets
                ? session.setsDone == 1
                    ? '1 set done'
                    : '${session.setsDone} sets done'
                : session.paused
                    ? 'Paused'
                    : 'Started',
            action: FilledButton(
              onPressed: () => openActivity(context, session.activity.id),
              child: const Text('Continue'),
            ),
          ),
          ActivityChecks(session),
        ],
      ),
    );
  }
}

/// Offers to connect Health Connect, or says what is wrong. Shows nothing when
/// all is well.
class HealthNotice extends ConsumerWidget {
  const HealthNotice({super.key, this.whenUnsupported});

  /// What to say on a device without Health Connect, if anything.
  final String? whenUnsupported;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    final data = health.value;
    final controller = ref.read(healthProvider.notifier);
    final (String, String?, Future<void> Function()?) notice;
    if (health.hasError) {
      notice = (
        "Your saved steps couldn't be opened. Nothing has been deleted.",
        'Try again',
        () async => ref.invalidate(healthProvider),
      );
    } else if (data == null) {
      return const SizedBox.shrink();
    } else {
      switch (data.status) {
        case HealthStatus.unsupported:
          final text = whenUnsupported;
          if (text == null) return const SizedBox.shrink();
          notice = (text, null, null);
        case HealthStatus.needsInstall:
          notice = (
            'Steps and runs come from Health Connect. Install or update it '
                'first.',
            'Get Health Connect',
            controller.install,
          );
        case HealthStatus.off:
          notice = (
            'Get your steps, distance and runs from Health Connect. Life_Track '
                'only reads them, and they stay on this phone.',
            'Connect',
            () => _connect(context, ref),
          );
        case HealthStatus.on:
          if (!data.problem) return const SizedBox.shrink();
          notice = (
            "Health Connect couldn't be read just now. This is what was saved.",
            'Try again',
            controller.sync,
          );
      }
    }
    final (text, button, action) = notice;
    return NeonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            text,
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: AppColors.quietText),
          ),
          if (button != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: action, child: Text(button)),
          ],
        ],
      ),
    );
  }

  Future<void> _connect(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    var allowed = false;
    try {
      allowed = await ref.read(healthProvider.notifier).connect();
    } catch (e) {
      debugPrint('Connecting Health Connect failed: $e');
    }
    // After two refusals, Android no longer shows the question.
    if (!allowed) {
      showNote(
        messenger,
        'Not connected. You can also allow Life_Track in your phone\'s '
        'settings, under Health Connect.',
      );
    }
  }
}

/// Today's steps from the phone.
class StepsCard extends ConsumerWidget {
  const StepsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(healthProvider).value;
    if (data == null || data.status != HealthStatus.on) {
      return const HealthNotice(
        whenUnsupported: 'Steps come from Health Connect on an Android phone. '
            'You can still use the timer.',
      );
    }
    final today = data.days[ref.watch(todayProvider)] ?? const HealthDay();
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        NeonCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HealthStats(today, stepsLabel: 'Steps today'),
              if (today.steps == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'No steps yet. If this stays at 0, turn on sharing with '
                    "Health Connect in your phone's health app.",
                    textAlign: TextAlign.center,
                    style: text.bodySmall!.copyWith(color: AppColors.quietText),
                  ),
                ),
              const SizedBox(height: 4),
              TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Update steps'),
                onPressed: ref.read(healthProvider.notifier).sync,
              ),
            ],
          ),
        ),
        const HealthNotice(),
      ],
    );
  }
}

/// The steps and distance of a day.
class HealthStats extends StatelessWidget {
  const HealthStats(this.day, {super.key, this.stepsLabel = 'Steps'});

  final HealthDay day;
  final String stepsLabel;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stat(
              MaterialLocalizations.of(context).formatDecimal(day.steps),
              stepsLabel,
              context.accent,
            ),
          ),
          if (day.meters > 0)
            Expanded(
              child: Stat(
                '${(day.meters / 1000).toStringAsFixed(1)} km',
                'Distance',
                context.accent,
              ),
            ),
        ],
      );
}
