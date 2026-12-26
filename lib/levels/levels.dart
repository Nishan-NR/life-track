import 'level_progress.dart';

/// The levels, in order. Levels 1 to 5 are Nishan's web development path.
/// Levels 6 to 10 are still STARTER EXAMPLES to replace.
///
/// - `id` is how the app remembers a finished level. Never change it or use it
///   twice. Everything else can be changed at any time.
/// - `title` is what you are called in this level, on the player card and the
///   profile. The titles were picked by Claude.
/// - `xp` is how much to collect in this level. XP you have left over counts
///   towards the next level, and so does the XP from the boss.
/// - `challenge` is what to build to beat the level's boss.
/// - `steps` is an optional checklist of any length. The boss opens only once
///   every step is ticked. The first part of a step is
///   its id, which is how the app remembers its tick. Keep it the same when you
///   change the text or the order, and don't use it twice in one level. Steps
///   marked "Added by Claude" are suggestions, and any step can be deleted.
/// - `resources` is an optional list of links to learn from.
const levels = [
  Level(
    id: 'level-1',
    name: 'Script Starter',
    title: 'Fresh Spark',
    xp: 150,
    challenge: 'Build a menu page that filters dishes, in plain JavaScript.',
    steps: [
      // Added by Claude.
      LevelStep('html-css', 'Basic HTML and CSS'),
      // Moved here from level 5 by Claude.
      LevelStep('git', 'Git basics'),
      LevelStep('arrays-objects', 'Arrays and objects'),
      LevelStep('functions', 'Functions'),
      LevelStep('dom-select', 'Selecting DOM elements'),
      // Added by Claude.
      LevelStep('dom-create', 'Creating page elements from data'),
      LevelStep('events', 'Events'),
      LevelStep('array-filter', 'Array filter'),
    ],
    resources: [
      Resource('The Modern JavaScript Tutorial', 'https://javascript.info'),
    ],
  ),
  Level(
    id: 'level-2',
    name: 'Component Crafter',
    title: 'Iron Rookie',
    xp: 350,
    challenge: 'Rebuild the menu page in React.',
    steps: [
      // Added by Claude.
      LevelStep('vite', 'Starting a React project with Vite'),
      LevelStep('components', 'Components'),
      LevelStep('props', 'Props'),
      LevelStep('state', 'State'),
      LevelStep('lists-keys', 'Lists with keys'),
      LevelStep('clicks', 'Handling clicks'),
    ],
    resources: [
      Resource('React docs: Learn', 'https://react.dev/learn'),
    ],
  ),
  Level(
    id: 'level-3',
    name: 'Site Builder',
    title: 'Bronze Builder',
    xp: 400,
    challenge: 'Build the full restaurant website.',
    steps: [
      LevelStep('router', 'React Router for pages'),
      LevelStep('forms', 'Forms'),
      LevelStep('css-layout', 'CSS layout with Flexbox and Grid'),
      LevelStep('phones', 'Making it work on phones'),
    ],
    resources: [
      Resource(
        'MDN, for CSS',
        'https://developer.mozilla.org/en-US/docs/Learn_web_development',
      ),
      Resource('React docs, for forms', 'https://react.dev/learn'),
    ],
  ),
  Level(
    id: 'level-4',
    name: 'API Maker',
    title: 'Silver Smith',
    xp: 450,
    challenge: 'Build an API that saves bookings to PostgreSQL.',
    steps: [
      // Added by Claude.
      LevelStep('async-await', 'async/await'),
      LevelStep('express-routes', 'Node and Express routes'),
      LevelStep('json', 'JSON'),
      // Added by Claude.
      LevelStep('install-postgres', 'Installing PostgreSQL'),
      LevelStep('sql-basics', 'SQL basics (create table, insert, select)'),
      LevelStep('pg', 'Connecting with the pg package'),
      // Added by Claude.
      LevelStep('safe-sql', 'Safe SQL queries (parameters)'),
      // Added by Claude.
      LevelStep('test-api', 'Testing the API'),
    ],
    resources: [
      Resource('Express docs', 'https://expressjs.com'),
      Resource('PostgreSQL Tutorial', 'https://neon.com/postgresql/tutorial'),
    ],
  ),
  Level(
    id: 'level-5',
    name: 'Full-Stack Builder',
    title: 'Golden Coder',
    xp: 500,
    challenge: 'Build the table booking app, live on GitHub.',
    steps: [
      LevelStep('fetch', 'Connecting React to the API with fetch'),
      // Added by Claude.
      LevelStep('use-effect', 'Loading data with useEffect'),
      // Added by Claude.
      LevelStep('cors', 'Letting the website call the API (CORS)'),
      LevelStep('form-checks', 'Simple form checks'),
      // Added by Claude.
      LevelStep('double-bookings', 'Stopping double bookings'),
      // Added by Claude.
      LevelStep('secrets', 'Keeping passwords out of GitHub'),
      LevelStep('deploy', 'Deploying'),
    ],
    resources: [
      Resource(
        'The Odin Project: Full Stack JavaScript',
        'https://www.theodinproject.com/paths/full-stack-javascript',
      ),
    ],
  ),

  // Starter examples from here on.
  Level(
    id: 'level-6',
    name: 'Finisher',
    title: 'Cobalt Closer',
    xp: 550,
    challenge: 'Finish one thing you started and left.',
    steps: [
      LevelStep('list-what-you-left', 'List what you left unfinished'),
      LevelStep('pick-the-one-closest', 'Pick the one closest to done'),
      LevelStep('write-down-what-is', 'Write down what is left'),
    ],
  ),
  Level(
    id: 'level-7',
    name: 'Sharer',
    title: 'Platinum Ally',
    xp: 600,
    challenge: 'Make something for someone else and give it to them.',
    steps: [
      LevelStep('choose-a-person', 'Choose a person'),
      LevelStep('think-of-one-thing', 'Think of one thing they would enjoy'),
    ],
  ),
  Level(
    id: 'level-8',
    name: 'Improver',
    title: 'Titan Tuner',
    xp: 700,
    challenge: 'Make a better second version of something you built.',
    steps: [
      LevelStep('choose-one-of-your', 'Choose one of your builds'),
      LevelStep('write-down-one-thing', 'Write down one thing to improve'),
      LevelStep('ask-someone-what-they', 'Ask someone what they think of it'),
    ],
  ),
  Level(
    id: 'level-9',
    name: 'Inventor',
    title: 'Nova Inventor',
    xp: 800,
    challenge: 'Build an idea that is fully your own.',
    steps: [
      LevelStep('collect-ideas-for-a', 'Collect ideas for a week'),
      LevelStep('pick-your-favourite', 'Pick your favourite'),
      LevelStep('split-it-into-small', 'Split it into small parts'),
      LevelStep('build-the-first-part', 'Build the first part'),
    ],
  ),
  Level(
    id: 'level-10',
    name: 'Maker',
    title: 'Neon Legend',
    xp: 900,
    challenge: 'Do one bigger project over a few days and show it to someone.',
    steps: [
      LevelStep('choose-a-project-for', 'Choose a project for three to five days'),
      LevelStep('plan-one-small-part', 'Plan one small part for each day'),
      LevelStep('decide-who-to-show', 'Decide who to show it to'),
    ],
  ),
];
