import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../levels/level_progress.dart';
import '../theme/app_theme.dart';
import 'home_shell.dart';

/// Changes each time the boss should be scrolled to on the Skill Tree.
final bossRequestProvider =
    NotifierProvider<BossRequest, int>(BossRequest.new);

class BossRequest extends Notifier<int> {
  @override
  int build() => 0;

  /// Opens the Skill Tree at the boss.
  void show() {
    ref.read(homeTabProvider.notifier).show(HomeTab.skillTree);
    state++;
  }
}

/// What is left before the boss opens, such as "3 steps and 80 XP to go".
String bossToGo(LevelProgress progress) {
  final xp = progress.xpToGo, steps = progress.stepsToGo;
  final left = [
    if (steps > 0) steps == 1 ? '1 step' : '$steps steps',
    if (xp > 0) '$xp XP',
  ];
  return left.isEmpty ? 'The boss is open' : '${left.join(' and ')} to go';
}

/// The way to the boss, under the level on Today. It only opens the Skill Tree.
class BossButton extends ConsumerWidget {
  const BossButton(this.progress, {super.key});

  final LevelProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = progress.bossOpen;
    final text = Theme.of(context).textTheme;
    final front = open ? AppColors.onViolet : AppColors.violet;
    final radius = BorderRadius.circular(12);
    return MergeSemantics(
      child: Semantics(
        button: true,
        onTapHint: 'open the Skill Tree at the boss',
        child: BossGlow(
          open: open,
          radius: radius,
          child: Material(
            color: open ? AppColors.violet : AppColors.background,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: const BorderSide(color: AppColors.violet, width: 2),
            ),
            child: InkWell(
              onTap: ref.read(bossRequestProvider.notifier).show,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                child: Row(
                  children: [
                    Icon(open ? Icons.lock_open : Icons.lock, color: front),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            open ? 'Fight the boss' : 'Boss challenge',
                            style: text.titleMedium!.copyWith(
                              color: front,
                              fontWeight: FontWeight.w800,
                              shadows: open ? null : neonGlow(front),
                            ),
                          ),
                          Text(
                            open
                                ? 'The challenge is open'
                                : 'Locked: ${bossToGo(progress)}',
                            style: text.bodyMedium!.copyWith(
                              color: open ? front : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: front),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The light around the boss. When the boss is or becomes [open], it flares up
/// once and then stays brighter. With reduced motion it just is brighter.
class BossGlow extends StatelessWidget {
  const BossGlow({
    super.key,
    required this.open,
    required this.radius,
    required this.child,
  });

  final bool open;
  final BorderRadius radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
        key: ValueKey(open),
        tween: Tween(begin: open ? 0.0 : 1.0, end: 1.0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 900),
        builder: (context, t, child) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: AppColors.violet.withValues(alpha: open ? 0.7 : 0.4),
                blurRadius: open ? 20 : 12,
                // Out and back again.
                spreadRadius: open ? 1 + 40 * t * (1 - t) : 0,
              ),
            ],
          ),
          child: child,
        ),
        child: child,
      );
}
