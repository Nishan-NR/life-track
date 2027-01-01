import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../theme/app_theme.dart';

/// Days from [first] to [last], one column for each week. It scrolls sideways
/// and opens at [shown], or else at the end. When [shown] changes to a day that
/// is out of sight, it scrolls there.
class DayGrid extends StatefulWidget {
  const DayGrid({
    super.key,
    required this.first,
    required this.last,
    required this.cell,
    required this.dayBuilder,
    this.shown,
  });

  final Day first;
  final Day last;

  /// The height and width that each day gets.
  final double cell;
  final Widget Function(Day day) dayBuilder;
  final Day? shown;

  @override
  State<DayGrid> createState() => _DayGridState();
}

class _DayGridState extends State<DayGrid> {
  late final _scroll =
      ScrollController(initialScrollOffset: _offsetOf(widget.shown));

  Day get first => widget.first;
  Day get last => widget.last;
  double get cell => widget.cell;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Where [day] is, counted from the end, with a little of the next week in
  /// sight.
  double _offsetOf(Day? day) => day == null
      ? 0
      : max(0, (day.sunday.daysUntil(last.sunday) ~/ 7 - 1.5) * cell);

  @override
  void didUpdateWidget(DayGrid old) {
    super.didUpdateWidget(old);
    final shown = widget.shown;
    if (shown == null || shown == old.shown || !_scroll.hasClients) return;
    final position = _scroll.position;
    final end = shown.sunday.daysUntil(last.sunday) ~/ 7 * cell;
    if (end >= position.pixels &&
        end + cell <= position.pixels + position.viewportDimension) {
      return;
    }
    final to = min(_offsetOf(shown), position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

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
                controller: _scroll,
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
      _has(day) ? widget.dayBuilder(day) : SizedBox(height: cell);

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
              // No room for the year in the last two weeks.
              day.month == 1 && sunday.daysUntil(last) >= 14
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
