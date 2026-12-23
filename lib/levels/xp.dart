import '../core/day.dart';
import '../tasks/task.dart';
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

/// All XP earned from tasks and doses.
class XpLedger {
  const XpLedger({required this.tasks, required this.doses});

  final List<XpAward> tasks;
  final List<XpAward> doses;

  int get total => _sum(tasks) + _sum(doses);

  int taskXpOn(Day day) => _sum(tasks.where((a) => a.day == day));

  bool isActiveOn(Day day) => [...tasks, ...doses].any((a) => a.day == day);

  /// Days up to [day] with at least one task or dose done. Missed days are
  /// left out, so they pause the streak without resetting it.
  int streakOn(Day day) => {
        for (final a in [...tasks, ...doses])
          if (!a.day.isAfter(day)) a.day,
      }.length;

  /// The bonus in percent for work done on [day], which itself counts.
  int bonusOn(Day day) {
    final streak = streakOn(day) + (isActiveOn(day) ? 0 : 1);
    final bonus = (streak - 1) * streakBonusPerDay;
    return bonus < streakBonusMost ? bonus : streakBonusMost;
  }

  XpAward forTask(Difficulty difficulty, Day day) {
    final xp = _withBonus(taskXp[difficulty]!, day);
    final left = dailyTaskXpLimit - taskXpOn(day);
    return XpAward(day, xp < left ? xp : (left > 0 ? left : 0));
  }

  XpAward forDose(Day day) => XpAward(day, _withBonus(doseXp, day));

  /// Rounds to the nearest whole XP, and halves up.
  int _withBonus(int base, Day day) =>
      base + (base * bonusOn(day) + 50) ~/ 100;

  static int _sum(Iterable<XpAward> awards) =>
      awards.fold(0, (sum, a) => sum + a.xp);
}
