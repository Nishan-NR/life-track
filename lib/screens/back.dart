import 'package:material_ui/material_ui.dart';

/// The arrow at the top left of every screen that opens on top of another, and
/// of every tab but Today. It does exactly what Android's back does: it closes
/// the keyboard first, and asks before typed text is lost.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          if (View.of(context).viewInsets.bottom > 0) {
            FocusManager.instance.primaryFocus?.unfocus();
          } else {
            Navigator.maybePop(context);
          }
        },
      );
}

/// Asks before leaving a form or a dialog with changes.
class DraftGuard extends StatelessWidget {
  const DraftGuard({super.key, required this.changed, required this.child});

  final bool changed;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !changed,
        onPopInvokedWithResult: (popped, _) async {
          if (popped) return;
          final leave = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Leave without saving?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Discard'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep editing'),
                ),
              ],
            ),
          );
          if (leave == true && context.mounted) Navigator.pop(context);
        },
        child: child,
      );
}

/// A [DraftGuard] that notices by itself when a text has changed.
class TextGuard extends StatefulWidget {
  const TextGuard(
    this.texts, {
    super.key,
    this.changed = false,
    required this.child,
  });

  final List<TextEditingController> texts;

  /// For changes to anything else.
  final bool changed;
  final Widget child;

  @override
  State<TextGuard> createState() => _TextGuardState();
}

class _TextGuardState extends State<TextGuard> {
  late final _before = [for (final t in widget.texts) t.text];
  late final _typing = Listenable.merge(widget.texts);

  @override
  void initState() {
    super.initState();
    _before; // as it is now, before anything is typed
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _typing,
        builder: (_, child) => DraftGuard(
          changed: widget.changed ||
              [
                for (final (i, t) in widget.texts.indexed)
                  t.text.trim() != _before[i].trim(),
              ].contains(true),
          child: child!,
        ),
        child: widget.child,
      );
}
