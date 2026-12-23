import '../tasks/task.dart';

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

/// The most XP that to-dos can give in one day, streak bonus included.
/// Medicine and level challenges are not limited.
const dailyTaskXpLimit = 100;

/// XP for a level's challenge. The streak bonus is not added to it.
const challengeXp = 200;

/// Extra XP, in percent, for each streak day after the first, up to the most.
/// A missed day pauses the streak and never resets it.
const streakBonusPerDay = 5;
const streakBonusMost = 25;

/// Whether every checklist step must be ticked before a level's challenge can
/// be marked as done.
const checklistRequired = false;
