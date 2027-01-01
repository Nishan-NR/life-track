import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A dark card with a thin edge. With a [glow] colour, it lights up.
class NeonCard extends StatelessWidget {
  const NeonCard({
    super.key,
    required this.child,
    this.glow,
    this.color = AppColors.card,
    this.corner,
    this.onTap,
    this.tapHint,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.fromLTRB(16, 6, 16, 6),
  });

  final Widget child;
  final Color? glow;
  final Color color;

  /// Fades from this colour in the top corner to [color].
  final Color? corner;
  final VoidCallback? onTap;

  /// What a tap does, for screen readers.
  final String? tapHint;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final glow = this.glow;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: glow == null ? null : neonGlow(glow),
      ),
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: glow == null
              ? const BorderSide(color: AppColors.divider)
              : BorderSide(color: glow, width: 1.5),
        ),
        child: Semantics(
          onTapHint: onTap == null ? null : tapHint,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              padding: padding,
              decoration: corner == null
                  ? null
                  : BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [corner!, color],
                      ),
                    ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// One line that leads to adding something, in place of an empty list.
class AddLine extends StatelessWidget {
  const AddLine(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => NeonCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Icon(Icons.add, color: context.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleSmall),
            ),
          ],
        ),
      );
}

/// A glowing progress bar. It moves briefly when the value changes.
class GlowBar extends StatelessWidget {
  const GlowBar({
    super.key,
    required this.value,
    required this.label,
    this.height = 12,
    this.color,
  });

  /// From 0 to 1.
  final double value;

  /// For screen readers.
  final String label;
  final double height;

  /// The accent of the section, unless given.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.accent;
    final radius = BorderRadius.circular(height / 2);
    final goal = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(goal * 100).floor()}%',
      child: Container(
        height: height,
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: radius,
          border: Border.all(color: AppColors.divider),
        ),
        child: TweenAnimationBuilder(
          tween: Tween(end: goal),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
          builder: (context, shown, _) => shown <= 0
              ? const SizedBox.shrink()
              : FractionallySizedBox(
                  widthFactor: shown,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: radius,
                      boxShadow: neonGlow(color),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A small label, such as "10 XP".
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                text,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium!
                    .copyWith(color: color),
              ),
            ),
          ],
        ),
      );
}

/// A number with what it counts below it.
class Stat extends StatelessWidget {
  const Stat(this.value, this.label, this.color, {super.key});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: text.headlineSmall!
                  .copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ),
          Text(label, textAlign: TextAlign.center, style: text.bodyMedium),
        ],
      ),
    );
  }
}

/// Says what is wrong, with an icon, so that it never depends on a colour.
class ProblemText extends StatelessWidget {
  const ProblemText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, size: 20, color: AppColors.text),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 18,
              margin: const EdgeInsetsDirectional.only(end: 10),
              decoration: BoxDecoration(
                color: context.accent,
                borderRadius: BorderRadius.circular(2),
                boxShadow: neonGlow(context.accent),
              ),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppColors.quietText,
                    ),
              ),
          ],
        ),
      );
}

/// A short burst of light over a widget, for when something is completed.
///
/// Create it before saving, since the widget may be gone or moved afterwards.
/// It shows nothing if the phone is set to reduce motion. Either way it ignores
/// taps on that spot for a moment, since the next item may just have moved
/// there and a quick second tap would complete it by mistake.
class Burst {
  Burst.over(BuildContext context)
      : _overlay = Overlay.maybeOf(context, rootOverlay: true),
        _visible = !MediaQuery.disableAnimationsOf(context),
        _area = _areaOf(context);

  final OverlayState? _overlay;
  final bool _visible;
  final Rect? _area;

  static Rect? _areaOf(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  void play(String text) {
    final overlay = _overlay, area = _area;
    if (overlay == null || !overlay.mounted || area == null) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned.fromRect(
        rect: area,
        child: AbsorbPointer(
          child: _BurstView(
            text: _visible ? text : null,
            onDone: () => entry.remove(),
          ),
        ),
      ),
    );
    overlay.insert(entry);
  }
}

class _BurstView extends StatefulWidget {
  const _BurstView({required this.text, required this.onDone});

  /// Null to show nothing.
  final String? text;
  final VoidCallback onDone;

  @override
  State<_BurstView> createState() => _BurstViewState();
}

class _BurstViewState extends State<_BurstView> {
  static const _length = Duration(milliseconds: 650);
  static const _size = 220.0;

  // Not the animation's own end, which comes early with reduced motion.
  late final Timer _end = Timer(_length, widget.onDone);

  @override
  void initState() {
    super.initState();
    _end;
  }

  @override
  void dispose() {
    _end.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    if (text == null) return const SizedBox.expand();
    return ExcludeSemantics(
      child: OverflowBox(
        minWidth: _size,
        maxWidth: _size,
        minHeight: _size,
        maxHeight: _size,
        child: TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: _length,
          builder: (context, t, child) => CustomPaint(
            painter: BurstPainter(t),
            child: Opacity(
              opacity: (2 - 2 * t).clamp(0, 1),
              child: Transform.translate(
                offset: Offset(0, -50 * Curves.easeOut.transform(t)),
                child: child,
              ),
            ),
          ),
          child: Center(
            child: Text(
              text,
              style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                color: AppColors.green,
                fontWeight: FontWeight.w800,
                shadows: neonGlow(AppColors.green, strength: 2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Light flying outwards, while [t] goes from 0 to 1.
class BurstPainter extends CustomPainter {
  const BurstPainter(this.t);

  final double t;

  static const _colors = [AppColors.green, AppColors.cyan, AppColors.violet];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final out = Curves.easeOutCubic.transform(t);
    final fade = 1 - t;
    canvas.drawCircle(
      center,
      20 + 60 * out,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * fade
        ..color = AppColors.green.withValues(alpha: 0.7 * fade),
    );
    const sparks = 12;
    for (var i = 0; i < sparks; i++) {
      final angle = 2 * pi * i / sparks;
      final distance = 24 + (i.isEven ? 80 : 60) * out;
      canvas.drawCircle(
        center + Offset.fromDirection(angle, distance),
        4 * fade + 1,
        Paint()..color = _colors[i % 3].withValues(alpha: fade),
      );
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) => old.t != t;
}
