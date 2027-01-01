import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../skills/skill.dart';
import '../skills/skill_file.dart' show longestSkillName;
import '../skills/skills_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'skill_import_screen.dart';
import 'skill_screen.dart';
import 'task_actions.dart';

Route<String> _form(Skill? skill) => sectionRoute<String>(
      Section.skills,
      (_) => SkillEditor(skill),
      settings: const RouteSettings(name: formRoute),
    );

/// Adds a skill, and then opens it.
Future<void> addSkill(BuildContext context) async {
  final navigator = Navigator.of(context);
  final id = await navigator.push(_form(null));
  if (id != null && navigator.mounted) await openSkill(navigator.context, id);
}

Future<void> editSkill(BuildContext context, Skill skill) =>
    Navigator.push(context, _form(skill));

/// A skill's name and its steps, one field for each. A skill from a file keeps
/// its levels. Closes with the id of the skill.
class SkillEditor extends ConsumerStatefulWidget {
  const SkillEditor(this.skill, {super.key});

  /// Null to add a new one.
  final Skill? skill;

  @override
  ConsumerState<SkillEditor> createState() => _SkillEditorState();
}

class _StepField {
  _StepField([this.id, String text = ''])
      : text = TextEditingController(text: text);

  /// Null for a new step.
  final String? id;
  final TextEditingController text;
  final focus = FocusNode();

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

class _SkillEditorState extends ConsumerState<SkillEditor> {
  late final _name = TextEditingController(text: widget.skill?.name);
  late final List<List<_StepField>> _levels = [
    if (widget.skill case final skill?)
      for (final level in skill.levels)
        [for (final i in level.items) _StepField(i.id, i.text)]
    else
      [_StepField()],
  ];

  /// Removed fields, which may still be on screen for a moment.
  final _removed = <_StepField>[];
  bool _changed = false;
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    for (final f in [..._levels.expand((l) => l), ..._removed]) {
      f.dispose();
    }
    super.dispose();
  }

  void _edited() => setState(() {
        _changed = true;
        _problem = null;
      });

  void _add(List<_StepField> level, [int? at]) {
    final field = _StepField();
    level.insert(at ?? level.length, field);
    _edited();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => field.focus.requestFocus());
  }

  void _remove(List<_StepField> level, _StepField field) {
    level.remove(field);
    _removed.add(field);
    _edited();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    final levels = [
      for (final level in _levels)
        [
          for (final f in level)
            if (f.text.text.trim().isNotEmpty) (id: f.id, text: f.text.text),
        ],
    ];
    final steps = levels.fold(0, (sum, l) => sum + l.length);
    final same = ref.read(skillsProvider).value?.named(name);
    final problem = name.isEmpty
        ? 'Give the skill a name.'
        : steps == 0
            ? 'Add at least one step.'
            : same != null && same.id != widget.skill?.id
                ? 'You already have a skill called "${same.name}".'
                : null;
    if (problem != null) return setState(() => _problem = problem);
    _saving = true;
    final navigator = Navigator.of(context);
    final change = ref
        .read(skillsProvider.notifier)
        .save(widget.skill?.id, name, levels);
    final saved = await saveChange(context, change);
    _saving = false;
    if (saved && navigator.mounted) navigator.pop(await change);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.skill == null;
    final text = Theme.of(context).textTheme;
    final problem = _problem;
    return DraftGuard(
      changed: _changed,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(isNew ? 'Add a skill' : 'Edit skill'),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _name,
                      autofocus: isNew,
                      maxLength: longestSkillName,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Skill',
                        hintText: 'Such as Guitar',
                        counterText: '',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => _edited(),
                    ),
                    for (final (i, level) in _levels.indexed) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 20, bottom: 4),
                        child: Semantics(
                          header: true,
                          child: Text(
                            _levels.length == 1 ? 'Steps' : 'Level ${i + 1}',
                            style: text.titleMedium,
                          ),
                        ),
                      ),
                      for (final (n, field) in level.indexed)
                        Padding(
                          key: ObjectKey(field),
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: field.text,
                                  focusNode: field.focus,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  // A long step wraps, and Enter still goes on.
                                  maxLines: null,
                                  keyboardType: TextInputType.text,
                                  textInputAction: TextInputAction.next,
                                  decoration: InputDecoration(
                                    labelText: 'Step ${n + 1}',
                                    border: const OutlineInputBorder(),
                                  ),
                                  onChanged: (_) => _edited(),
                                  // Goes on to a new step, so that they can be
                                  // typed one after another.
                                  onSubmitted: (typed) {
                                    if (typed.trim().isNotEmpty) {
                                      _add(level, level.indexOf(field) + 1);
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove step ${n + 1}',
                                icon: const Icon(Icons.close),
                                onPressed: () => _remove(level, field),
                              ),
                            ],
                          ),
                        ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Add a step'),
                          onPressed: () => _add(level),
                        ),
                      ),
                    ],
                    if (problem != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ProblemText(problem),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _save,
                      child: Text(isNew ? 'Add skill' : 'Save'),
                    ),
                    if (isNew) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => addSkillFromFile(context),
                        child: const Text('Add from a file instead'),
                      ),
                    ],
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
