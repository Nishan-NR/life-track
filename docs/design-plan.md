Status: on 2027-01-01 XP, levels and bosses were switched off for now; see the first section. Before that: the level system, the new dashboard, the profile page and workouts are built (2026-12-23). The boss button, repeating to-dos, mission days, the weekly recap, daily quests and the level-up screen are built (2026-12-24), and have not been tried on the phone yet. Nishan has tried the app on their phone and asked for clearer missions and no Medicine tab; both were changed the same day. Workouts have not been tried on the phone yet. Focus sessions, the Saturday boss, super mode and Classes are not built, and Nishan is still adding ideas. Source: summary of a voice call, saved 2026-12-23.

# Life Track design plan

## Usability and section colors on 2027-01-01 (asked for by Nishan)

Not tried on the phone yet. What was found and fixed, and what Nishan still has to decide, is in [ux-review-2027-01-01.md](ux-review-2027-01-01.md). Screenshots with made-up data start with `2027-01-01-neon`.

**Add.** One button on Today for a to-do, a workout, pushups, a skill or a medicine (`lib/screens/add_menu.dart`).

**Exercises.** Each has a checkbox that ticks all its sets, and None, kg or lb for its weight.

**Colors.** Each section has one accent (`Section` in `lib/theme/app_theme.dart`): violet for Today, cyan for Calendar, red for The Forge, green for the Skill Tree, amber for medicine. Nishan asked for the red and the green; Claude picked the others. The accent is used for the chosen tab, titles, main buttons, progress and a soft glow. On Today, each group has the color of its section.

- Red is only the color of The Forge. Something not done is never red, and a problem always has an icon and words. This replaces the earlier rule of no red at all.
- Text and accents have a contrast of at least 4.5 to 1 on the app's surfaces. `test/theme_test.dart` calculates it.
- Nothing glows or moves by itself.

## Pushups, weights and a back arrow on 2027-01-01 (asked for by Nishan)

Not tried on the phone yet. Screenshots with made-up data are in `docs/screenshots/`, starting with `2027-01-01-pushups`, `-weights`, `-bests` and `-forge`.

**Pushups.** A daily count that Nishan sets, 20 to start with. They are due every day, apart from the loop, on The Forge and in Today's Workout group.

- The best is the most pushups in one day. Before there is one, the count is the number to beat. Only a higher number is a new best.
- From the day after a new best, the count is halfway between the old count and the best: 20 and 30 give 25, then 25 and 35 give 30. Halves go up.
- It goes by the day's final total. Undo and corrections work everything out again.
- A count chosen by hand always wins, and "Keep 20 a day" keeps the old one. Changed after today's count is reached, it starts tomorrow.
- A missed day changes nothing, and nothing is said about it.
- A day with its count reached is one finished thing, however far it was passed. It is not counted as a workout.

**Weights.** An exercise that uses weight has a weight and reps for each set, filled in with the weight for next time.

- The best is the heaviest weight with at least the planned reps in one set. The next weight is then halfway up to it (40 and 50 give 45), on steps of 0.5 kg or 1 lb.
- Weight training started at any time has no plan, so there the reps of the very first set are a full set, until they are changed.
- "Keep 40 kg", a weight chosen by hand, and "Don't count this" for typing mistakes are on the page of the exercise, which opens from Bests in The Forge.
- kg or lb is one choice for the whole app. A weight is saved as it was typed, so switching never changes it.
- Old notes stay. A number is read from one only if it can mean one thing: "40 kg" is read, "2 x 10 kg" is not.
- Bests are not saved. They are worked out from the history (`lib/forge/lifts.dart`, `lib/forge/pushups.dart`), so undoing a workout gives the right numbers. They belong to the exercise, so they stay when a workout is edited, copied or deleted. A renamed exercise can keep them.

**Back arrow.** At the top left of every screen that opens on top of another, and on the Calendar, The Forge and Skill Tree tabs (`lib/screens/back.dart`). It does the same as Android's back: from the year to the month, then to the tabs before, and at last to Today. Forms with changes ask "Discard" or "Keep editing". A running workout stays open.

