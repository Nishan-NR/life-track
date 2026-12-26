# Life Track

A personal Android app for to-dos, medicine reminders and workouts, with XP, levels and streaks to keep going. Built with Flutter. Everything is saved on the phone, with no account.

## What it does

- **Today:** to-dos (also repeating ones), medicine doses, daily quests and the day's workout.
- **Medicine and reminders:** reminders at the exact time, with Taken, Snooze and Skip.
- **The Forge:** workouts, described below.
- **Skill Tree:** learning steps, XP levels and a boss at the end of each level.
- **Profile:** level, streak, badges and calendars.

## Workouts in The Forge

- **Six workouts to start at any time:** Running, Walking, Cycling, Jump rope, Weight training and Stretching. You can add your own with a name, an icon, and a timer or sets and reps.
- **Timers:** every workout has a clock with pause. It stays right while the app is closed. Jump rope can save a number of jumps at the end.
- **Weight training:** add your own exercises and type the reps of each set. They are filled in from last time, and a rest timer runs between sets.
- **Last 7 days:** one row for each day, with the time or reps of each workout.
- **Workout calendar:** on the profile, brighter for more minutes. Tapping a day shows its workouts.
- **Plans and loops:** plan a workout for a date, or repeat workouts and rest days.
- **History:** finished workouts are kept and can't be deleted in the app. Planned workouts can be undone on the same day.

### Health Connect

Life Track can read steps, distance and runs from Health Connect. It asks only when you tap Connect, never writes to Health Connect, and keeps a copy on the phone. The first time, it reads the last 30 days.

If steps stay at 0, turn on sharing with Health Connect in your phone's health app.

Status: the new workouts and Health Connect pass the automated tests but have not been tried on a phone yet.

## Run it

You need Flutter with Dart 3.14.3 or later, the Android SDK, and a phone or emulator with Android 8 or later.

```sh
flutter pub get
flutter run
flutter test
```

There is no download to install yet.

The design notes are in [docs/design-plan.md](docs/design-plan.md).
