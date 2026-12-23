import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../tasks/task.dart';
import '../tasks/task_rules.dart';
import 'task_actions.dart';
import 'task_widgets.dart';

/// Shows what is planned from today onwards. Days with open tasks have a dot.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen(this.tasks, {super.key});

  final List<Task> tasks;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  Day? _selected;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final chosen = _selected;
    final day = chosen == null || chosen.isBefore(today) ? today : chosen;
    final planned = widget.tasks.plannedFor(day);
    final busy = widget.tasks.daysWithOpenTasks;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        CalendarDatePicker(
          key: ValueKey(today),
          initialDate: day.toDateTime(),
          currentDate: today.toDateTime(),
          firstDate: today.toDateTime(),
          lastDate: lastPickableDay(today).toDateTime(),
          onDateChanged: (date) => setState(() => _selected = Day.of(date)),
          dayBuilder: (context, details) {
            final date = Day.of(details.day);
            if (date.isBefore(today) || !busy.contains(date)) {
              return details.child;
            }
            final colors = Theme.of(context).colorScheme;
            return Stack(
              fit: StackFit.passthrough,
              children: [
                details.child,
                Positioned(
                  bottom: 2,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        key: ValueKey('dot-$date'),
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: details.states.contains(WidgetState.selected)
                              ? colors.onPrimary
                              : colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            dayLabel(context, day, today),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        QuickAdd(fixedDay: day),
        for (final t in planned) TaskTile(t, key: ValueKey(t.id)),
        if (planned.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Nothing planned.', textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
