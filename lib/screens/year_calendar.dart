import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/nepali_date.dart';
import '../theme/app_theme.dart';
import 'day_grid.dart';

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
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall!.copyWith(color: AppColors.quietText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DayGrid(
          first: first,
          last: today,
          cell: _cell,
          dayBuilder: (day) => _day(day, selected),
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

  Widget _day(Day day, Day selected) {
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
