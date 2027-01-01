import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../forge/forge_controller.dart';
import '../forge/forge_data.dart';
import '../forge/workout_loop.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'forge_widgets.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'medicine_screen.dart';
import 'task_actions.dart';

Future<void> openLoopEditor(BuildContext context, ForgePlan plan) =>
    Navigator.push(
      context,
      sectionRoute<void>(
        Section.forge,
        (_) => LoopEditor(plan),
        settings: const RouteSettings(name: formRoute),
      ),
    );

class LoopEditor extends ConsumerStatefulWidget {
  const LoopEditor(this.plan, {super.key});

  final ForgePlan plan;

  @override
  ConsumerState<LoopEditor> createState() => _LoopEditorState();
}

class _LoopEditorState extends ConsumerState<LoopEditor> {
  late bool _weekly = widget.plan.loop?.isWeekly ?? false;
  late final _slots = [...?widget.plan.loop?.slots];
  late final _weekdays = {...?widget.plan.loop?.weekdays};
  bool _changed = false;
  bool _saving = false;
  String? _problem;

  void _change(VoidCallback change) => setState(() {
        change();
        _changed = true;
        _problem = null;
      });

  Future<void> _addWorkout() async {
    final id = await pickWorkout(context, widget.plan.workouts);
    if (id == null || !mounted) return;
    _change(() => _slots.add(LoopSlot(ForgeController.newId(), id)));
  }

  Future<void> _save() async {
    final empty =
        _weekly ? _weekdays.isEmpty : _slots.every((s) => s.isRest);
    setState(() => _problem = empty ? 'Add at least one workout.' : null);
    if (empty || _saving) return;
    _saving = true;
    final controller = ref.read(forgeProvider.notifier);
    final saved = await saveChange(
      context,
      _weekly
          ? controller.saveWeeklyLoop(_weekdays)
          : controller.saveOrderedLoop(_slots),
    );
    _saving = false;
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final plan = widget.plan;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final weekly in [false, true])
              ChoiceChip(
                label: Text(weekly ? 'By weekday' : 'In order'),
                selected: _weekly == weekly,
                onSelected: (_) => _change(() => _weekly = weekly),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _weekly
              ? 'Each weekday has its own workout. A missed day is simply left.'
              : 'One after the other, then from the start again. A workout '
                  'waits for you until you do it or skip it. Rest days pass by '
                  'themselves.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 16),
      ],
    );
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_weekly)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add workout'),
                onPressed: _addWorkout,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.nightlight_outlined),
                label: const Text('Add rest day'),
                onPressed: () => _change(
                  () => _slots.add(LoopSlot(ForgeController.newId(), null)),
                ),
              ),
            ],
          ),
        const SizedBox(height: 32),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ProblemText(problem),
          ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
    const padding = EdgeInsets.all(16);
    return DraftGuard(
      changed: _changed,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Your loop'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _weekly
                  ? ListView(
                      padding: padding,
                      children: [
                        header,
                        for (final (i, name) in weekdayNames.indexed)
                          Row(
                            children: [
                              Expanded(child: Text(name)),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: DropdownButton<String?>(
                                  isExpanded: true,
                                  itemHeight: null,
                                  value: _weekdays[i + 1],
                                  items: [
                                    const DropdownMenuItem(child: Text('Rest')),
                                    for (final w in plan.workouts)
                                      DropdownMenuItem(
                                        value: w.id,
                                        child: Text(w.name),
                                      ),
                                  ],
                                  onChanged: (id) => _change(
                                    () => id == null
                                        ? _weekdays.remove(i + 1)
                                        : _weekdays[i + 1] = id,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        footer,
                      ],
                    )
                  : ReorderableListView(
                      padding: padding,
                      buildDefaultDragHandles: false,
                      onReorderItem: (from, to) => _change(
                        () => _slots.insert(to, _slots.removeAt(from)),
                      ),
                      header: header,
                      footer: footer,
                      children: [
                        for (final (i, slot) in _slots.indexed)
                          ListTile(
                            key: ValueKey(slot.id),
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
                            title: Text(
                              '${i + 1}. '
                              '${plan.workout(slot.workoutId)?.name ?? 'Rest day'}',
                            ),
                            trailing: IconButton(
                              tooltip: 'Remove from the loop',
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  _change(() => _slots.removeAt(i)),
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
}
