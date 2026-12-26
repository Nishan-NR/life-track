import 'package:material_ui/material_ui.dart';

import '../levels/level_progress.dart';
import '../levels/xp_config.dart' show challengeXp;
import '../theme/app_theme.dart';
import 'boss.dart';
import 'neon.dart';

/// Shows that a new level has opened. Call it right after a boss was beaten,
/// with the [progress] since then. Nothing is saved, so it never comes up for
/// levels reached earlier.
Future<void> showLevelUp(NavigatorState navigator, LevelProgress progress) =>
    navigator.push(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: MediaQuery.disableAnimationsOf(navigator.context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        pageBuilder: (_, _, _) => LevelUpScreen(progress),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );

class LevelUpScreen extends StatelessWidget {
  const LevelUpScreen(this.progress, {super.key});

  final LevelProgress progress;

  static const _length = Duration(milliseconds: 1200);
  static const _size = 220.0;

  @override
  Widget build(BuildContext context) {
    final level = progress.current!;
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyLarge!.copyWith(color: AppColors.quietText);
    final title = level.title.isEmpty ? level.name : level.title;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                      'Level up!',
                      textAlign: TextAlign.center,
                      style: text.headlineMedium!.copyWith(
                        color: AppColors.cyan,
                        fontWeight: FontWeight.w800,
                        shadows: neonGlow(AppColors.cyan, strength: 2),
                      ),
                    ),
                  ),
                  Center(child: _number(context)),
                  Text('You are now', textAlign: TextAlign.center, style: quiet),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: text.displaySmall!.copyWith(
                      fontWeight: FontWeight.w800,
                      shadows: neonGlow(AppColors.violet, strength: 2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Boss beaten, +$challengeXp XP',
                    textAlign: TextAlign.center,
                    style: text.titleMedium!.copyWith(color: AppColors.green),
                  ),
                  const SizedBox(height: 24),
                  NeonCard(
                    margin: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Next: ${level.name}', style: text.titleMedium),
                        const SizedBox(height: 4),
                        Text(level.challenge, style: text.bodyLarge),
                        const SizedBox(height: 4),
                        Text(
                          progress.bossOpen
                              ? bossToGo(progress)
                              : 'Boss: ${bossToGo(progress)}',
                          style: text.bodyMedium!
                              .copyWith(color: AppColors.quietText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Let's go"),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The new number, with one burst of light.
  Widget _number(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Level ${progress.index + 1}',
      excludeSemantics: true,
      child: TweenAnimationBuilder(
        tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
        duration: still ? Duration.zero : _length,
        builder: (context, t, child) => CustomPaint(
          painter: BurstPainter(t),
          child: Transform.scale(
            scale: 0.6 + 0.4 * Curves.easeOutBack.transform(t),
            child: child,
          ),
        ),
        child: SizedBox.square(
          dimension: _size,
          child: Center(
            child: Container(
              width: 120,
              height: 120,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accentCard,
                border: Border.all(color: AppColors.violet, width: 3),
                boxShadow: neonGlow(AppColors.violet, strength: 2),
              ),
              child: FittedBox(
                child: Text(
                  '${progress.index + 1}',
                  style: const TextStyle(
                    color: AppColors.violet,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
