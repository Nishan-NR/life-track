import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/forge_controller.dart';
import '../forge/workout.dart';
import 'home_shell.dart';
import 'task_actions.dart';

Future<void> openWorkoutEditor(BuildContext context, [Workout? workout]) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: formRoute),
        builder: (_) => WorkoutEditor(workout),
      ),
    );

/// Asks before leaving a form with changes.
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
                  child: const Text('Leave'),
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

class WorkoutEditor extends ConsumerStatefulWidget {
  const WorkoutEditor(this.workout, {super.key});

  /// Null to add a new one.
  final Workout? workout;

  @override
  ConsumerState<WorkoutEditor> createState() => _WorkoutEditorState();
}

class _WorkoutEditorState extends ConsumerState<WorkoutEditor> {
  late final _name = TextEditingController(text: widget.workout?.name);
  late final _exercises = [
    for (final e in widget.workout?.exercises ?? const <Exercise>[])
      (key: UniqueKey(), exercise: e),
  ];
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

  Future<void> _add() async {
    var another = true;
    while (another && mounted) {
      final result = await _askExercise(context);
      if (result == null || !mounted) return;
      _change(
        () => _exercises.add((key: UniqueKey(), exercise: result.exercise)),
      );
      another = result.another;
    }
  }

  Future<void> _edit(int i) async {
    final result = await _askExercise(context, _exercises[i].exercise);
    if (result == null || !mounted) return;
    _change(
      () => _exercises[i] = (key: _exercises[i].key, exercise: result.exercise),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final problem = name.isEmpty
        ? 'Add a name first.'
        : _exercises.isEmpty
            ? 'Add at least one exercise.'
            : null;
    setState(() => _problem = problem);
    if (problem != null || _saving) return;
    _saving = true;
    final saved = await saveChange(
      context,
      ref.read(forgeProvider.notifier).saveWorkout(
            Workout(
              id: widget.workout?.id ?? ForgeController.newId(),
              name: name,
              exercises: [for (final e in _exercises) e.exercise],
            ),
          ),
    );
    _saving = false;
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => DraftGuard(
        changed: _changed,
        child: Scaffold(
          appBar: AppBar(
            title:
                Text(widget.workout == null ? 'New workout' : 'Edit workout'),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ReorderableListView(
                  padding: const EdgeInsets.all(16),
                  buildDefaultDragHandles: false,
                  onReorderItem: (from, to) => _change(
                    () => _exercises.insert(to, _exercises.removeAt(from)),
                  ),
                  header: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _change(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Workout name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  footer: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add exercise'),
                        onPressed: _add,
                      ),
                      const SizedBox(height: 32),
                      if (_problem case final problem?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(problem),
                        ),
                      FilledButton(onPressed: _save, child: const Text('Save')),
                    ],
                  ),
                  children: [
                    for (final (i, e) in _exercises.indexed)
                      ListTile(
                        key: e.key,
                        contentPadding: EdgeInsets.zero,
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(
                              Icons.drag_handle,
                              semanticLabel: 'Drag to reorder',
                            ),
                          ),
                        ),
                        title: Text(e.exercise.name),
                        subtitle: Text(e.exercise.summary),
                        onTap: () => _edit(i),
                        trailing: PopupMenuButton<void Function()>(
                          tooltip: 'More for ${e.exercise.name}',
                          onSelected: (action) => action(),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: () => _edit(i),
                              child: const Text('Edit'),
                            ),
                            PopupMenuItem(
                              value: () => _change(
                                () => _exercises.insert(
                                  i + 1,
                                  (key: UniqueKey(), exercise: e.exercise),
                                ),
                              ),
                              child: const Text('Copy'),
                            ),
                            PopupMenuItem(
                              value: () =>
                                  _change(() => _exercises.removeAt(i)),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

typedef _ExerciseResult = ({Exercise exercise, bool another});

Future<_ExerciseResult?> _askExercise(
  BuildContext context, [
  Exercise? exercise,
]) =>
    showDialog<_ExerciseResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ExerciseDialog(exercise),
    );

class _ExerciseDialog extends StatefulWidget {
  const _ExerciseDialog(this.exercise);

  final Exercise? exercise;

  @override
  State<_ExerciseDialog> createState() => _ExerciseDialogState();
}

class _ExerciseDialogState extends State<_ExerciseDialog> {
  late final _old = widget.exercise;
  late final _name = TextEditingController(text: _old?.name);
  late final _sets = TextEditingController(text: _old?.sets.toString());
  late final _amount = TextEditingController(text: _old?.amount.toString());
  late final _weight = TextEditingController(text: _old?.weight);
  late final _rest = TextEditingController(text: _old?.rest?.toString());
  late bool _timed = _old?.timed ?? false;
  String? _problem;

  @override
  void dispose() {
    for (final c in [_name, _sets, _amount, _weight, _rest]) {
      c.dispose();
    }
    super.dispose();
  }

  void _close({bool another = false}) {
    final sets = int.tryParse(_sets.text) ?? 0;
    final amount = int.tryParse(_amount.text) ?? 0;
    final rest = int.tryParse(_rest.text) ?? 0;
    final problem = _name.text.trim().isEmpty
        ? 'Add a name first.'
        : sets < 1 || sets > Exercise.mostSets
            ? 'Sets can be 1 to ${Exercise.mostSets}.'
            : amount < 1
                ? 'Add how many ${_timed ? 'seconds' : 'reps'}.'
                : null;
    if (problem != null) return setState(() => _problem = problem);
    Navigator.pop(context, (
      exercise: Exercise(
        name: _name.text.trim(),
        sets: sets,
        amount: amount,
        timed: _timed,
        weight: _weight.text.trim(),
        rest: rest == 0 ? null : rest,
      ),
      another: another,
    ));
  }

  Widget _number(TextEditingController controller, String label) => TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(_old == null ? 'Add exercise' : 'Edit exercise'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: _old == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Exercise'),
            ),
            _number(_sets, 'Sets'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final timed in [false, true])
                  ChoiceChip(
                    label: Text(timed ? 'Seconds' : 'Reps'),
                    selected: _timed == timed,
                    onSelected: (_) => setState(() => _timed = timed),
                  ),
              ],
            ),
            _number(_amount, _timed ? 'Seconds in each set' : 'Reps in each set'),
            TextField(
              controller: _weight,
              textInputAction: TextInputAction.next,
              decoration:
                  const InputDecoration(labelText: 'Weight note (optional)'),
            ),
            _number(_rest, 'Rest in seconds (optional)'),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Semantics(liveRegion: true, child: Text(problem)),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (_old == null)
            TextButton(
              onPressed: () => _close(another: true),
              child: const Text('Save and add another'),
            ),
          FilledButton(onPressed: _close, child: const Text('Save')),
        ],
      );
}
