import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../theme/app_theme.dart';
import 'task_actions.dart';

/// When a to-do is for: one day, or every day until a last day.
typedef Schedule = (Day day, Day? until);

String scheduleLabel(BuildContext context, Schedule schedule, Day today) {
  final (day, until) = schedule;
  String label(Day day) => dayLabel(context, day, today);
  return until == null
      ? label(day)
      : '${label(day)}, then every day until ${label(until)}';
}

/// Asks for one day, or for a first and last day.
Future<Schedule?> pickSchedule(
  BuildContext context,
  WidgetRef ref,
  Schedule initial,
) =>
    showDialog<Schedule>(
      context: context,
      builder: (_) => _ScheduleDialog(initial, ref.read(todayProvider)),
    );

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog(this.initial, this.today);

  final Schedule initial;
  final Day today;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  late Day _day = _notPast(widget.initial.$1);
  late Day? _until = widget.initial.$2;
  late bool _repeats = _until != null;

  /// Whether the calendar shows the last day, and not the first.
  late bool _choosingLast = _repeats;

  Day _notPast(Day day) => day.isBefore(widget.today) ? widget.today : day;

  void _set(Day day) => setState(() {
        if (_choosingLast) {
          _until = day;
          return;
        }
        _day = day;
        if (_until?.isBefore(day) ?? false) _until = null;
      });

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final first = _choosingLast ? _day : today;
    final shown = _choosingLast ? _until : _day;
    final missing = _repeats && _until == null;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('One day'),
                  selected: !_repeats,
                  onSelected: (_) =>
                      setState(() => _repeats = _choosingLast = false),
                ),
                ChoiceChip(
                  label: const Text('Every day until…'),
                  selected: _repeats,
                  onSelected: (_) =>
                      setState(() => _repeats = _choosingLast = true),
                ),
              ],
            ),
            if (_repeats)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  _end('From', _day, last: false),
                  _end('Until', _until, last: true),
                ],
              ),
            CalendarDatePicker(
              // Starts again at the chosen date when the other end is picked.
              key: ValueKey((_choosingLast, first)),
              initialDate: shown?.toDateTime(),
              // Outlined, and where the calendar opens if nothing is chosen.
              currentDate: first.toDateTime(),
              firstDate: first.toDateTime(),
              lastDate: lastPickableDay(today).toDateTime(),
              onDateChanged: (date) => _set(Day.of(date)),
            ),
            if (_repeats)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  missing
                      ? 'Pick the last day. It is included.'
                      : _days(_day.daysUntil(_until!) + 1),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: missing
              ? null
              : () => Navigator.pop(context, (_day, _repeats ? _until : null)),
          child: const Text('OK'),
        ),
      ],
    );
  }

  static String _days(int days) => days == 1 ? '1 day' : '$days days';

  Widget _end(String name, Day? day, {required bool last}) => TextButton(
        style: TextButton.styleFrom(
          backgroundColor:
              _choosingLast == last ? AppColors.accentQuiet : null,
        ),
        onPressed: () => setState(() => _choosingLast = last),
        child: Text(
          '$name: ${day == null ? 'pick a day' : dayLabel(context, day, widget.today)}',
        ),
      );
}

/// Marks a day of a repeating to-do.
class RepeatLabel extends StatelessWidget {
  const RepeatLabel({super.key});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.repeat, size: 16, color: AppColors.quietText),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Every day',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.quietText),
            ),
          ),
        ],
      );
}
