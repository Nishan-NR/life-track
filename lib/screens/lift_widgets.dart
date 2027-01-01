import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/today.dart';
import '../forge/lift_controller.dart';
import '../forge/lifts.dart';
import '../forge/pushup_controller.dart';
import '../forge/weight.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'exercise_checks.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'pushup_widgets.dart';
import 'task_actions.dart';

/// Lets only a number with up to two decimals be typed.
final weightFormatter = TextInputFormatter.withFunction(
  (old, next) => RegExp(r'^\d{0,4}([.,]\d{0,2})?$').hasMatch(next.text)
      ? next
      : old,
);

/// One set to do: its weight, if there can be one, its reps, and a tick.
class SetRow extends StatefulWidget {
  const SetRow({
    super.key,
    required this.number,
    required this.reps,
    required this.weight,
    required this.unit,
    required this.done,
    required this.onReps,
    required this.onWeight,
    required this.onTick,
  });

  final int number;
  final int? reps;
  final Weight? weight;

  /// Null for no weight.
  final WeightUnit? unit;
  final bool done;
  final Future<void> Function(int? reps) onReps;
  final Future<void> Function(Weight? weight) onWeight;

  /// Saves the tick, and says so itself if that fails.
  final Future<void> Function(bool ticked) onTick;

  @override
  State<SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<SetRow> {
  late final _reps = TextEditingController(text: widget.reps?.toString());
  late final _weight =
      TextEditingController(text: _shownWeight);

  String? get _shownWeight => switch (widget.unit) {
        null => null,
        final unit => widget.weight?.numberIn(unit),
      };

  @override
  void didUpdateWidget(SetRow old) {
    super.didUpdateWidget(old);
    // The same weight in the other unit. What is saved stays as it was typed.
    if (old.unit != widget.unit) {
      _weight.text = _shownWeight ?? '';
    }
  }

  @override
  void dispose() {
    _reps.dispose();
    _weight.dispose();
    super.dispose();
  }

  int? get _typedReps {
    final reps = int.tryParse(_reps.text) ?? 0;
    return reps > 0 ? reps : null;
  }

  Future<void> _tick() async {
    FocusScope.of(context).unfocus();
    await widget.onTick(!widget.done);
  }

  Widget _field(
    TextEditingController controller,
    String label,
    double width,
    TextInputFormatter formatter,
    Future<void> Function() onChanged, {
    bool decimal = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final field = TextField(
      controller: controller,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [formatter, LengthLimitingTextInputFormatter(7)],
      // So that typing replaces the number that was filled in.
      onTap: () => controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      ),
      onChanged: (_) => saveChange(context, onChanged()),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
    return _large
        ? Expanded(child: field)
        : SizedBox(width: scaler.scale(width), child: field);
  }

  /// Whether the text is so large that the name of the set needs its own line.
  bool get _large => MediaQuery.textScalerOf(context).scale(10) > 13;

  @override
  Widget build(BuildContext context) {
    final SetRow(:done, :number) = widget;
    final title = Text('Set $number');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_large)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: title,
            ),
          Row(
            children: [
              if (!_large) Expanded(child: title),
              if (widget.unit case final unit?) ...[
                _field(
                  _weight,
                  unit.name,
                  76,
                  weightFormatter,
                  () => widget.onWeight(Weight.typed(_weight.text, unit)),
                  decimal: true,
                ),
                const SizedBox(width: 8),
              ],
              _field(
                _reps,
                'Reps',
                64,
                FilteringTextInputFormatter.digitsOnly,
                () => widget.onReps(_typedReps),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip:
                    done ? 'Set $number is done' : 'Mark set $number as done',
                isSelected: done,
                iconSize: 32,
                icon: Icon(
                  done ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: done ? AppColors.green : AppColors.outline,
                ),
                onPressed: _tick,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// For example "Now 45 kg, best 50 kg". Null if nothing is known yet.
String? liftLabel(Lift? lift, WeightUnit unit) => lift?.working == null
    ? null
    : [
        'Now ${lift!.working!.label(unit)}',
        if (lift.best case final best?) 'best ${best.label(unit)}',
      ].join(', ');

/// The line below the name of an exercise, which opens its weights.
class LiftLine extends ConsumerWidget {
  const LiftLine(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(liftBookProvider);
    final label = liftLabel(book.lift(name), book.unitOf(name));
    if (label == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openLift(context, name),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium!
                      .copyWith(color: context.accent),
                ),
              ),
              Icon(Icons.chevron_right, color: context.accent, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// The best of pushups and of every exercise with a weight, in The Forge.
class BestsSection extends ConsumerWidget {
  const BestsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(liftSetupProvider).hasError) {
      return LoadProblem(
        what: 'weights',
        onRetry: () => ref.invalidate(liftSetupProvider),
      );
    }
    final book = ref.watch(liftBookProvider);
    final pushups = ref.watch(pushupProvider).value;
    final best = pushups?.best;
    final lifts = book.all;
    if (best == null && lifts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Bests'),
        NeonCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (best != null)
                ListTile(
                  title: const Text('Pushups'),
                  subtitle: Text('Best $best in a day'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPushups(context),
                ),
              for (final l in lifts)
                ListTile(
                  key: ValueKey('lift-${l.key}'),
                  title: Text(l.name),
                  subtitle: Text(liftLabel(l, book.unitOf(l.name))!),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openLift(context, l.name),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> openLift(BuildContext context, String name) => Navigator.push(
      context,
      sectionRoute<void>(Section.forge, (_) => LiftScreen(name)),
    );

/// The best, the weight for next time and the history of one exercise.
class LiftScreen extends ConsumerWidget {
  const LiftScreen(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(liftBookProvider);
    final lift = book.lift(name);
    final unit = book.unitOf(name);
    final today = ref.watch(todayProvider);
    final controller = ref.read(liftSetupProvider.notifier);
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    final best = lift?.best;

    bool isLeft(LiftLog log) =>
        book.setup.left.contains(LiftSetup.leftId(log.id, lift!.key));

    Future<void> leaveOut(LiftLog log, {required bool left}) => saveChange(
          context,
          controller.leaveOut(log.id, lift!.key, left: left),
        );

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(lift?.name ?? name),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                NeonCard(
                  glow: context.accent,
                  color: AppColors.accentCard,
                  corner: context.corner,
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stat(
                              best?.label(unit) ?? '-',
                              best == null ? 'Best' : 'Best, x ${lift!.bestReps}',
                              context.accent,
                            ),
                          ),
                          Expanded(
                            child: Stat(
                              lift?.working?.label(unit) ?? '-',
                              'Next time',
                              context.accent,
                            ),
                          ),
                        ],
                      ),
                      if (lift?.raise case final raise?) ...[
                        const SizedBox(height: 8),
                        RaiseNote(lift!, raise, unit),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        [
                          'A heavier set is a new best once all its planned '
                              'reps are done. The next weight then moves '
                              'halfway up to it.',
                          if (lift?.plan case final plan?)
                            'Without a plan, $plan ${plan == 1 ? 'rep is' : 'reps are'} a full set.',
                        ].join(' '),
                        textAlign: TextAlign.center,
                        style: text.bodySmall!
                            .copyWith(color: AppColors.quietText),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Change weight or reps'),
                        onPressed: () => _change(context, ref, lift, unit),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: WeightPicker(
                    value: book.choiceOf(name),
                    onChanged: (unit) =>
                        saveChange(context, controller.setUnit(name, unit)),
                  ),
                ),
                const SectionTitle('History'),
                if (lift == null || lift.logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text('Not done yet.', style: quiet),
                  )
                else
                  for (final log in lift.logs.reversed)
                    ListTile(
                      title: Text(dayLabel(context, log.day, today)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              liftsLabel(log.sets, unit),
                              if (isLeft(log))
                                'not counted for the best'
                              else if (book.recordOf(log.id, log.name) != null)
                                'new best',
                            ].join(', '),
                          ),
                          // For a typing mistake.
                          if (isLeft(log) || log.id == lift.bestLog)
                            TextButton(
                              style: const ButtonStyle(
                                padding:
                                    WidgetStatePropertyAll(EdgeInsets.zero),
                              ),
                              onPressed: () =>
                                  leaveOut(log, left: !isLeft(log)),
                              child: Text(
                                isLeft(log) ? 'Count it' : "Don't count this",
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Lift? lift,
    WeightUnit unit,
  ) async {
    final result = await showDialog<_LiftResult>(
      context: context,
      builder: (_) => _LiftDialog(lift, unit),
    );
    if (result == null || !context.mounted) return;
    await saveChange(
      context,
      ref
          .read(liftSetupProvider.notifier)
          .choose(name, weight: result.weight, reps: result.reps),
    );
  }
}

/// What a new best did to the weight for next time, with a way to keep the old
/// one.
class RaiseNote extends ConsumerWidget {
  const RaiseNote(this.lift, this.raise, this.unit, {super.key});

  final Lift lift;
  final LiftRecord raise;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'New best: ${raise.best.label(unit)}. Next time: '
            '${raise.to.label(unit)}.',
            style: Theme.of(context)
                .textTheme
                .titleSmall!
                .copyWith(color: context.accent),
          ),
          TextButton(
            style: const ButtonStyle(
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
            ),
            onPressed: () => saveChange(
              context,
              ref
                  .read(liftSetupProvider.notifier)
                  .choose(lift.name, weight: raise.from),
            ),
            child: Text('Keep ${raise.from.label(unit)}'),
          ),
        ],
      );
}

/// Shows the new bests of a workout that was just finished, if there are any.
Future<void> showNewBests(
  BuildContext context,
  String logId,
) async {
  final book = ProviderScope.containerOf(context, listen: false)
      .read(liftBookProvider);
  final names = [
    for (final l in book.all)
      if (book.recordOf(logId, l.name) != null) l.name,
  ];
  if (names.isEmpty) return;
  await showDialog<void>(
    context: context,
    builder: (context) => SectionTheme(
      Section.forge,
      child: AlertDialog(
      scrollable: true,
      title: const Text('New best!'),
      content: Consumer(builder: (context, ref, _) {
        final book = ref.watch(liftBookProvider);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final name in names)
              if (book.lift(name) case final lift?) ...[
                Text(lift.name, style: Theme.of(context).textTheme.titleMedium),
                if (lift.raise case final raise?)
                  RaiseNote(lift, raise, book.unitOf(name))
                else
                  Text(liftLabel(lift, book.unitOf(name)) ?? ''),
                const SizedBox(height: 12),
              ],
          ],
        );
      }),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Good'),
        ),
      ],
    )),
  );
}

typedef _LiftResult = ({Weight? weight, int? reps});

class _LiftDialog extends StatefulWidget {
  const _LiftDialog(this.lift, this.unit);

  final Lift? lift;
  final WeightUnit unit;

  @override
  State<_LiftDialog> createState() => _LiftDialogState();
}

class _LiftDialogState extends State<_LiftDialog> {
  late final _old = widget.lift?.working?.numberIn(widget.unit) ?? '';
  late final _oldReps = widget.lift?.plan?.toString() ?? '';
  late final _weight = TextEditingController(text: _old);
  late final _reps = TextEditingController(text: _oldReps);
  String? _problem;

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  void _save() {
    final weight = Weight.typed(_weight.text, widget.unit);
    final reps = int.tryParse(_reps.text) ?? 0;
    if (weight == null && _weight.text != _old) {
      return setState(() => _problem = 'Type a weight first.');
    }
    // Only what was changed, so that a converted number is never saved.
    Navigator.pop<_LiftResult?>(
      context,
      _weight.text == _old && _reps.text == _oldReps
          ? null
          : (
              weight: _weight.text == _old ? null : weight,
              reps: reps > 0 && _reps.text != _oldReps ? reps : null,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => TextGuard(
        [_weight, _reps],
        child: AlertDialog(
          scrollable: true,
          title: Text(widget.lift?.name ?? 'Weight'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _weight,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [weightFormatter],
                decoration: InputDecoration(
                  labelText: 'Weight for next time, ${widget.unit.name}',
                  error: _problem == null ? null : ProblemText(_problem!),
                ),
              ),
              TextField(
                controller: _reps,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  labelText: 'Reps in a full set, without a plan',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      );
}
