import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/forge_controller.dart';
import '../forge/lift_controller.dart';
import '../forge/lifts.dart';
import '../forge/weight.dart';
import '../forge/workout.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'exercise_checks.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'lift_widgets.dart';
import 'task_actions.dart';

Future<void> openWorkoutEditor(BuildContext context, [Workout? workout]) =>
    Navigator.push(
      context,
      sectionRoute<void>(
        Section.forge,
        (_) => WorkoutEditor(workout),
        settings: const RouteSettings(name: formRoute),
      ),
    );

class WorkoutEditor extends ConsumerStatefulWidget {
  const WorkoutEditor(this.workout, {super.key});

  /// Null to add a new one.
  final Workout? workout;

  @override
  ConsumerState<WorkoutEditor> createState() => _WorkoutEditorState();
}

class _WorkoutEditorState extends ConsumerState<WorkoutEditor> {
  // Stays the same if saving has to be tried again.
  late final _id = widget.workout?.id ?? ForgeController.newId();
  late final _name = TextEditingController(text: widget.workout?.name);
  late final _exercises = [
    for (final e in widget.workout?.exercises ?? const <Exercise>[])
      (key: UniqueKey(), exercise: e),
  ];
  /// Weights typed for exercises, and new names that keep the old history. Saved
  /// together with the workout.
  final _weights = <(String, Weight)>[];
  final _units = <(String, WeightUnit?)>[];
  final _renamed = <(String, String)>[];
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
      final result = await _askExercise(context, ref.read(liftBookProvider));
      if (result == null || !mounted) return;
      _change(() {
        _exercises.add((key: UniqueKey(), exercise: result.exercise));
        _keep(result);
      });
      another = result.another;
    }
  }

  Future<void> _edit(int i) async {
    final old = _exercises[i].exercise;
    final result =
        await _askExercise(context, ref.read(liftBookProvider), old);
    if (result == null || !mounted) return;
    _change(() {
      _exercises[i] = (key: _exercises[i].key, exercise: result.exercise);
      _keep(result);
      if (result.same) _renamed.add((old.name, result.exercise.name));
    });
  }

  void _keep(_ExerciseResult result) {
    if (result.choice case (:final unit)?) {
      _units.add((result.exercise.name, unit));
    }
    if (result.weight case final weight?) {
      _weights.add((result.exercise.name, weight));
    }
  }

  Future<void> _saveAll(Workout workout) async {
    final lifts = ref.read(liftSetupProvider.notifier);
    await ref.read(forgeProvider.notifier).saveWorkout(workout);
    bool isIn(String name) =>
        workout.exercises.any((e) => liftKey(e.name) == liftKey(name));
    while (_renamed.isNotEmpty) {
      final (from, to) = _renamed.first;
      await lifts.rename(from, to);
      _renamed.removeAt(0);
    }
    while (_units.isNotEmpty) {
      final (name, unit) = _units.first;
      if (isIn(name)) await lifts.setUnit(name, unit);
      _units.removeAt(0);
    }
    while (_weights.isNotEmpty) {
      final (name, weight) = _weights.first;
      if (isIn(name)) await lifts.choose(name, weight: weight);
      _weights.removeAt(0);
    }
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
      _saveAll(
        Workout(
          id: _id,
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
            leading: const AppBackButton(),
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
                          child: ProblemText(problem),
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

typedef _ExerciseResult = ({
  Exercise exercise,
  bool another,

  /// The weight for next time, if it was changed.
  Weight? weight,

  /// Whether it has a weight and in which unit, if that was chosen.
  ({WeightUnit? unit})? choice,

  /// Whether a new name keeps the best and history.
  bool same,
});

Future<_ExerciseResult?> _askExercise(
  BuildContext context,
  LiftBook book, [
  Exercise? exercise,
]) =>
    showDialog<_ExerciseResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ExerciseDialog(book, exercise),
    );

class _ExerciseDialog extends StatefulWidget {
  const _ExerciseDialog(this.book, this.exercise);

  final LiftBook book;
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

  /// Null until something is chosen here. Until then an exercise keeps what it
  /// had, a note such as "20 kg" gives its unit, and a new one has no weight.
  ({WeightUnit? unit})? _chosen;

  WeightUnit? get _unit {
    if (_chosen case (:final unit)?) return unit;
    final name = _old?.name ?? _name.text;
    if (widget.book.hasChoice(name)) return widget.book.choiceOf(name);
    return switch (_old?.weighted) {
      true => widget.book.unitOf(name),
      false => null,
      null => Weight.fromNote(_weight.text)?.unit ?? widget.book.choiceOf(name),
    };
  }

  late final Weight? _before = _old == null
      ? null
      : widget.book.lift(_old.name)?.working ?? _old.noteWeight;
  late String _oldWorking = _shown;
  late final _working = TextEditingController(text: _oldWorking);

  String get _shown => switch (_unit) {
        null => '',
        final unit => _before?.numberIn(unit) ?? '',
      };

  void _choose(WeightUnit? unit) => setState(() {
        // What was typed stays as it is, and what was saved is converted.
        final untouched = _working.text == _oldWorking;
        _chosen = (unit: unit);
        if (unit == null) return;
        _oldWorking = _shown;
        if (untouched) _working.text = _oldWorking;
      });
  bool _keepHistory = true;

  bool get _usesWeight => !_timed && _unit != null;

  /// Whether the name changed to one without a history of its own.
  bool get _canKeepHistory {
    final old = _old;
    if (old == null || _name.text.trim().isEmpty) return false;
    final lift = widget.book.lift(old.name);
    return lift != null &&
        liftKey(_name.text) != liftKey(old.name) &&
        widget.book.lift(_name.text) == null;
  }
  String? _problem;

  @override
  void dispose() {
    for (final c in [_name, _sets, _amount, _weight, _working, _rest]) {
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
        weighted: _timed ? _old?.weighted : _unit != null,
        rest: rest == 0 ? null : rest,
      ),
      another: another,
      weight: _usesWeight && _working.text != _oldWorking
          ? Weight.typed(_working.text, _unit!)
          : null,
      choice: _chosen,
      same: _canKeepHistory && _keepHistory,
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
  Widget build(BuildContext context) => TextGuard(
        [_name, _sets, _amount, _weight, _working, _rest],
        changed: _timed != (_old?.timed ?? false) || _chosen != null,
        child: AlertDialog(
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
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Exercise'),
            ),
            if (_canKeepHistory)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text('Keep the best and history of "${_old!.name}"'),
                value: _keepHistory,
                onChanged: (on) => setState(() => _keepHistory = on!),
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
            if (!_timed)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: WeightPicker(
                  labelAbove: true,
                  value: _unit,
                  onChanged: _choose,
                ),
              ),
            if (_usesWeight)
              TextField(
                controller: _working,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                inputFormatters: [weightFormatter],
                decoration: InputDecoration(
                  labelText: 'Weight for next time, ${_unit!.name}',
                ),
              ),
            TextField(
              controller: _weight,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.next,
              decoration:
                  const InputDecoration(labelText: 'Note (optional)'),
            ),
            _number(_rest, 'Rest in seconds (optional)'),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: ProblemText(problem),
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
      ),
      );
}
