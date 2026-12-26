import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/nepali_date.dart';
import '../theme/app_theme.dart';

/// The first of the last 12 months of days, ending on [today]: the day after
/// the same date last year.
Day yearStart(Day today) {
  final same = Day(today.year - 1, today.month, today.day);
  // 29 February becomes 28 February.
  final date = same.month == today.month ? same : same.addDays(-same.day);
  return date.addDays(1);
}

/// The last 12 months, one column for each week. Days with more XP glow
/// brighter, and the XP is written on them. Tapping a day shows its details.
class YearCalendar extends StatefulWidget {
  const YearCalendar({super.key, required this.today, required this.xpByDay});

  final Day today;
  final Map<Day, int> xpByDay;

  @override
  State<YearCalendar> createState() => _YearCalendarState();
}

class _YearCalendarState extends State<YearCalendar> {
  static const _cell = 40.0;
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  Day? _selected;

  int _xp(Day day) => widget.xpByDay[day] ?? 0;

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final first = yearStart(today);
    final chosen = _selected;
    final selected =
        chosen == null || chosen.isBefore(first) || chosen.isAfter(today)
            ? today
            : chosen;
    final lastWeek = today.sunday;
    final weeks = first.sunday.daysUntil(lastWeek) ~/ 7 + 1;
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall!.copyWith(color: AppColors.quietText);
    final monthHeight = MediaQuery.textScalerOf(context).scale(18) + 6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: monthHeight + 7 * _cell,
          child: Row(
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: EdgeInsets.only(top: monthHeight, right: 6),
                  child: Column(
                    children: [
                      for (final name in _weekdays)
                        SizedBox(
                          width: 26,
                          height: _cell,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name, style: small),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ScrollConfiguration(
                  // Also lets a mouse drag it, on a computer.
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: PointerDeviceKind.values.toSet(),
                  ),
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    reverse: true, // opens at today
                    itemExtent: _cell,
                    itemCount: weeks,
                    itemBuilder: (context, i) {
                      final sunday = lastWeek.addDays(-7 * i);
                      return Column(
                        children: [
                          SizedBox(
                            height: monthHeight,
                            child: _monthLabel(sunday, first, small),
                          ),
                          for (var d = 0; d < 7; d++)
                            _day(sunday.addDays(d), first, selected),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_fullDate(selected), style: text.titleSmall),
              Text(nepaliDateLabel(selected), style: small),
              Text(
                _xp(selected) == 0 ? 'No XP on this day' : '${_xp(selected)} XP',
                style: text.titleSmall!.copyWith(color: AppColors.violet),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _fullDate(Day day) => MaterialLocalizations.of(context)
      .formatFullDate(day.toDateTime());

  /// Above the week that has the first of a month. It may run over the weeks
  /// after it.
  Widget? _monthLabel(Day sunday, Day first, TextStyle style) {
    for (var d = 0; d < 7; d++) {
      final day = sunday.addDays(d);
      if (day.day != 1 || day.isBefore(first) || day.isAfter(widget.today)) {
        continue;
      }
      return ExcludeSemantics(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: double.infinity,
          child: Padding(
            padding: const EdgeInsets.only(left: 3),
            child: Text(
              day.month == 1
                  ? '${_months[0]} ${day.year}'
                  : _months[day.month - 1],
              style: style,
            ),
          ),
        ),
      );
    }
    return null;
  }

  Widget _day(Day day, Day first, Day selected) {
    if (day.isBefore(first) || day.isAfter(widget.today)) {
      return const SizedBox(height: _cell);
    }
    final xp = _xp(day);
    final isSelected = day == selected;
    return Semantics(
      key: ValueKey('year-$day'),
      button: true,
      selected: isSelected,
      label: '${_fullDate(day)}, ${xp == 0 ? 'no XP' : '$xp XP'}',
      excludeSemantics: true,
      onTap: () => setState(() => _selected = day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = day),
        child: Container(
          width: _cell - 6,
          height: _cell - 6,
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: xpColor(xp),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppColors.cyan : AppColors.divider,
              width: isSelected ? 2.5 : 1,
            ),
            boxShadow: xpGlow(xp) < 0.5
                ? null
                : neonGlow(AppColors.violet, strength: xpGlow(xp)),
          ),
          child: xp == 0
              ? null
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$xp',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onXpColor(xp),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
