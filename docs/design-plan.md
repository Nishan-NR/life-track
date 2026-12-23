Status: the level system (XP, streak, levels, challenges and checklists) is being built, starting 2026-12-23. Nishan is still thinking about the dashboard. Nothing else here is built yet, and Nishan is still adding ideas. Source: summary of a voice call, saved 2026-12-23.

# Life Track design plan

## Names and ideas added 2026-12-23 (from a call summary, approved by Nishan for the plan)

- **The Forge** is the workouts section.
- **The Skill Tree** is the learning section, with levels, checklists and bosses.
- There is one type of XP, and learning tasks give more than workouts.
- Later idea: **Classes**, which are career paths like Full Stack or Data Engineer, each with its own levels, missions, bosses and resources. Maybe a free starter class, with paid ones later. Not built for at least a month, until Nishan has tested the app.

These names are only in this plan for now. The app still shows "Level", and it has no workouts section yet.

## XP system

- Built-in tasks give fixed XP. For tasks the user adds, the user picks easy, medium or hard, each with set XP. Daily cap on XP from custom tasks so nobody farms XP.
- Medicine is a regular task: it gives ordinary task XP and has no special XP rules. (Decided by Nishan, 2026-12-23.)
- Example values discussed: to-do 10, medicine 10 like any regular task, workout 25, focus session "a chunk", level challenge about 200. A daily streak multiplies XP a bit.
- Levels (the Skill Tree): built-in first (written in a file in the app), custom levels later. Each level ends with a challenge to build before the next unlocks.
- Weekly boss: the week builds Sunday to Friday, boss fight on Saturday (holiday in Nepal), like a big build or long workout. About 500 XP. Lose and no XP, but the boss returns next Saturday a bit easier.

### Default picked by Claude, easy to change

The numbers are in `lib/levels/xp_config.dart`, and the levels are in `lib/levels/levels.dart`.

- To-dos: easy 5, medium 10, hard 20 XP. Medium unless changed.
- A planned medicine dose marked Taken: 10 XP, like a medium task, whatever time it was recorded. Skip and Snooze give none.
- To-dos give at most 100 XP a day, streak bonus included. Medicine and level challenges are outside this limit.
- Streak: a day counts when at least one task or dose is done. Missed days pause the streak and don't reset it. The bonus is 5% for each streak day after the first, up to 25%, and isn't added to challenges.
- Undoing something takes back exactly the XP it gave. Finished work keeps its XP if the item is deleted later. Things finished before XP existed give none.
- 10 levels: 1 to 5 are the web development path below, and 6 to 10 are examples for Nishan to replace. The next level needs the XP and the challenge, which gives 200 XP. Extra XP carries over.
- A challenge can be marked as done once the level's XP is reached.
- Each level can have a short checklist, and links to learn from. The steps are optional: in the current app they give no XP (40 XP each is planned, see below) and don't block the challenge or the next level. One setting, `checklistRequired`, makes them required.

### Planned XP for learning steps

Default picked by Claude, not yet confirmed by Nishan, easy to change:

- Each Skill Tree checklist step gives 40 XP.
- A workout stays at 25 XP.

The app does not do this yet. Checklist steps still give 0 XP there.

### Web development path (Skill Tree levels 1 to 5)

Approved by Nishan, 2026-12-23. Levels 6 to 10 are still examples to replace.

Steps marked * were added by Claude, not chosen by Nishan (Git basics was moved from level 5 to level 1). Nishan may still change them, and any step can be deleted in `lib/levels/levels.dart`.

Level 5: GitHub Pages can only show the website. The API and the database need another host, still to be chosen.

