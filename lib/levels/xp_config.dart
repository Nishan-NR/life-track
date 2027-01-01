import '../tasks/task.dart';

/// Shows XP, levels, bosses and the built-in courses. Nishan switched them off on
/// 2027-01-01, "for now". Set this to true to bring all of them back.
///
/// While it is off, XP is still saved quietly with each finished item, because
/// that is also how the app knows what was done on which day. Nothing saved is
/// ever deleted.
const xpAndBossesOn = false;

// Every number in the level system is here. The levels themselves are in
// levels.dart. A change affects XP earned from then on. XP already earned
// stays as it was.

/// XP for finishing a to-do.
const taskXp = {
  Difficulty.easy: 5,
  Difficulty.medium: 10,
  Difficulty.hard: 20,
};

/// XP for a planned medicine dose marked Taken, whatever the time. Skip and
/// Snooze give none.
const doseXp = 10;

/// The most XP that to-dos and daily quests together can give in one day,
/// streak bonus included.
/// Medicine, workouts, checklist steps, mission runs and bosses are outside
/// this limit.
const dailyTaskXpLimit = 100;

/// XP for each checklist step in the Skill Tree.
///
/// Default picked by Claude, NOT confirmed by Nishan. Steps are outside the
/// daily limit and get no streak bonus, but they do count as a streak day.
const stepXp = 40;

/// XP for each topic and each challenge in a skill that the user added. A topic
/// gives as much as a built-in step.
///
/// Defaults picked by Claude, NOT confirmed by Nishan. They follow the same
/// rules as [stepXp].
const skillTopicXp = stepXp;
const skillChallengeXp = 100;

/// XP for a finished workout in The Forge, short version or not, if at least
/// one set was ticked.
///
/// The defaults below were picked by Claude, NOT confirmed by Nishan: only the
/// first workouts of a day give XP, they are outside the daily task limit, and
/// they get the streak bonus. Every workout counts as a streak day.
const workoutXp = 25;
const workoutsWithXpPerDay = 2;

/// A workout on the timer, such as a run, gives XP from this many seconds.
/// Shorter ones are still saved and count as a streak day. Default picked by
/// Claude, NOT confirmed by Nishan.
const shortestWorkoutWithXp = 60;

/// XP for beating a level's boss. The streak bonus is not added to it.
const challengeXp = 200;

/// Extra XP, in percent, for each streak day after the first, up to the most.
/// A missed day pauses the streak and never resets it.
const streakBonusPerDay = 5;
const streakBonusMost = 25;

// Mission days, the small penalty and daily quests were asked for by Nishan. The
// numbers from here to `questsPerDay` were picked by Claude, NOT confirmed.

/// A mission day has this many to-dos and taken doses done, or all of them if
/// fewer were planned.
const missionsForMissionDay = 3;

/// Every [missionRunLength] mission days in a row give [missionRunXp], with no
/// streak bonus and outside the daily limit. Unlike the other numbers, a change
/// here also changes what earlier runs gave.
const missionRunLength = 3;
const missionRunXp = 30;

/// A day with a to-do or workout planned, but nothing at all done, lowers the
/// streak bonus by [streakBonusPerDay] for the next active day. This is the
/// most days that count for one gap. It never takes away XP or the streak.
const missedDaysMost = 3;

/// XP for a daily quest, without a streak bonus. It counts towards
/// [dailyTaskXpLimit].
const questXp = 5;
const questsPerDay = 3;

/// How far apart two active days may be and still count as "in a row", for the
/// longest streak on the profile and the streak badges. 1 means every single
/// day, and 2 would forgive one missed day.
///
/// Default picked by Claude, NOT confirmed by Nishan. The streak on the
/// dashboard is different: it counts all active days and never resets.
const longestStreakMaxGap = 1;

/// Whether every checklist step must be ticked before a level's boss can be
/// marked as beaten. Decided by Nishan.
const checklistRequired = true;
