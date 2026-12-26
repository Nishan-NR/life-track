import '../core/day.dart';
import '../tasks/task.dart';
import 'mission_days.dart';
import 'xp_config.dart';

/// XP given for one finished item. It is saved with that item, so undoing
/// removes exactly this much.
class XpAward {
  const XpAward(this.day, this.xp);

  factory XpAward.fromJson(Map<String, Object?> json) =>
      XpAward(Day.parse(json['day'] as String), json['xp'] as int);

  /// The day the work counts for.
  final Day day;

  /// Can be zero, once the daily limit is reached.
  final int xp;

  Map<String, Object?> toJson() => {'day': '$day', 'xp': xp};
}

/// All XP earned from tasks, doses, workouts, quests, checklist steps, mission
/// runs and bosses.
class XpLedger {
  const XpLedger({
    this.tasks = const [],
    this.doses = const [],
    this.workouts = const [],
    this.steps = const [],
    this.bosses = const [],
    this.quests = const [],
    this.days,
  });

  final List<XpAward> tasks;
  final List<XpAward> doses;
  final List<XpAward> workouts;
  final List<XpAward> steps;
  final List<XpAward> bosses;
  final List<XpAward> quests;

  /// Null until mission days have started.
  final MissionDays? days;

  /// For several mission days in a row.
  List<XpAward> get runs => days?.awards ?? const [];

  /// What makes a day count for the streak. Bosses and mission runs don't.
  Iterable<XpAward> get _daily =>
      [...tasks, ...doses, ...workouts, ...quests, ...steps];

  int get total => _sum(_daily) + _sum(bosses) + _sum(runs);

  int xpOn(Day day) => xpByDay[day] ?? 0;

  /// What counts towards the daily limit.
  int limitedXpOn(Day day) =>
      _sum([...tasks, ...quests].where((a) => a.day == day));

  bool isActiveOn(Day day) => _daily.any((a) => a.day == day);

  /// Days up to [day] with at least one task, dose, workout, quest or checklist
  /// step done. Missed days are left out, so they pause the streak without resetting
  /// it.
  int streakOn(Day day) => {
        for (final a in _daily)
          if (!a.day.isAfter(day)) a.day,
      }.length;

  /// The most active days in a row. Days up to [maxGap] apart are still in a
  /// row, so 1 allows no missed day.
  int longestStreak({required int maxGap}) {
    final days = {for (final a in _daily) a.day}.toList()..sort();
    var longest = 0, run = 0;
    for (final (i, day) in days.indexed) {
      run = i > 0 && days[i - 1].daysUntil(day) <= maxGap ? run + 1 : 1;
      if (run > longest) longest = run;
    }
    return longest;
  }

  /// The XP of every day that has any award.
  Map<Day, int> get xpByDay {
    final days = <Day, int>{};
    for (final a in [..._daily, ...bosses, ...runs]) {
      days.update(a.day, (xp) => xp + a.xp, ifAbsent: () => a.xp);
    }
    return days;
  }

  /// The bonus in percent for work done on [day], which itself counts. It is a
  /// little lower right after days that were left.
  int bonusOn(Day day) {
    final bonus = fullBonusOn(day) - missedBefore(day) * streakBonusPerDay;
    return bonus > 0 ? bonus : 0;
  }

  /// The bonus without the days that were left before.
  int fullBonusOn(Day day) {
    final streak = streakOn(day) + (isActiveOn(day) ? 0 : 1);
    final bonus = (streak - 1) * streakBonusPerDay;
    return bonus < streakBonusMost ? bonus : streakBonusMost;
  }

  /// How many days with something planned were left since the last active day
  /// before [day], up to [missedDaysMost].
  int missedBefore(Day day) {
    final days = this.days;
    if (days == null) return 0;
    final active = {for (final a in _daily) a.day};
    var missed = 0;
    for (var d = day.addDays(-1);
        missed < missedDaysMost &&
            !d.isBefore(days.start) &&
            !active.contains(d);
        d = d.addDays(-1)) {
      if (days.hadPlansLeft(d)) missed++;
    }
    return missed;
  }

  XpAward forTask(Difficulty difficulty, Day day) {
    return _limited(_withBonus(taskXp[difficulty]!, day), day);
  }

  /// Only the first few quests of a day give XP, even if some are replaced.
  XpAward forQuest(Day day) =>
      quests.where((a) => a.day == day).length < questsPerDay
          ? _limited(questXp, day)
          : XpAward(day, 0);

  XpAward _limited(int xp, Day day) {
    final left = dailyTaskXpLimit - limitedXpOn(day);
    return XpAward(day, xp < left ? xp : (left > 0 ? left : 0));
  }

  XpAward forDose(Day day) => XpAward(day, _withBonus(doseXp, day));

  XpAward forWorkout(Day day) {
    final given = workouts.where((a) => a.day == day && a.xp > 0).length;
    return XpAward(
      day,
      given < workoutsWithXpPerDay ? _withBonus(workoutXp, day) : 0,
    );
  }

  /// Rounds to the nearest whole XP, and halves up.
  int _withBonus(int base, Day day) =>
      base + (base * bonusOn(day) + 50) ~/ 100;

  static int _sum(Iterable<XpAward> awards) =>
      awards.fold(0, (sum, a) => sum + a.xp);
}
