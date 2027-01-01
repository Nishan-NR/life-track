import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../forge/forge_config.dart';
import '../forge/pushup_controller.dart';
import '../forge/pushups.dart';
import '../theme/app_theme.dart';
import 'back.dart';
import 'forge_widgets.dart';
import 'home_shell.dart';
import 'neon.dart';
import 'task_actions.dart';

/// Pushups in The Forge: today's count, or a way to start or go on.
class ForgePushups extends ConsumerWidget {
  const ForgePushups({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(pushupProvider);
    if (saved.hasError) {
      return LoadProblem(
        what: 'pushups',
        onRetry: () => ref.invalidate(pushupProvider),
      );
    }
    final pushups = saved.value;
    if (pushups == null) return const SizedBox.shrink();
    if (pushups.due) return const PushupCard();
    final controller = ref.read(pushupProvider.notifier);
    return NeonCard(
      child: ActionRow(
        icon: _icon,
        title: 'Pushups',
        text: pushups.active
            ? 'Paused'
            : 'A number for every day, in one go or several.',
        action: FilledButton(
          onPressed: () async {
            if (pushups.active) {
              await saveChange(context, controller.setPaused(false));
              return;
            }
            await startPushups(context, ref, pushups);
          },
          child: Text(pushups.active ? 'Resume' : 'Start'),
        ),
      ),
    );
  }
}

/// Asks for the daily count, and starts.
Future<void> startPushups(
  BuildContext context,
  WidgetRef ref,
  Pushups pushups,
) async {
  final count = await askNumber(
    context,
    title: 'Pushups a day',
    label: 'How many?',
    initial: pushups.days.isEmpty
        ? pushupStart
        : pushups.countOn(ref.read(todayProvider)),
    least: 1,
  );
  if (count == null || !context.mounted) return;
  await saveChange(context, ref.read(pushupProvider.notifier).begin(count));
}

const _icon = Icons.accessibility_new;

/// Today's pushups: how many are done, and quick ways to add more. Shows
/// nothing when they are not due.
class PushupCard extends ConsumerWidget {
  const PushupCard({super.key, this.opens = true});

  /// Whether the title opens [PushupScreen].
  final bool opens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pushups = ref.watch(pushupProvider).value;
    if (pushups == null || !pushups.due) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final total = pushups.totalOn(today);
    final done = pushups.days[today]?.done ?? false;
    final goal = pushups.days[today]?.goal ?? pushups.countOn(today);
    final controller = ref.read(pushupProvider.notifier);
    final row = ActionRow(
      icon: done ? Icons.check_circle : _icon,
      iconColor: done ? AppColors.green : context.accent,
      title: 'Pushups',
      text: !done
          ? '$total of $goal'
          : total > goal
              ? '$total done, ${total - goal} more than $goal'
              : '$total of $goal done',
    );
    return NeonCard(
      color: done ? AppColors.accentCard : AppColors.card,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (opens)
            InkWell(
              onTap: () => openPushups(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(child: row),
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.quietText,
                    ),
                  ],
                ),
              ),
            )
          else
            row,
          const SizedBox(height: 8),
          GlowBar(
            value: total / goal,
            label: 'Pushups today',
            color: done ? AppColors.green : context.accent,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final n in pushupSteps)
                OutlinedButton(
                  style: _small,
                  onPressed: () => saveChange(context, controller.add(n)),
                  child: Text('+$n', semanticsLabel: 'Add $n pushups'),
                ),
              OutlinedButton(
                style: _small,
                onPressed: () async {
                  final n = await askNumber(
                    context,
                    title: 'Add pushups',
                    label: 'How many did you do?',
                    least: 1,
                  );
                  if (n == null || !context.mounted) return;
                  await saveChange(context, controller.add(n));
                },
                child: const Text('Other'),
              ),
              if (!done)
                FilledButton(
                  style: _small,
                  onPressed: () => saveChange(context, controller.complete()),
                  child: Text(
                    'Done',
                    semanticsLabel: 'All $goal pushups are done',
                  ),
                ),
              if (pushups.days[today]?.adds.isNotEmpty ?? false)
                TextButton(
                  style: _small,
                  onPressed: () => saveChange(context, controller.undo()),
                  child: const Text('Undo'),
                ),
            ],
          ),
          _NewBest(pushups, today),
        ],
      ),
    );
  }

  /// So that all of them fit on one line of a phone.
  static const _small = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
    minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  );
}

