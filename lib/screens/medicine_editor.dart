import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/clock_time.dart';
import '../core/today.dart';
import '../core/zone.dart';
import '../medicine/medicine.dart';
import '../medicine/medicine_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'medicine_screen.dart';
import 'task_actions.dart';

Future<void> openMedicineEditor(BuildContext context, [Medicine? medicine]) =>
    Navigator.push(
      context,
      sectionRoute<void>(
        Section.medicine,
        (_) => MedicineEditor(medicine),
        settings: const RouteSettings(name: formRoute),
      ),
    );

class MedicineEditor extends ConsumerStatefulWidget {
  const MedicineEditor(this.medicine, {super.key});

  /// Null to add a new one.
  final Medicine? medicine;

  @override
  ConsumerState<MedicineEditor> createState() => _MedicineEditorState();
}

class _MedicineEditorState extends ConsumerState<MedicineEditor> {
  late final _saved = widget.medicine?.latest.details;
  late final _name = TextEditingController(text: _saved?.name);
  late final _note = TextEditingController(text: _saved?.note);
  late final _times = {...?_saved?.times};
  late final _weekdays = {...?_saved?.weekdays};
  late bool _everyDay = _saved?.isEveryDay ?? true;
  bool _fromTomorrow = true;

  /// Apart from the texts.
  bool _changed = false;
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
        change();
        _changed = true;
      });

  MedicineDetails get _details => MedicineDetails(
        name: _name.text,
        note: _note.text,
        times: _times,
        weekdays: _everyDay ? const [1, 2, 3, 4, 5, 6, 7] : _weekdays,
      );

  /// Whether the times or days differ from the ones in force right now. If so,
  /// starting today could add a second dose today, so the user chooses.
  bool get _scheduleChanged {
    final medicine = widget.medicine;
    if (medicine == null || medicine.latest.paused) return false;
    final now = ref.read(zoneProvider).wall(ref.read(clockProvider)());
    final current = medicine.planAt(now);
    return current != null && !current.details.sameScheduleAs(_details);
  }

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    _change(() => _times.add(ClockTime(picked.hour, picked.minute)));
  }

  Future<void> _save() async {
    final details = _details;
    final problem = details.name.isEmpty
        ? 'Add a name first.'
        : details.times.isEmpty
            ? 'Add at least one time.'
            : details.weekdays.isEmpty
                ? 'Choose at least one day.'
                : null;
    setState(() => _problem = problem);
    if (problem != null || _saving) return;

    _saving = true;
    final controller = ref.read(medicineProvider.notifier);
    final medicine = widget.medicine;
    final saved = await saveChange(
      context,
      medicine == null
          ? controller.add(details)
          : controller.edit(
              medicine.id,
              details,
              fromTomorrow: _scheduleChanged && _fromTomorrow,
            ),
    );
    _saving = false;
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget heading(String title) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Text(title, style: text.titleSmall),
        );

    return TextGuard([_name, _note], changed: _changed, child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(widget.medicine == null ? 'Add medicine' : 'Edit medicine'),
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
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Dose note (optional)',
                    helperText: 'In your own words, from the label.',
                    border: OutlineInputBorder(),
                  ),
                ),
                heading('Times'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _times.toList()..sort())
                      InputChip(
                        label: Text(t.label),
                        deleteButtonTooltipMessage: 'Remove ${t.label}',
                        onDeleted: () => _change(() => _times.remove(t)),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add),
                      label: const Text('Add time'),
                      onPressed: _addTime,
                    ),
                  ],
                ),
                heading('Days'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Every day'),
                  value: _everyDay,
                  onChanged: (value) => _change(() => _everyDay = value),
                ),
                if (!_everyDay)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, name) in weekdayNames.indexed)
                        FilterChip(
                          label: Text(name),
                          selected: _weekdays.contains(i + 1),
                          onSelected: (on) => _change(
                            () => on
                                ? _weekdays.add(i + 1)
                                : _weekdays.remove(i + 1),
                          ),
                        ),
                    ],
                  ),
                if (_scheduleChanged) ...[
                  heading('Start the new schedule'),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Tomorrow')),
                      ButtonSegment(value: false, label: Text('Now')),
                    ],
                    selected: {_fromTomorrow},
                    onSelectionChanged: (value) =>
                        _change(() => _fromTomorrow = value.first),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _fromTomorrow
                        ? "Today's doses stay as they are."
                        : "Changes the rest of today. Check that this doesn't "
                            'add a dose you have already taken.',
                    style: text.bodySmall,
                  ),
                ],
                const SizedBox(height: 32),
                if (_problem case final problem?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ProblemText(problem),
                  ),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ),
        ),
      ),
    ));
  }
}