1. **Script Starter** (150 XP). Challenge: Build a menu page that filters dishes, in plain JavaScript.
   - Checklist: basic HTML and CSS*; Git basics*; arrays and objects; functions; selecting DOM elements; creating page elements from data*; events; array filter.
   - Learn from: [The Modern JavaScript Tutorial](https://javascript.info).
2. **Component Crafter** (350 XP). Challenge: Rebuild the menu page in React.
   - Checklist: starting a React project with Vite*; components; props; state; lists with keys; handling clicks.
   - Learn from: [React docs: Learn](https://react.dev/learn).
3. **Site Builder** (400 XP). Challenge: Build the full restaurant website.
   - Checklist: React Router for pages; forms; CSS layout with Flexbox and Grid; making it work on phones.
   - Learn from: [MDN, for CSS](https://developer.mozilla.org/en-US/docs/Learn_web_development); [React docs, for forms](https://react.dev/learn).
4. **API Maker** (450 XP). Challenge: Build an API that saves bookings to PostgreSQL.
   - Checklist: async/await*; Node and Express routes; JSON; installing PostgreSQL*; SQL basics (create table, insert, select); connecting with the pg package; safe SQL queries (parameters)*; testing the API*.
   - Learn from: [Express docs](https://expressjs.com); [PostgreSQL Tutorial](https://neon.com/postgresql/tutorial).
5. **Full-Stack Builder** (500 XP). Challenge: Build the table booking app, live on GitHub.
   - Checklist: connecting React to the API with fetch; loading data with useEffect*; letting the website call the API (CORS)*; simple form checks; stopping double bookings*; keeping passwords out of GitHub*; deploying.
   - Learn from: [The Odin Project: Full Stack JavaScript](https://www.theodinproject.com/paths/full-stack-javascript).

## Look

Dark theme, arcade feel, neon accents, small animations when a task is done.

## Dashboard, top to bottom

Nishan is still thinking about this part.

1. Top bar: avatar left; notification bell on the right with a red badge for what's left today (tap: today's list in time order).
2. Player card: level, glowing XP bar, streak flame, English date with the Nepali (Bikram Sambat) date under it. Works offline, for example with the nepali_utils package.
3. Today's workout, from The Forge, at the top of the quests: the planned session (like "push day, four exercises") with a start button that runs the timers; rest days show a recovery card.
4. Today's quests as tappable XP cards. Medicine is just another quest card, shown only on days with a dose, with no countdown at the top. Reminders still fire on the phone.
5. A big focus button that starts a study timer and gives XP.
6. Current Skill Tree level challenge progress and the Saturday boss's health bar.
7. A small strip of a neon GitHub-style contribution calendar.

## Profile

Level, total XP, longest streak, badges (like first challenge beaten, seven-day streak), and the full contribution calendar, glowing brighter on high-XP days.

## Open questions (added by Claude, not decided by Nishan)

- Streaks: the first idea avoided them because one missed day can make people quit. For now a missed day pauses the streak. Does that feel right?
- Red badge: the current app avoids red for unfinished things. Keep red here, or use a neon accent?
- How much XP a focus session gives is not set yet. The daily cap and streak bonus have defaults above.

Conflicts with the ideas added 2026-12-23, noted by Claude and not decided:

- Learning and workout XP: the value of a checklist step is covered by the default above (40 XP for a step, 25 for a workout), once Nishan confirms it. In the current app, steps still give 0 XP and only the level challenge gives 200. Still open: whether a focus session counts as a learning task, since its XP is not set.
- Do the 40 XP for a checklist step count towards the 100 XP daily task limit, and do they get the streak bonus?
- Learning to-dos: a to-do gives at most 20 XP before the streak bonus, which is less than a workout, and the app can't tell a learning to-do from any other. To-dos also stop at 100 XP a day. Decide whether learning tasks need their own type, XP and limit.
- "Boss" now has two possible meanings: the challenge at the end of a Skill Tree level, and the weekly Saturday boss. Decide whether they are the same thing or need different names.
- Levels currently unlock with XP from everything, including to-dos, medicine and later workouts, plus the challenge. Decide whether Skill Tree levels should depend on all XP or only learning.
- Classes would each have their own levels, while the app has one level list. Decide later whether the current web development path becomes the Full Stack class.
- Example levels 6 to 10 are general "make something" ideas, not part of a learning path. Decide what should follow level 5 in the Skill Tree.
