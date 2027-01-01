// The numbers for pushups and weights. Nishan gave the rule (20 a day and a new
// best of 30 make 25). The numbers here were picked by Claude, NOT confirmed by
// Nishan.
//
// Counts and weights are worked out again from the history each time, so a
// change here also changes what earlier bests led to.

/// Pushups a day to start with. It can be changed before starting.
const pushupStart = 20;

/// The buttons that add pushups.
const pushupSteps = [5, 10];

const mostPushups = 9999;

/// Weights move in steps of this much.
const kgStep = 0.5;
const lbStep = 1.0;

const mostWeight = 9999;

/// Saved quietly with each day whose count was reached. Only shown if XP is
/// switched on again.
const pushupXp = 10;
