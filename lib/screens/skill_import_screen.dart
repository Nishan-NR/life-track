import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../levels/levels_controller.dart';
import '../skills/skill.dart';
import '../skills/skill_file.dart';
import '../skills/skill_files.dart';
import '../skills/skill_planner.dart';
import '../skills/skills_controller.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'skill_screen.dart';
import 'skill_widgets.dart';
import 'task_actions.dart';

/// Adds a skill from a file, or updates one, and then opens it.
Future<void> addSkillFromFile(BuildContext context) async {
  final navigator = Navigator.of(context);
  final id = await navigator.push(
    sectionRoute<String>(
      Section.skills,
      (_) => const SkillImportScreen(),
      settings: const RouteSettings(name: formRoute),
    ),
  );
  if (id == null || !navigator.mounted) return;
  // Not on top of the skill that was updated.
  navigator.popUntil((route) => route.isFirst);
  await openSkill(navigator.context, id);
}

/// Get the question file, fill it in, and choose it. The questions can also be
/// answered right here.
class SkillImportScreen extends ConsumerStatefulWidget {
  const SkillImportScreen({super.key});

  @override
  ConsumerState<SkillImportScreen> createState() => _SkillImportScreenState();
}

class _SkillImportScreenState extends ConsumerState<SkillImportScreen> {
  final _text = TextEditingController();
  bool _typing = false;

  /// The text before anything was typed.
  String _empty = '';
  String? _fileName;
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _saveTemplate() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final text = await rootBundle.loadString(skillTemplate);
      final saved =
          await ref.read(skillFilesProvider).save('my-skill.txt', text);
      if (saved) {
        showNote(messenger, 'Saved. Fill it in, then choose it here.');
      }
    } catch (e) {
      debugPrint('Saving the question file failed: $e');
      showNote(
        messenger,
        "The file couldn't be saved. You can answer the questions here.",
      );
    }
  }

  Future<void> _showExample() async {
    final text = await rootBundle.loadString(skillExample);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('A filled-in example'),
        content: SingleChildScrollView(child: Text(text.trim())),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFile() async {
    try {
      final file = await ref.read(skillFilesProvider).open();
      if (file == null || !mounted) return;
      _text.text = file.text;
      _fileName = file.name;
      await _check();
    } on SkillFileProblem catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } catch (e) {
      debugPrint('Opening a skill file failed: $e');
      if (mounted) {
        setState(() => _problem = "That file couldn't be opened.");
      }
    }
  }

  Future<void> _type() async {
    final text = await rootBundle.loadString(skillTemplate);
    if (!mounted) return;
    setState(() {
      if (_text.text.trim().isEmpty) _text.text = _empty = text;
      _typing = true;
    });
  }

  /// Shows the levels, or what is wrong.
  Future<void> _check() async {
    final navigator = Navigator.of(context);
    final Skill skill;
    try {
      skill = planSkill(parseSkillFile(_text.text, fileName: _fileName), id: '');
    } on SkillFileProblem catch (e) {
      setState(() {
        _problem = e.message;
        _typing = true; // to put it right here
      });
      return;
    }
    setState(() => _problem = null);
    final id = await navigator.push(
      sectionRoute<String>(
        Section.skills,
        (_) => _PreviewScreen(skill),
        settings: const RouteSettings(name: formRoute),
      ),
    );
    if (id != null && navigator.mounted) navigator.pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final problem = _problem;
    return ListenableBuilder(
      listenable: _text,
      builder: (_, child) => DraftGuard(
        changed: _text.text.trim() != _empty.trim() &&
            _text.text.trim().isNotEmpty,
        child: child!,
      ),
      child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Add from a file'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NeonCard(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('1. Get the question file',
                            style: text.titleMedium),
                        const SizedBox(height: 4),
                        const Text(
                          'A text file with 5 questions about your skill. Fill '
                          'it in on your phone or computer.',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            OutlinedButton(
                              onPressed: _saveTemplate,
                              child: const Text('Save question file'),
                            ),
                            TextButton(
                              onPressed: _showExample,
                              child: const Text('See an example'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  NeonCard(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('2. Add your answers', style: text.titleMedium),
                        const SizedBox(height: 4),
                        const Text(
                          'The app puts your topics and challenges into '
                          'levels. You see them before anything is added.',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            FilledButton(
                              onPressed: _openFile,
                              child: const Text('Choose my file'),
                            ),
                            if (!_typing)
                              TextButton(
                                onPressed: _type,
                                child: const Text('Answer here instead'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (problem != null)
                    Semantics(
                      liveRegion: true,
                      child: NeonCard(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        color: AppColors.accentQuiet,
                        child: Row(
                          children: [
                            Icon(Icons.info_outline,
                                color: context.accent),
                            const SizedBox(width: 12),
                            Expanded(child: Text(problem)),
                          ],
                        ),
                      ),
                    ),
                  if (_typing) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _text,
                      minLines: 8,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Your answers',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _check,
                      child: const Text('Show the levels'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

/// The levels as they will be. Closes with the id of the added skill.
class _PreviewScreen extends ConsumerWidget {
  const _PreviewScreen(this.planned);

  final Skill planned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(skillsProvider).value;
    final old = saved?.named(planned.name);
    final skill =
        old == null ? planned : SkillsController.keepTicks(old, planned);
    final topics = skill.items.where((i) => !i.isChallenge).length;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(skill.name),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(
                  '${countLabel(skill.levels.length, 'level')}, '
                  '${countLabel(topics, 'topic')}, '
                  '${countLabel(skill.total - topics, 'challenge')}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  old == null
                      ? 'Not right? Go back, and change the order or add '
                          '(easy), (medium) or (hard) after a challenge.'
                      : 'You already have this skill, so this updates it. What '
                          'you ticked stays ticked'
                          '${ref.watch(xpOnProvider) ? ', and your XP stays' : ''}.',
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < skill.levels.length; i++)
                  SkillLevelCard(skill, i, preview: true),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: saved == null ? null : () => _add(context, ref),
            child: Text(old == null ? 'Add skill' : 'Update skill'),
          ),
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final navigator = Navigator.of(context);
    final change = ref.read(skillsProvider.notifier).add(planned);
    if (!await saveChange(context, change)) return;
    final id = await change;
    if (navigator.mounted) navigator.pop(id);
  }
}