Picked by Claude, not yet confirmed by Nishan: everything in `lib/forge/forge_config.dart` (20 to start, +5 and +10, the steps of 0.5 kg and 1 lb), rounding halves up, and pushups not counting as a workout.

## Changes on 2027-01-01 (asked for by Nishan)

These come before anything older below. Not tried on the phone yet. Screenshots with made-up data are in `docs/screenshots/`, starting with `2027-01-01`; the older ones there still show XP.

**XP, levels, bosses and the built-in courses are switched off "for now".** The one switch is `xpAndBossesOn` in `lib/levels/xp_config.dart`. Set it to `true` and everything described below is back.

- Nothing saved is deleted: XP, beaten bosses and ticked course steps all stay.
- XP is still saved quietly with each finished item, because that is also how the app knows what was done on which day. It is shown nowhere.
- The 7-day strip, the recap and the calendars count finished things. Bosses from before are left out.
- The streak is a plain count of active days, with no bonus or penalty. The line about mission days is hidden, since it was about extra XP.
- Hidden with XP: the difficulty of a to-do, which only set its XP, and the badges All ticked, Boss beater and High five.
- The Saturday boss is not in the app.

**Calendar.** It always opens with the month, where earlier days can be seen too. "Year" is now one grid that scrolls sideways and opens at today, from the last 12 months to the end of next year. The profile uses the same one (`ActivityCalendar` in `lib/screens/year_grid.dart`), up to today. The number of finished things is written on each day.

**Dates for a to-do.** In the Calendar, the tapped day is filled in. Below the field are the day and "Every day until…", which can both be changed before adding. The pencil changes the dates of a to-do that is there already.

**Skill Tree.** Only the skills Nishan adds. "Add a skill" now asks for a name and steps, one field each. The question file is still there as "Add from a file instead". A skill can be edited and removed, and editing keeps the ticks. Levels inside a skill come from the question file and have nothing to do with XP.

**Today.** One section with three groups: To-dos (with medicine), Workout, and Skill Tree. Skill Tree shows the next open step of up to 3 skills, and the steps ticked today. An empty group is one line that adds something. Missions are now called to-dos.

Picked by Claude, not yet confirmed by Nishan: hiding the difficulty, 3 skills on Today, and the steps of brightness (0, 1, 2 to 3, 4 to 6, and 7 or more things).

## Names and ideas added 2026-12-23 (from a call summary, approved by Nishan for the plan)

- **The Forge** is the workouts section.
- **The Skill Tree** is the learning section, with levels, checklists and bosses.
- There is one type of XP, and learning tasks give more than workouts.
- Later idea: **Classes**, which are career paths like Full Stack or Data Engineer, each with its own levels, missions, bosses and resources. Maybe a free starter class, with paid ones later. Not built for at least a month, until Nishan has tested the app.

The app now uses "The Forge" (the workouts tab) and "Skill Tree" (the tab that used to be called Level).

**Boss** means the challenge at the end of a Skill Tree level. The weekly Saturday boss is a separate, later idea.

## XP system

- Built-in tasks give fixed XP. For tasks the user adds, the user picks easy, medium or hard, each with set XP. Daily cap on XP from custom tasks so nobody farms XP.
- Medicine is a regular task: it gives ordinary task XP and has no special XP rules. (Decided by Nishan, 2026-12-23.)
- Example values discussed: to-do 10, medicine 10 like any regular task, workout 25, focus session "a chunk", level challenge about 200. A daily streak multiplies XP a bit.
- Levels (the Skill Tree): built-in first (written in a file in the app), custom levels later. Each level ends with a boss, which is a challenge to build before the next level unlocks.
- Weekly boss: the week builds Sunday to Friday, boss fight on Saturday (holiday in Nepal), like a big build or long workout. About 500 XP. Lose and no XP, but the boss returns next Saturday a bit easier.

