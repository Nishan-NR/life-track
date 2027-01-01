import '../core/day.dart';
import '../levels/xp.dart';
import 'forge_config.dart';

/// The pushups of one day.
class PushupDay {
  PushupDay({List<int> adds = const [], this.goal, this.award})
      : adds = List.unmodifiable(adds);

  factory PushupDay.fromJson(Map<String, Object?> json) => PushupDay(
        adds: [for (final n in json['adds'] as List<Object?>) n as int],
        goal: json['goal'] as int?,
        award: switch (json['award']) {
          null => null,
          final award => XpAward.fromJson(award as Map<String, Object?>),
        },
      );

  /// Each go, in order, so that the last one can be undone. A corrected number
  /// is saved as the difference, which can be negative.
  final List<int> adds;

  /// The count that was reached, kept so that it never changes later.
  final int? goal;

  /// Set once the day's count is reached.
  final XpAward? award;

  int get total => adds.fold(0, (sum, n) => sum + n);
  bool get done => award != null;

  Map<String, Object?> toJson() =>
      {'adds': adds, 'goal': ?goal, 'award': ?award?.toJson()};
}

/// A new best, and what it did to the daily count.
typedef PushupRecord = ({int best, int from, int to});

/// Everything saved about pushups.
///
/// Only what was done and what was chosen by hand is saved. The best and the
/// count of each day are worked out from that, so undoing or correcting a day
/// always gives exactly the right numbers.
class Pushups {
  Pushups({
    this.active = false,
    this.paused = false,
    Map<Day, int> byHand = const {},
    Map<Day, PushupDay> days = const {},
  })  : byHand = Map.unmodifiable(byHand),
        days = Map.unmodifiable(days);

  factory Pushups.fromJson(Map<String, Object?> json) => Pushups(
        active: json['active'] as bool,
        paused: json['paused'] as bool,
        byHand: {
          for (final MapEntry(:key, :value)
              in (json['byHand'] as Map<String, Object?>).entries)
            Day.parse(key): value as int,
        },
        days: {
          for (final MapEntry(:key, :value)
              in (json['days'] as Map<String, Object?>).entries)
            Day.parse(key): PushupDay.fromJson(value as Map<String, Object?>),
        },
      );

  /// False before it is set up, and after it is removed. The history stays.
  final bool active;
  final bool paused;

  /// Counts that were chosen by hand, by the first day they are for. They win
  /// over a raise for the same day.
  final Map<Day, int> byHand;
  final Map<Day, PushupDay> days;

  /// Whether there are pushups to do every day.
  bool get due => active && !paused;

  late final _worked = _work();

  /// The new bests, by the day they were done.
  Map<Day, PushupRecord> get records => _worked.records;

  /// The most pushups in one day. Null until the count was beaten once.
  int? get best => _worked.best;

  /// The count for [day].
  int countOn(Day day) {
    var count = pushupStart;
    for (final (from, n) in _worked.counts) {
      if (from.isAfter(day)) break;
      count = n;
    }
    return count;
  }

  int totalOn(Day day) => days[day]?.total ?? 0;

  /// For example "12 of 20" or "30, new best".
  String labelOf(Day day) {
    final total = totalOn(day);
    return [
      days[day]?.done ?? false ? '$total' : '$total of ${countOn(day)}',
      if (records.containsKey(day)) 'new best',
    ].join(', ');
  }

  /// The record of [day], if it raised the count of the next day and that was
  /// not chosen by hand.
  PushupRecord? raiseAfter(Day day) {
    final record = records[day];
    return record == null ||
            record.to <= record.from ||
            byHand.containsKey(day.addDays(1))
        ? null
        : record;
  }

  ({List<(Day, int)> counts, Map<Day, PushupRecord> records, int? best})
      _work() {
    final counts = <(Day, int)>[];
    final records = <Day, PushupRecord>{};
    var count = pushupStart;
    int? best;
    (Day, int)? raise;
    void apply() {
      if (raise case (final day, final to)?) {
        if (!byHand.containsKey(day)) counts.add((day, count = to));
        raise = null;
      }
    }

    for (final day in {...byHand.keys, ...days.keys}.toList()..sort()) {
      if (raise != null && !raise!.$1.isAfter(day)) apply();
      if (byHand[day] case final chosen?) counts.add((day, count = chosen));
      final total = totalOn(day);
      if (total <= (best ?? count)) continue;
      best = total;
      final to = total > count ? halfwayUp(count, total) : count;
      records[day] = (best: total, from: count, to: to);
      if (to != count) raise = (day.addDays(1), to);
    }
    apply();
    return (counts: counts, records: records, best: best);
  }

  Pushups copy({
    bool? active,
    bool? paused,
    Map<Day, int>? byHand,
    Map<Day, PushupDay>? days,
  }) =>
      Pushups(
        active: active ?? this.active,
        paused: paused ?? this.paused,
        byHand: byHand ?? this.byHand,
        days: days ?? this.days,
      );

  /// With the goes of [day] changed. Whether it is done is worked out again. A
  /// later day can become done by this, but never undone.
  Pushups withAdds(Day day, List<int> adds) {
    final old = days[day];
    final next = copy(days: {
      ...days,
      day: PushupDay(adds: adds, goal: old?.goal, award: old?.award),
    });
    return next._settled(day);
  }

  /// The count from [day] on, chosen by hand.
  Pushups withCount(Day day, int count) => copy(byHand: {
        for (final MapEntry(:key, :value) in byHand.entries)
          if (key.isBefore(day)) key: value,
        day: count,
      })._settled(null);

  /// Marks the days whose count is reached. Only [edited] can lose its mark.
  Pushups _settled(Day? edited) => copy(days: {
        for (final MapEntry(key: day, value: old) in days.entries)
          if (old.adds.isNotEmpty)
            day: day != edited && (old.done || edited?.isAfter(day) == true)
                ? old
                : _settle(day, old),
      });

  PushupDay _settle(Day day, PushupDay old) {
    final goal = old.done ? old.goal ?? countOn(day) : countOn(day);
    final done = old.total >= goal;
    return PushupDay(
      adds: old.adds,
      goal: done ? goal : null,
      award: done ? old.award ?? XpAward(day, pushupXp) : null,
    );
  }

  Map<String, Object?> toJson() => {
        'active': active,
        'paused': paused,
        'byHand': {for (final e in byHand.entries) '${e.key}': e.value},
        'days': {for (final e in days.entries) '${e.key}': e.value.toJson()},
      };
}

/// Halfway from [count] to a higher number. Halves go up, so it always rises by
/// at least 1.
int halfwayUp(int count, int higher) => (count + higher + 1) ~/ 2;