/// Says what a new best of today or yesterday does to the count, and offers to
/// keep the old one.
class _NewBest extends ConsumerWidget {
  const _NewBest(this.pushups, this.today);

  final Pushups pushups;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yesterday = today.addDays(-1);
    final record = pushups.records[today];
    final raisedToday = pushups.raiseAfter(today);
    final raisedBefore = record == null ? pushups.raiseAfter(yesterday) : null;
    final raise = raisedToday ?? raisedBefore;
    if (record == null && raise == null) return const SizedBox.shrink();
    final text = raisedToday != null
        ? 'New best: ${raisedToday.best}. From tomorrow: ${raisedToday.to} a '
            'day.'
        : raisedBefore != null
            ? 'New best yesterday: ${raisedBefore.best}. Now '
                '${raisedBefore.to} a day.'
            : 'New best: ${record!.best}. From tomorrow: '
                '${pushups.countOn(today.addDays(1))} a day.';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall!
                  .copyWith(color: context.accent),
            ),
          ),
          if (raise != null)
            TextButton(
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              onPressed: () => changePushups(
                context,
                ref,
                ref.read(pushupProvider.notifier).keepCount(
                      raisedToday != null ? today : yesterday,
                    ),
                'It stays at ${raise.from} a day',
              ),
              child: Text('Keep ${raise.from} a day'),
            ),
        ],
      ),
    );
  }
}

/// Runs a change, with a message that offers to undo it.
Future<void> changePushups(
  BuildContext context,
  WidgetRef ref,
  Future<Pushups> change,
  String done,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(pushupProvider.notifier);
  final before = ref.read(pushupProvider).value;
  if (!await saveChange(context, change)) return;
  final after = await change;
  showNote(
    messenger,
    done,
    action: before == null
        ? null
        : undoAction(messenger, () => controller.restore(before, after)),
  );
}

Future<void> openPushups(BuildContext context) => Navigator.push(
      context,
      sectionRoute<void>(Section.forge, (_) => const PushupScreen()),
    );