### Boss rule (decided by Nishan, 2026-12-23)

- A boss opens only when the level has enough XP and its whole checklist is done. A level without a checklist needs only the XP.
- The next level opens when Nishan marks the boss as beaten.
- A beaten boss and a reached level are never taken back. Unticking a step before the boss is beaten locks it again.

### Default picked by Claude, easy to change

The numbers are in `lib/levels/xp_config.dart`, and the levels are in `lib/levels/levels.dart`.

- To-dos: easy 5, medium 10, hard 20 XP. Medium unless changed.
- A planned medicine dose marked Taken: 10 XP, like a medium task, whatever time it was recorded. Skip and Snooze give none.
- To-dos and daily quests together give at most 100 XP a day, streak bonus included. A quest gives 5 XP without the bonus. Medicine, workouts, learning steps and bosses are outside this limit.
- Streak: a day counts when at least one task, dose, workout, quest or learning step is done. Missed days pause the streak and don't reset it. The bonus is 5% for each streak day after the first, up to 25%, and isn't added to learning steps or bosses.
- **Mission days** (asked for by Nishan, built 2026-12-24; the numbers were picked by Claude): a day with at least 3 missions done, or all of them if fewer were due. Missions are to-dos and taken doses. Every third mission day in a row gives +30 XP once, outside the daily limit and without the streak bonus. Undo takes back exactly that.
  - A day with nothing due changes nothing. A day with to-dos left that isn't a mission day ends the run.
  - A to-do that is dropped or moved on its day still counts as due, so that can't earn a mission day. Planning a later day differently is free. A to-do added after the day already was a mission day never takes it away.
  - A skipped or unrecorded dose is left out completely. It never breaks a run or costs anything, and Today never asks for a dose to get points.
- **After days that were left** (asked for by Nishan, built 2026-12-24): a day with a to-do or workout planned and nothing at all done lowers the streak bonus by 5 points on the next active day, at most 15 for one gap and never below 0. The active day after that has the full bonus again. It never takes away XP, levels, badges or streak days.
- Both count only from the day of the update. The app writes down that day, and which past days had a workout planned, in `streak_log`.
- Undoing something takes back exactly the XP it gave. Finished work keeps its XP if the item is deleted later. Things finished before XP existed give none.
- Each level has a title, shown on the player card and the profile. "Iron Rookie" for level 2 was asked for by Nishan; Claude picked the others: Fresh Spark, Bronze Builder, Silver Smith, Golden Coder, Cobalt Closer, Platinum Ally, Titan Tuner, Nova Inventor and Neon Legend.
- Beating a boss that opens a new level shows a level-up screen once, with a short burst of light (none with reduced motion), the new level, its title and what is next (asked for by Nishan, built 2026-12-24). Undoing the boss brings back the earlier title. Levels reached before this never show it.
- 10 levels: 1 to 5 are the web development path below, and 6 to 10 are examples for Nishan to replace. Beating a boss gives 200 XP. Extra XP carries over.
- Each level can have a short checklist, and links to learn from.

### XP for learning steps

Default picked by Claude, not yet confirmed by Nishan, easy to change (`stepXp` in `lib/levels/xp_config.dart`):

- Each Skill Tree checklist step gives 40 XP, once. Undoing it takes back exactly that.
- Steps are outside the 100 XP daily task limit and get no streak bonus, but they count as activity for that day's streak.
- Steps ticked before this was built stay ticked and give no XP.

### Web development path (Skill Tree levels 1 to 5)

Approved by Nishan, 2026-12-23. Levels 6 to 10 are still examples to replace.

Steps marked * were added by Claude, not chosen by Nishan (Git basics was moved from level 5 to level 1). Nishan may still change them, and any step can be deleted in `lib/levels/levels.dart`.

Level 5: GitHub Pages can only show the website. The API and the database need another host, still to be chosen.

