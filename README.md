# Life Track

A personal Android app for to-dos, medicine reminders, workouts and learning, with streaks to keep going. Built with Flutter. Everything is saved on the phone, with no account.

## What it does

- **Today:** to-dos and medicine doses, the day's workout, the next step of each skill, and daily quests.
  **Add** is the button for anything new.
- **Medicine and reminders:** reminders at the exact time, with Taken, Snooze and Skip. Open them from your profile.
- **The Forge:** workouts, described below.
- **Calendar:** one month, or a long grid of days that scrolls sideways. Days ahead are green. Lived days are purple, and glow brighter the more you did. Tap a day to add a to-do for it, for one day or every day until a last day.
- **Skill Tree:** the skills you want to learn, split into small steps to tick.
- **Profile:** active days, longest streak, badges and calendars.

XP, levels and bosses are switched off for now. They are still in the code, behind `xpAndBossesOn` in [lib/levels/xp_config.dart](lib/levels/xp_config.dart).

## Workouts in The Forge

- **Six workouts to start at any time:** Running, Walking, Cycling, Jump rope, Weight training and Stretching. You can add your own with a name, an icon, and a timer or sets and reps.
- **Timers:** every workout has a clock with pause. It stays right while the app is closed. Jump rope can save a number of jumps at the end.
- **Pushups:** a daily count that you set. Do more than your best and the count moves halfway up to it from the next day. You can keep the old count or change it at any time.
- **Weight training:** add your own exercises, choose None, kg or lb, and type the weight and reps of each set. Tick a set, or the whole exercise. They are filled in for you, and a rest timer runs between sets. After a new best, the next weight moves halfway up to it.
- **Bests:** your best in pushups and the heaviest weight of each exercise.
- **Last 7 days:** one row for each day, with the time or reps of each workout.
- **Workout calendar:** on the profile, brighter for more minutes. Tapping a day shows its workouts.
- **Plans and loops:** plan a workout for a date, or repeat workouts and rest days.
- **History:** finished workouts are kept and can't be deleted in the app. Planned workouts can be undone on the same day.

### Health Connect

Life Track can read steps, distance and runs from Health Connect. It asks only when you tap Connect, never writes to Health Connect, and keeps a copy on the phone. The first time, it reads the last 30 days.

If steps stay at 0, turn on sharing with Health Connect in your phone's health app.

Status: the new workouts, pushups, weights and Health Connect pass the automated tests but have not been tried on a phone yet.

## Add your own skill

In the Skill Tree, tap **Add a skill**, then type a name and its steps. You can change it later with **Change name or steps**, and remove it from its menu.

For a bigger skill with levels and challenges, fill in a file:

1. Tap **Add from a file**, then **Save question file**. It is the same file as [assets/skills/my-skill.txt](assets/skills/my-skill.txt).
2. Write your topics and challenges under the questions. [assets/skills/guitar-example.txt](assets/skills/guitar-example.txt) is a filled-in example.
3. Tap **Choose my file**. The app puts everything into levels and shows them before you add the skill.

Challenges go from easy to hard, and never come before a topic that they name. Add `(easy)`, `(medium)` or `(hard)` after one to decide yourself. You can also answer the questions in the app, without a file. Choosing a file for a skill you already have updates it and keeps your ticks.

Status: this and the calendar pass the automated tests but have not been tried on a phone yet.

## Run it

You need Flutter with Dart 3.14.3 or later, the Android SDK, and a phone or emulator with Android 8 or later.

```sh
flutter pub get
flutter run
flutter test
```

There is no download to install yet.

The design notes are in [docs/design-plan.md](docs/design-plan.md).