/// The best, the daily count and every day with pushups.
class PushupScreen extends ConsumerWidget {
  const PushupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(pushupProvider);
    if (saved.hasError) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Pushups'),
        ),
        body: LoadProblem(
          what: 'pushups',
          onRetry: () => ref.invalidate(pushupProvider),
        ),
      );
    }
    final pushups = saved.value ?? Pushups();
    final today = ref.watch(todayProvider);
    final controller = ref.read(pushupProvider.notifier);
    final done = pushups.days[today]?.done ?? false;
    final next = pushups.countOn(done ? today.addDays(1) : today);
    final best = pushups.best;
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium!.copyWith(color: AppColors.quietText);
    final days = [
      for (final e in pushups.days.entries)
        if (e.value.total > 0) e,
    ]..sort((a, b) => b.key.compareTo(a.key));

    Future<void> correct(Day day) async {
      final n = await askNumber(
        context,
        title: dayLabel(context, day, today),
        label: 'Pushups on that day',
        initial: pushups.totalOn(day),
      );
      if (n == null || !context.mounted) return;
      await changePushups(
        context,
        ref,
        controller.setTotal(day, n),
        'Changed to $n',
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Pushups'),
        actions: [
          if (pushups.active)
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => saveChange(
                    context,
                    controller.setPaused(!pushups.paused),
                  ),
                  child: Text(pushups.paused ? 'Resume' : 'Pause'),
                ),
                PopupMenuItem(
                  value: () => changePushups(
                    context,
                    ref,
                    controller.remove(),
                    'Pushups removed. Your history and best stay.',
                  ),
                  child: const Text('Remove'),
                ),
              ],
            ),
        ],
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
                              best == null ? '-' : '$best',
                              'Best in a day',
                              context.accent,
                            ),
                          ),
                          Expanded(
                            child: Stat(
                              '$next',
                              done ? 'A day, from tomorrow' : 'A day',
                              context.accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Beat ${best ?? next} in one day for a new best. Your '
                        'daily count then moves halfway up to it, from the day '
                        'after.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall!
                            .copyWith(color: AppColors.quietText),
                      ),
                      const SizedBox(height: 8),
                      if (pushups.active)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Change daily count'),
                        onPressed: () async {
                          final n = await askNumber(
                            context,
                            title: 'Pushups a day',
                            label: done ? 'From tomorrow' : 'From today',
                            initial: next,
                            least: 1,
                          );
                          if (n == null || n == next || !context.mounted) {
                            return;
                          }
                          await changePushups(
                            context,
                            ref,
                            controller.setCount(n),
                            '$n a day from ${done ? 'tomorrow' : 'today'}',
                          );
                        },
                      ),
                      if (pushups.active && !pushups.paused)
                        TextButton.icon(
                          icon: const Icon(Icons.pause),
                          label: const Text('Pause pushups'),
                          onPressed: () =>
                              saveChange(context, controller.setPaused(true)),
                        ),
                    ],
                  ),
                ),
                if (!pushups.due)
                  NeonCard(
                    child: ActionRow(
                      icon: _icon,
                      title: pushups.active ? 'Paused' : 'Not started',
                      text: pushups.active
                          ? 'Your count and best are kept.'
                          : 'Choose a number for every day.',
                      action: FilledButton(
                        onPressed: () => pushups.active
                            ? saveChange(context, controller.setPaused(false))
                            : startPushups(context, ref, pushups),
                        child: Text(pushups.active ? 'Resume' : 'Start'),
                      ),
                    ),
                  ),
                const PushupCard(opens: false),
                SectionTitle('History', trailing: '${days.length}'),
                if (days.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text('No pushups yet.', style: quiet),
                  ),
                for (final MapEntry(key: day, value: d) in days)
                  ListTile(
                    key: ValueKey('pushups-$day'),
                    leading: Icon(
                      d.done ? Icons.check_circle : _icon,
                      color: d.done ? AppColors.green : AppColors.quietText,
                    ),
                    title: Text(dayLabel(context, day, today)),
                    subtitle: Text(pushups.labelOf(day)),
                    trailing: IconButton(
                      tooltip: 'Correct ${dayLabel(context, day, today)}',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => correct(day),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.event_outlined),
                      label: const Text('Add or correct another day'),
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: today.toDateTime(),
                          firstDate: today.addDays(-365).toDateTime(),
                          lastDate: today.toDateTime(),
                        );
                        if (date != null && context.mounted) {
                          await correct(Day.of(date));
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a whole number, from [least] up.
Future<int?> askNumber(
  BuildContext context, {
  required String title,
  required String label,
  int? initial,
  int least = 0,
}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _NumberDialog(title, label, initial, least),
    );

class _NumberDialog extends StatefulWidget {
  const _NumberDialog(this.title, this.label, this.initial, this.least);

  final String title;
  final String label;
  final int? initial;
  final int least;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _number = TextEditingController(text: widget.initial?.toString())
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial?.toString().length ?? 0,
    );
  String? _problem;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final number = int.tryParse(_number.text);
    if (number == null || number < widget.least) {
      return setState(() => _problem = 'Type a number first.');
    }
    Navigator.pop(context, number);
  }

  @override
  Widget build(BuildContext context) => TextGuard(
        [_number],
        child: AlertDialog(
          scrollable: true,
          title: Text(widget.title),
          content: TextField(
            controller: _number,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: widget.label,
              error: _problem == null ? null : ProblemText(_problem!),
            ),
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