1. **Script Starter** (150 XP). Boss: Build a menu page that filters dishes, in plain JavaScript.
   - Checklist: basic HTML and CSS*; Git basics*; arrays and objects; functions; selecting DOM elements; creating page elements from data*; events; array filter.
   - Learn from: [The Modern JavaScript Tutorial](https://javascript.info).
2. **Component Crafter** (350 XP). Boss: Rebuild the menu page in React.
   - Checklist: starting a React project with Vite*; components; props; state; lists with keys; handling clicks.
   - Learn from: [React docs: Learn](https://react.dev/learn).
3. **Site Builder** (400 XP). Boss: Build the full restaurant website.
   - Checklist: React Router for pages; forms; CSS layout with Flexbox and Grid; making it work on phones.
   - Learn from: [MDN, for CSS](https://developer.mozilla.org/en-US/docs/Learn_web_development); [React docs, for forms](https://react.dev/learn).
4. **API Maker** (450 XP). Boss: Build an API that saves bookings to PostgreSQL.
   - Checklist: async/await*; Node and Express routes; JSON; installing PostgreSQL*; SQL basics (create table, insert, select); connecting with the pg package; safe SQL queries (parameters)*; testing the API*.
   - Learn from: [Express docs](https://expressjs.com); [PostgreSQL Tutorial](https://neon.com/postgresql/tutorial).
5. **Full-Stack Builder** (500 XP). Boss: Build the table booking app, live on GitHub.
   - Checklist: connecting React to the API with fetch; loading data with useEffect*; letting the website call the API (CORS)*; simple form checks; stopping double bookings*; keeping passwords out of GitHub*; deploying.
   - Learn from: [The Odin Project: Full Stack JavaScript](https://www.theodinproject.com/paths/full-stack-javascript).

### Skills the user adds

Asked for by Nishan and built 2027-01-01. Not tried on the phone yet.

- The user fills in a text file with 5 questions (`assets/skills/my-skill.txt`): skill, topics, challenges, number of levels, links. The questions can also be answered in the app.
- The app puts topics and challenges into levels by fixed rules in `lib/skills/skill_planner.dart`, with no AI and no internet. The user sees the levels before adding the skill.
- Everything in a level must be ticked to open the next one. These levels don't need XP and have no boss.

Defaults picked by Claude, not yet confirmed by Nishan: a topic gives 40 XP and a challenge 100 XP, with the same rules as learning steps (`lib/levels/xp_config.dart`). About 4 topics or 2 challenges make a level, at most 10 unless the user asks for up to 20. A level without a challenge gets a simple one. Removing a skill keeps its XP.

## Look

Dark theme, arcade feel, neon accents, small animations when a task is done.

## Dashboard, top to bottom

Approved by Nishan and built 2026-12-23. Screenshots with made-up data are in `docs/screenshots/`.

1. Top bar: avatar on the left, which opens the profile; on the right a bell with the number of things left today, in the accent of Today. Tapping it opens today's list in time order.
2. A one-line "Add a mission" field that always stays in reach, then a one-line "Reminders can't ring yet" warning if there is a problem. The warning opens the medicine page.
3. Player card: level and title, glowing XP bar, streak, English date and Nepali (Bikram Sambat) date. Works offline with the `nepali_utils` package. At its bottom is the neon boss button. Locked: a lock and what is left, such as "Locked: 3 steps and 80 XP to go". Ready: bright, with "Fight the boss" and one short glow. It only opens the Skill Tree at the boss, where the boss can be marked as beaten once it is open.
4. Today's workout from The Forge, in one line: its name, number of exercises and Start, or Continue, or a rest day. With no workouts yet, a small "Plan a workout" line.
5. Today's missions: to-dos and medicine as tap-to-complete XP cards. The section is always there. Medicine shows only on days with a dose. One card is marked "Next". With nothing planned, it shows an "Add a mission" button and when the next medicine is.
   Under the title is one quiet line about mission days, such as "Finish today's to-dos for +30 XP".
   A to-do is for one day, or for every day until a last day (asked for by Nishan, built 2026-12-24). The last day is included. Each day is a mission of its own with its own XP, and has a small repeat icon. A day left undone just passes and is never in "Move or drop?". Editing or dropping asks "Only this day" or "This and later days", and finished days never change. Defaults picked by Claude: "until" means every single day, with no other patterns; and a day moved to another date becomes a to-do of its own.
6. Daily quests (asked for by Nishan, built 2026-12-24): up to 3 small things for every day, 5 XP each inside the 100 XP daily limit, with Undo. The first ones are drink water, walk 5,000 steps and tidy up for 10 minutes. They can be changed, removed or switched off with the pencil. They start fresh each local day, and one left undone just passes. They are ticked by hand, with no health permissions. They count as activity for the streak, but not as missions and not on the bell.
7. The last 7 days, glowing brighter for more XP, with the XP written below. A tap opens the weekly recap (asked for by Nishan, built 2026-12-24): Sunday to Saturday, with the XP, workouts done, bosses beaten and a bar for each day, and arrows to earlier weeks. It is worked out from the saved XP, so it follows every undo.

Changed 2026-12-23, after Nishan said there were no missions: on their phone's screen size the big reminder warning pushed the missions below the screen, and an empty day showed only one plain line. The warning is now one line, and the workout above the missions is kept small, so that the missions title is on screen without scrolling.

Changed 2026-12-24, after Nishan said they saw no neon button for the boss: the boss was only on a quiet card at the end of the page. The button replaces that card.

The tabs are Today, Calendar, The Forge and Skill Tree. Medicine has no tab, as Nishan asked: doses are missions, and everything else (add, edit, pause, delete, history, permission, names on the lock screen, test reminder) is on the "Medicine and reminders" page. It opens from the profile; the button for it on Today was removed on 2026-12-24, as Nishan asked ("Move it to profile"). The reminder warning on Today and the three-dot menu of a dose also lead there. A new tab is added in the `HomeTab` list in `lib/screens/home_shell.dart`.

Left out for now: super mode, the Saturday boss and its health bar, and the focus timer.

## The Forge (workouts)

Asked for by Nishan: workouts for a specific day or in a loop that can be changed, and today's workout at the top of Today. Built 2026-12-23. Screenshots with made-up data are in `docs/screenshots/`.

- A workout has a name and exercises. Each has sets, reps or seconds, and if wanted a weight note and a rest time. The app fills in and suggests nothing.
- A workout can be planned once for a date, or in one loop. The loop is either in order (such as push, pull, legs, rest) or by weekday. A one-off shows next to the loop's workout.
- In order: a missed workout waits and is offered the next day. Rest days pass by themselves. By weekday: a missed day is simply left. "Skip this one" works in both. Nothing is ever called late.
- Editing, pausing or restarting the loop changes only today's unstarted workout and later days. A started or finished workout has its own copy, so the history never changes.
- Doing a workout: tick each set, a rest timer that follows the clock, "Short version" with one set of each exercise, and Finish at any time. An open workout is still there after closing the app.
- The Forge tab shows today, the next 7 days, the loop, the workouts and the history. The Calendar marks workout days with a bar, and the bell counts workouts.

Defaults picked by Claude, not yet confirmed by Nishan (the numbers are in `lib/levels/xp_config.dart`):

- A finished workout gives 25 XP, short or not, if at least one set was ticked. The first 2 workouts of a day give XP, outside the 100 XP task limit and with the streak bonus. More workouts still count for the streak.
- A workout counts for the day of its last ticked set, also if it is finished after midnight.
- Skipping in an ordered loop offers the next one today. Finishing one offers the next one the day after.
- A pause also stops rest days from passing. After an edit, the loop goes on from the same workout, or from the next one that is left.
- A one-off from an earlier day can be moved to today or dropped.
- There is one loop at a time, and one open workout at a time.

Not built: workout notifications, sounds and progress charts.

### Workouts to start at any time

Agreed with Nishan and built 2026-12-26. Not tried on the phone yet. They are next to the loop and the planned workouts above, which did not change.

- Six workouts: Running, Walking, Cycling, Jump rope, Weight training and Stretching (first called Yoga). Nishan can add more: a name, an icon, and timer or sets and reps.
- Every workout has a clock that counts up, with pause. It follows the phone's clock, so closing the app doesn't stop it. Jump rope can save a number of jumps at the end.
- Weight training: own exercises, reps typed for each set and filled in from last time, and a rest timer between sets.
- "Last 7 days" in The Forge has one row for each day. The "Workouts" calendar on the profile goes back to the first workout. Both open the same page for a day.
- Finished workouts are kept for good. There is no undo or delete, so Finish first shows what will be saved.
- Health Connect: steps, distance and runs are only read, never written, when the app opens or comes back. They are also saved in the app. Android gives at most 30 days from before connecting.

Defaults picked by Claude, not yet confirmed by Nishan:

- They give 25 XP like planned workouts and share the limit of 2 a day. One on the timer needs at least 1 minute (`shortestWorkoutWithXp` in `lib/levels/xp_config.dart`).
- Runs from Health Connect show in the days and the calendar, but give no XP and no streak day.
- A run that was also timed in the app shows once, with the time from the app and the distance from Health Connect.
- A workout counts for the day it was started.
- The rest is 60 seconds until changed. The calendar is brighter from 15, 30 and 60 minutes.

## Profile

Approved by Nishan and built 2026-12-23. It opens from the avatar on the dashboard. A screenshot with made-up data is in `docs/screenshots/`.

- An original pixel-art avatar, drawn in code in layers (`lib/screens/avatar.dart`), with level, title, total XP and longest streak.
- "Medicine and reminders", right under the main numbers and always there, also with no medicine added or when the saved XP can't be read (moved here from Today for Nishan, 2026-12-24).
- A green calendar of workouts, like the one on GitHub (2026-12-26). See The Forge.
- A neon calendar of the last 12 months, ending today. More XP glows brighter and the XP is written on each day. Tapping a day shows its date and XP.
- Badges for what the app already does, listed in `lib/levels/badges.dart`: first task, first learning step, 3 and 7 days in a row, first finished checklist, first boss and level 5. There are none for taking medicine on time or for the number of doses. Undoing the tap that earned a badge takes it back.

Default picked by Claude, not yet confirmed by Nishan (`longestStreakMaxGap` in `lib/levels/xp_config.dart`): the longest streak is the most days in a row with a task, dose, workout or learning step done, and the 3 and 7 day badges use it too. The streak on the dashboard is different: it counts all active days and never resets.

Later ideas, not built: Rift badges, avatar items and loot, super mode, the Saturday boss, and a level editor.

## Open questions (added by Claude, not decided by Nishan)

- Streaks: the first idea avoided them because one missed day can make people quit. For now a missed day pauses the streak. Does that feel right?
- The profile's longest streak needs days in a row, while the dashboard streak never resets. Is that difference right?
- Workouts: are 25 XP, 2 workouts a day with XP, and the other defaults in The Forge right?
- How much XP a focus session gives is not set yet. The daily cap and streak bonus have defaults above.

Conflicts with the ideas added 2026-12-23, noted by Claude and not decided:

- Are 40 XP for a learning step, and its rules above, right? And does a focus session count as learning, once it exists?
- Learning to-dos: a to-do gives at most 20 XP before the streak bonus, which is less than a workout, and the app can't tell a learning to-do from any other. To-dos also stop at 100 XP a day. Decide whether learning tasks need their own type, XP and limit.
- Levels currently unlock with XP from everything, including to-dos, medicine and later workouts, plus the checklist and boss. Decide whether Skill Tree levels should depend on all XP or only learning.
- Classes would each have their own levels, while the app has one level list. Decide later whether the current web development path becomes the Full Stack class.
- Example levels 6 to 10 are general "make something" ideas, not part of a learning path. Decide what should follow level 5 in the Skill Tree.
