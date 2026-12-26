import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../theme/app_theme.dart';

/// Days from [first] to [last], one column for each week. It scrolls sideways
/// and opens at the end.
class DayGrid extends StatelessWidget {
  const DayGrid({
    super.key,
    required this.first,
    required this.last,
    required this.cell,
    required this.dayBuilder,
  });

  final Day first;
  final Day last;

  /// The height and width that each day gets.
  final double cell;
  final Widget Function(Day day) dayBuilder;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final lastWeek = last.sunday;
    final weeks = first.sunday.daysUntil(lastWeek) ~/ 7 + 1;
    final small = Theme.of(context)
        .textTheme
        .bodySmall!
        .copyWith(color: AppColors.quietText);
    final monthHeight = MediaQuery.textScalerOf(context).scale(18) + 6;
    return SizedBox(
      height: monthHeight + 7 * cell,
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
                      height: cell,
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
                reverse: true, // opens at the end
                itemExtent: cell,
                itemCount: weeks,
                itemBuilder: (context, i) {
                  final sunday = lastWeek.addDays(-7 * i);
                  return Column(
                    children: [
                      SizedBox(
                        height: monthHeight,
                        child: _monthLabel(sunday, small),
                      ),
                      for (var d = 0; d < 7; d++) _day(sunday.addDays(d)),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _has(Day day) => !day.isBefore(first) && !day.isAfter(last);

  Widget _day(Day day) =>
      _has(day) ? dayBuilder(day) : SizedBox(height: cell);

  /// Above the week that has the first of a month. It may run over the weeks
  /// after it.
  Widget? _monthLabel(Day sunday, TextStyle style) {
    for (var d = 0; d < 7; d++) {
      final day = sunday.addDays(d);
      if (day.day != 1 || !_has(day)) continue;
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
}
