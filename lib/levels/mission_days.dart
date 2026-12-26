import '../core/day.dart';
import '../tasks/task_book.dart';
import 'xp.dart';
import 'xp_config.dart';

/// Works out which days were mission days, from what is saved about to-dos and
/// medicine. Nothing here is saved itself, so undoing a tap always takes back
/// exactly what it gave.
///
/// Only doses that were taken are looked at. A skipped or unrecorded dose never
/// counts against a day, so points never push anyone to take or record one.
class MissionDays {
  MissionDays({
    required this.start,
    required TaskBook book,
    this.taken = const {},
    bool Function(Day)? workoutOn,
  })  : _book = book,
        _workoutOn = workoutOn ?? ((_) => false) {
    final counted = <String>{};
    void addDue(String id, Day day, Day? doneOn) {
      if (book.isExtra(id, day)) return;
      _due.putIfAbsent(day, () => []).add(doneOn);
    }

    for (final t in book) {
      addDue(t.id, t.day, t.doneOn);
      if (t.repeat case final repeat?) _own.add('${repeat.id}@${repeat.day}');
      if (t.doneOn case final done? when counted.add(t.id)) _addDone(done);
    }
    for (final g in book.gone) {
      addDue(g.id, g.day, g.doneOn);
      if (g.doneOn case final done? when counted.add(g.id)) _addDone(done);
    }
  }

  /// The day of the update that brought mission days. Earlier days don't count.
  final Day start;

  final TaskBook _book;

  /// How many doses were taken on each day.
  final Map<Day, int> taken;
  final bool Function(Day) _workoutOn;

  /// For each day, when each to-do planned for it was done, if it was.
  final _due = <Day, List<Day?>>{};

  /// Days of repeating to-dos that are saved as tasks.
  final _own = <String>{};
  final _done = <Day, int>{};

  void _addDone(Day day) =>
      _done.update(day, (count) => count + 1, ifAbsent: () => 1);

  /// Whether to-dos planned for [day] were not done by the end of it.
  bool _hasOpenTasks(Day day) =>
      (_due[day]?.any((done) => done == null || done.isAfter(day)) ?? false) ||
      _book.repeats.any((r) =>
          r.covers(day) &&
          !_own.contains('${r.id}@$day') &&
          !_book.isExtra('${r.id}@$day', day));

  /// Enough missions were done, or all of them if there were fewer.
  bool isMissionDay(Day day) {
    if (day.isBefore(start)) return false;
    final doses = taken[day] ?? 0;
    final done = (_done[day] ?? 0) + doses;
    if (done >= missionsForMissionDay) return true;
    final hadAny = doses > 0 || (_due[day]?.isNotEmpty ?? false);
    return done > 0 && hadAny && !_hasOpenTasks(day);
  }

  /// Whether a to-do or a workout was planned for [day] and left.
  bool hadPlansLeft(Day day) =>
      !day.isBefore(start) && (_hasOpenTasks(day) || _workoutOn(day));

  /// How many mission days in a row there are up to [today]. A day with nothing
  /// due changes nothing, and today only counts once it is a mission day.
  int runOn(Day today) {
    var run = 0;
    for (var d = start; !d.isAfter(today); d = d.addDays(1)) {
      run = _next(run, d, isToday: d == today);
    }
    return run;
  }

  int _next(int run, Day day, {bool isToday = false}) => isMissionDay(day)
      ? run + 1
      : isToday || !_hasOpenTasks(day)
          ? run
          : 0;

  /// The extra XP for every few mission days in a row.
  late final List<XpAward> awards = _awards();

  List<XpAward> _awards() {
    final busy = {..._done.keys, ...taken.keys};
    if (busy.isEmpty) return const [];
    final last = busy.reduce((a, b) => a.isAfter(b) ? a : b);
    final awards = <XpAward>[];
    var run = 0;
    for (var d = start; !d.isAfter(last); d = d.addDays(1)) {
      final next = _next(run, d);
      if (next > run && next % missionRunLength == 0) {
        awards.add(XpAward(d, missionRunXp));
      }
      run = next;
    }
    return awards;
  }
}
