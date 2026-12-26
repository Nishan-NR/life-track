import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/activity.dart';
import '../forge/activity_controller.dart';
import '../forge/forge_controller.dart';
import '../theme/app_theme.dart';
import 'activity_widgets.dart';
import 'home_shell.dart';
import 'task_actions.dart';
import 'workout_editor.dart';

Future<void> openActivityEditor(BuildContext context, [Activity? activity]) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: formRoute),
        builder: (_) => ActivityEditor(activity),
      ),
    );

/// A workout of the user's own: a name, an icon and how it is tracked.
class ActivityEditor extends ConsumerStatefulWidget {
  const ActivityEditor(this.activity, {super.key});

  /// Null to add a new one.
  final Activity? activity;

  @override
  ConsumerState<ActivityEditor> createState() => _ActivityEditorState();
}

class _ActivityEditorState extends ConsumerState<ActivityEditor> {
  late final _name = TextEditingController(text: widget.activity?.name);
  late String? _icon = widget.activity?.icon;
  late Tracking? _tracking = widget.activity?.tracking;
  bool _changed = false;
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
        change();
        _changed = true;
        _problem = null;
      });

  Future<void> _save() async {
    final name = _name.text.trim();
    final icon = _icon, tracking = _tracking;
    final others = ref.read(activityProvider).value?.setup.all ?? const [];
    final problem = name.isEmpty
        ? 'Add a name first.'
        : others.any((a) =>
                a.id != widget.activity?.id && sameExercise(a.name, name))
            ? 'You already have "$name".'
            : icon == null
                ? 'Pick an icon.'
                : tracking == null
                    ? 'Choose timer, or sets and reps.'
                    : null;
    setState(() => _problem = problem);
    if (problem != null || _saving) return;
    _saving = true;
    final saved = await saveChange(
      context,
      ref.read(activityProvider.notifier).saveCustom(
            Activity(
              id: widget.activity?.id ?? ForgeController.newId(),
              name: name,
              icon: icon!,
              tracking: tracking!,
            ),
          ),
    );
    _saving = false;
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DraftGuard(
      changed: _changed,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.activity == null ? 'Add your own workout' : 'Edit workout',
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 30,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => _change(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Icon', style: text.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final MapEntry(:key, :value)
                          in activityIcons.entries)
                        IconButton(
                          key: ValueKey('icon-$key'),
                          tooltip: 'Icon: $key',
                          isSelected: _icon == key,
                          iconSize: 28,
                          padding: const EdgeInsets.all(12),
                          style: IconButton.styleFrom(
                            foregroundColor: _icon == key
                                ? AppColors.cyan
                                : AppColors.quietText,
                            side: BorderSide(
                              width: 2,
                              color: _icon == key
                                  ? AppColors.cyan
                                  : Colors.transparent,
                            ),
                          ),
                          icon: Icon(value),
                          onPressed: () => _change(() => _icon = key),
                        ),
                    ],
                  ),
                  // The history needs it to stay the same.
                  if (widget.activity == null) ...[
                    const SizedBox(height: 24),
                    Text('Track it by', style: text.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final t in Tracking.values)
                          ChoiceChip(
                            label: Text(
                              t == Tracking.timer ? 'Timer' : 'Sets and reps',
                            ),
                            selected: _tracking == t,
                            onSelected: (_) => _change(() => _tracking = t),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 32),
                  if (_problem case final problem?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Semantics(liveRegion: true, child: Text(problem)),
                    ),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
