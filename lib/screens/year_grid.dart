import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/nepali_date.dart';
import '../levels/xp.dart';
import '../theme/app_theme.dart';
import 'day_grid.dart';

/// Every day from [first] to [last] in one grid that scrolls sideways, with a
/// column for each week. It opens at [selected]. Days ahead are green. Lived
/// days are purple, and glow brighter the more was done, which is also written
/// on them. Tapping a day chooses it, and the chosen day is below the grid.
///
/// The Calendar tab and the profile both use it.
class ActivityCalendar extends StatelessWidget {
  const ActivityCalendar({
    super.key,
    required this.first,
    required this.last,
    required this.today,
    required this.selected,
    required this.activity,
    required this.onSelected,
  });

  final Day first;
  final Day last;
  final Day today;
  final Day selected;
  final Map<Day, DayActivity> activity;
  final ValueChanged<Day> onSelected;

  static const _cell = 40.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall!.copyWith(color: AppColors.quietText);
    final format = MaterialLocalizations.of(context);
    final before = selected.addDays(-1);
    final after = selected.addDays(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayGrid(
          first: first,
          last: last,
          shown: selected,
          cell: _cell,
          dayBuilder: (day) =>
              _day(day, format.formatFullDate(day.toDateTime())),
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 8,
            children: [
              if (last.isAfter(today))
                ColorKey('Ahead', [DaySquare(color: aheadColor, size: 12)]),
              ColorKey('Brighter for more done', [
                for (final count in [0, 1, 3, 6, 7])
                  DaySquare(
                    color: livedColor(count),
                    glow: count == 0 ? 0 : activityGlow(count),
                    size: 12,
                  ),
              ]),
            ],
          ),
        ),
        const Divider(height: 24),
        Row(
          children: [
            IconButton(
              tooltip: 'Day before',
              icon: const Icon(Icons.chevron_left),
              onPressed:
                  before.isBefore(first) ? null : () => onSelected(before),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  children: [
                    Text(
                      format.formatFullDate(selected.toDateTime()),
                      textAlign: TextAlign.center,
                      style: text.titleSmall,
                    ),
                    Text(
                      nepaliDateLabel(selected),
                      textAlign: TextAlign.center,
                      style: small,
                    ),
                    if (!selected.isAfter(today))
                      Text(
                        activity[selected]?.summary ??
                            (selected == today
                                ? 'Nothing done yet today'
                                : nothingRecorded),
                        textAlign: TextAlign.center,
                        style:
                            text.titleSmall!.copyWith(color: AppColors.violet),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Day after',
              icon: const Icon(Icons.chevron_right),
              onPressed: after.isAfter(last) ? null : () => onSelected(after),
            ),
          ],
        ),
      ],
    );
  }

  Widget _day(Day day, String date) {
    final isAhead = day.isAfter(today);
    final count = activity[day]?.total ?? 0;
    void choose() => onSelected(day);
    return Semantics(
      key: ValueKey('grid-$day'),
      button: true,
      selected: day == selected,
      label: '$date, ${isAhead ? 'ahead' : thingsLabel(count)}',
      excludeSemantics: true,
      onTap: choose,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: choose,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: DaySquare(
            color: isAhead ? aheadColor : livedColor(count),
            glow: isAhead || count == 0 ? 0 : activityGlow(count),
            size: _cell - 6,
            edge: day == selected
                ? AppColors.text
                : day == today
                    ? AppColors.cyan
                    : null,
            child: isAhead || count == 0
                ? null
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: onLivedColor(count),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

const nothingRecorded = 'Nothing recorded on this day';

String thingsLabel(int count) => switch (count) {
      0 => 'nothing done',
      1 => '1 thing done',
      _ => '$count things done',
    };

class DaySquare extends StatelessWidget {
  const DaySquare({
    super.key,
    required this.color,
    required this.size,
    this.glow = 0,
    this.edge,
    this.child,
  });

  final Color color;
  final double size;

  /// From 0 to 1.
  final double glow;
  final Color? edge;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        alignment: child == null ? null : Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * 0.25),
          border: edge == null
              ? null
              : Border.all(color: edge!, width: size > 20 ? 2.5 : 1.5),
          boxShadow: glow == 0
              ? null
              : [
                  BoxShadow(
                    color: AppColors.violet.withValues(alpha: 0.7 * glow),
                    blurRadius: size * 0.3 * glow,
                  ),
                ],
        ),
        child: child,
      );
}

/// What a colour or a mark in a calendar means.
class ColorKey extends StatelessWidget {
  const ColorKey(this.label, this.marks, {super.key});

  final String label;
  final List<Widget> marks;

  @override
  Widget build(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 5,
        children: [
          ...marks,
          Text(
            label,
            style: Theme.of(context)
                .textTheme
                .bodySmall!
                .copyWith(color: AppColors.quietText),
          ),
        ],
      );
}
