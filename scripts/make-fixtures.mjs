// Writes the parity fixtures: thousands of cases run through the web app's own rules,
// with what they returned, for the Swift tests to reproduce exactly.
//
//   node scripts/make-fixtures.mjs
//
// The web prototype is read from a checkout of it: $HATCHERY_WEB if set, otherwise a
// MyLedger folder beside this repo. The committed fixtures came from the commit named in
// the README; the cases come from a seeded generator, so running this against that
// commit writes the same files again.
//
// The app is the source of truth now, not the prototype. This is kept so the fixtures
// can be traced and reproduced — not to keep the app in step with the web.
//
// Logs are written with their days in date order. The web app walks days in the order
// they were first written and the port walks them in date order (see TaskLog.swift);
// with the two orders the same, every answer has to match.

process.env.TZ = 'UTC';

import { writeFileSync, mkdirSync, existsSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, resolve } from 'path';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.env.HATCHERY_WEB || resolve(here, '../../MyLedger'));
if (!existsSync(resolve(web, 'src/game.js'))) {
  console.error(`No web app at ${web}. Clone MyLedger beside this repo, or set HATCHERY_WEB.`);
  process.exit(1);
}
const src = (f) => import(resolve(web, 'src', f));
const { seedFromId, seedAt } = await src('seeds.js');
const dates = await src('dates.js');
const { repeatsOn } = await src('schedule.js');
const { taskLog } = await src('tasks.js');
const { computeStreak } = await src('streak.js');
const { dayView } = await src('dayView.js');
const { colorOf, NO_GOAL_ID } = await src('goals.js');
const { buildReport, pct } = await src('report.js');
const items = await src('items.js');
const game = await src('game.js');
const pixels = await src('pixels.js');

const out = resolve(here, '../HatcheryCore/Tests/HatcheryCoreTests/Fixtures');
mkdirSync(out, { recursive: true });
const write = (name, data) => {
  writeFileSync(resolve(out, `${name}.json`), JSON.stringify(data));
  console.log(`${name}.json: ${Array.isArray(data) ? data.length : Object.keys(data).length} entries`);
};

// mulberry32: small, seeded, and the same in every Node.
let state = 0x5eed;
const rand = () => {
  state = (state + 0x6d2b79f5) | 0;
  let t = Math.imul(state ^ (state >>> 15), 1 | state);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const int = (lo, hi) => lo + Math.floor(rand() * (hi - lo + 1));
const pick = (xs) => xs[Math.floor(rand() * xs.length)];
const chance = (p) => rand() < p;
const some = (xs, p) => xs.filter(() => chance(p));
const nullish = (x) => (x === undefined || x === null || x === '' ? null : x);
let idCount = 0;
const newId = () => `${(1700000000000 + int(0, 1e9)).toString(36)}${(idCount++).toString(36)}`;

const TODAY = '2026-11-18';
const near = (spread) => dates.toDateStr(dates.addDays(dates.fromDateStr(TODAY), int(-spread, spread)));

// ---- seeds ----
{
  const ids = ['', 'a', 'pet', 'm3k9x2abc', 'zzzzzzzzzz', '狐狸', 'fox🦊', '🦊🐸🐱', 'é', 'é'];
  for (let i = 0; i < 300; i += 1) ids.push(newId());
  write('seeds', ids.map((id) => {
    const seed = seedFromId(id);
    return { id, seed, at: [0, 1, 2, 3, 4, 5, 6, 7, 8, 40].map((k) => seedAt(seed, k)) };
  }));
}

// ---- dates ----
{
  const cases = [];
  for (let i = 0; i < 600; i += 1) {
    const key = dates.toDateStr(new Date(int(1900, 2100), int(0, 11), int(1, 31)));
    const shifts = [-400, -31, -7, -1, 1, 6, 29, 366];
    cases.push({
      key,
      weekday: dates.fromDateStr(key).getDay(),
      daysInMonth: dates.daysInMonth(key),
      startOfWeek: dates.toDateStr(dates.startOfWeek(dates.fromDateStr(key))),
      shifted: shifts.map((n) => [n, dates.toDateStr(dates.addDays(dates.fromDateStr(key), n))]),
    });
  }
  const ranges = [];
  for (let i = 0; i < 60; i += 1) {
    const a = near(40); const b = near(40);
    ranges.push({ start: a, end: b, range: dates.dateRange(a, b) });
  }
  write('dates', { cases, ranges });
}

// ---- repeating tasks ----
const randomRepeat = (goalIds = [null]) => {
  const r = { id: newId(), name: pick(['Water plants', 'Gym', 'rent', 'Read', 'Stretch', 'bins']) };
  if (chance(0.8)) r.createdDate = near(60);
  if (chance(0.4)) r.endDate = near(60); else if (chance(0.3)) r.endDate = null;
  if (chance(0.3)) r.time = pick(['07:00', '08:30', '18:00', '21:15']);
  r.goalId = pick(goalIds);
  const kind = int(0, 3);
  if (kind === 0) { r.freq = 'weekly'; r.days = some([0, 1, 2, 3, 4, 5, 6], 0.5); }
  else if (kind === 1) { r.days = some([0, 1, 2, 3, 4, 5, 6], 0.4); } // stored before freq existed
  else if (kind === 2) { r.freq = 'monthly'; r.monthDays = some([1, 2, 15, 28, 29, 30, 31], 0.35); }
  else { r.freq = 'monthly'; if (chance(0.5)) r.monthDays = []; }
  return r;
};
{
  const cases = [];
  for (let i = 0; i < 250; i += 1) {
    const r = randomRepeat();
    const on = [];
    const start = int(-80, 0);
    for (let d = 0; d < 70; d += 1) on.push(dates.toDateStr(dates.addDays(dates.fromDateStr(TODAY), start + d)));
    cases.push({ repeat: r, from: on[0], hits: on.map((ds) => (repeatsOn(r, ds) ? '1' : '0')).join('') });
  }
  // Every month-end clamp, in a leap year and not.
  for (const n of [28, 29, 30, 31]) {
    for (const y of [2026, 2028]) {
      const r = { id: `clamp-${n}-${y}`, name: 'x', freq: 'monthly', monthDays: [n], createdDate: '2000-01-01' };
      const from = `${y}-01-01`;
      const on = dates.dateRange(from, `${y}-12-31`);
      cases.push({ repeat: r, from, hits: on.map((ds) => (repeatsOn(r, ds) ? '1' : '0')).join('') });
    }
  }
  write('schedule', cases);
}

// ---- the task log, the day page, the streak and the report ----
const projectTask = (t) => ({
  id: t.id,
  name: t.name,
  time: nullish(t.time),
  goalId: nullish(t.goalId),
  isRecurring: !!t.isRecurring,
  carryOver: !t.isRecurring && !!t.carryOver,
  carriedFrom: nullish(t.carriedFrom),
  ...(t.isRecurring ? {
    days: t.days, freq: t.freq, monthDays: t.monthDays, createdDate: nullish(t.createdDate), endDate: nullish(t.endDate),
  } : {}),
});
const goalNames = ['Home', 'Work', 'Move house', 'Health'];
const taskNames = ['Laundry', 'laundry', 'Dishes', 'apple pie', 'Banana bread', 'Call mum', 'Post parcel', 'Return book', '  Laundry ', ''];

const cases = [];
for (let c = 0; c < 110; c += 1) {
  const goals = goalNames.slice(0, int(0, 4)).map((name, i) => {
    const g = { id: `g${i}`, name, kind: pick(['ongoing', 'project', undefined]), achievedDate: chance(0.2) ? near(10) : null };
    if (chance(0.3)) g.colorSlot = int(-2, 9);
    return g;
  });
  const goalIds = [null, ...goals.map((g) => g.id), 'deleted-goal'];
  const recurring = Array.from({ length: int(0, 4) }, () => randomRepeat(goalIds));
  const dayKeys = [...new Set(Array.from({ length: int(0, 12) }, () => near(20)))].sort();
  const days = {};
  const allIds = recurring.map((r) => r.id);
  dayKeys.forEach((ds) => {
    const oneOff = Array.from({ length: int(0, 4) }, () => {
      const t = { id: newId(), name: pick(taskNames), goalId: pick(goalIds) };
      if (chance(0.3)) t.time = pick(['07:00', '09:00', '09:00', '13:30']);
      if (chance(0.35)) t.carryOver = true;
      return t;
    });
    allIds.push(...oneOff.map((t) => t.id));
    days[ds] = { oneOff, completed: {}, removedRecurring: some(recurring.map((r) => r.id), 0.2) };
  });
  // Ticks land anywhere, including a carried task ticked on a day other than the one it
  // is stored on, and unticks written as false.
  dayKeys.forEach((ds) => {
    some(allIds, 0.25).forEach((id) => { days[ds].completed[id] = chance(0.8); });
  });

  const log = taskLog({ days, recurring, todayStr: TODAY });
  const queryDates = [...new Set([TODAY, ...dayKeys, near(20), near(20)])].sort();
  const tasksOn = Object.fromEntries(queryDates.map((ds) => [ds, log.tasksOn(ds).map(projectTask)]));

  const filters = [null, NO_GOAL_ID, 'deleted-goal', ...goals.map((g) => g.id)];
  const views = queryDates.slice(0, 4).flatMap((ds) => filters.map((filter) => {
    const v = dayView({ tasks: log.tasksOn(ds), completed: log.dayOf(ds).completed, goals, filter, t: (k) => k });
    return {
      date: ds, filter,
      tasks: v.tasks.map((x) => x.id),
      sections: v.sections.map((s) => ({ key: s.key, ids: s.tasks.map((x) => x.id) })),
      done: v.done,
      perGoal: v.perGoal,
    };
  }));

  const belongsTo = (gid) => (gid === NO_GOAL_ID
    ? (item) => !goals.some((g) => g.id === item.goalId)
    : (item) => (item.goalId || null) === gid);
  const history = Object.fromEntries([...goals.map((g) => g.id), NO_GOAL_ID].map((gid) => [gid,
    log.history(belongsTo(gid)).map((row) => ({ id: row.id, date: row.dateStr, sourceDate: row.sourceDateStr, completed: row.completed }))]));

  const presets = Array.from({ length: int(0, 3) }, () => ({ id: newId(), name: pick(taskNames), goalId: pick(goalIds) }));
  const reportRange = dates.dateRange(dates.toDateStr(dates.addDays(dates.fromDateStr(TODAY), -int(0, 20))), TODAY);
  const report = buildReport({ dateStrs: reportRange, getTasks: log.tasksOn, isDone: (ds, id) => !!log.dayOf(ds).completed[id], goals, presets });
  const projectSection = (s) => s && ({
    goalId: s.goalId, done: s.done, due: s.due,
    repeats: s.repeats.map((r) => ({ id: r.id, name: r.name, time: r.time, dots: r.dots, done: r.done, due: r.due })),
    oneOffs: s.oneOffs.map((o) => ({ key: o.key, name: o.name, count: o.count })),
  });

  cases.push({
    today: TODAY,
    goals,
    recurring,
    days,
    presets,
    doneOn: log.doneOn,
    homeDay: Object.fromEntries(dayKeys.flatMap((ds) => days[ds].oneOff.map((t) => [t.id, [ds, log.homeDay(t.id, ds), log.homeDay(t.id)]]))),
    tasksOn,
    stepsComplete: Object.fromEntries([...goals.map((g) => g.id), 'deleted-goal'].map((gid) => [gid, log.stepsComplete(gid)])),
    history,
    views,
    streak: computeStreak(days, TODAY),
    total: game.totalCompleted(days),
    colors: [...goals, { id: 'not-in-list' }, null].map((g) => {
      const css = colorOf(goals, g);
      const m = /--goal-(\d)/.exec(css);
      return m ? Number(m[1]) - 1 : null;
    }),
    report: {
      range: reportRange,
      sections: report.sections.map(projectSection),
      others: projectSection(report.others),
      percents: report.sections.map((s) => pct(s.done, s.due)),
    },
  });
}
write('tasks', cases);

// A streak needs long runs and gaps, which the random logs above are too short to have.
{
  const streaks = [];
  for (let i = 0; i < 70; i += 1) {
    const days = {};
    let cursor = dates.fromDateStr(TODAY);
    const span = int(0, 90);
    for (let d = 0; d < span; d += 1) {
      const ds = dates.toDateStr(dates.addDays(cursor, -d));
      if (chance(0.7)) days[ds] = { oneOff: [], completed: { a: chance(0.85), b: chance(0.2) }, removedRecurring: [] };
    }
    const sorted = Object.fromEntries(Object.keys(days).sort().map((k) => [k, days[k]]));
    streaks.push({ today: TODAY, days: sorted, streak: computeStreak(sorted, TODAY) });
  }
  write('streak', streaks);
}

// ---- where pets stand ----
{
  const nest = items.defaultIn('nest');
  const nestShape = { at: nest.at, width: nest.pieces[0].w };
  const areas = [];
  for (let w = 120; w <= 200; w += 1) areas.push({ width: w, area: items.playArea(nestShape, w), bare: items.playArea(null, w) });
  const spreads = [];
  for (let i = 0; i < 400; i += 1) {
    const lo = rand() * 0.5; const hi = lo + rand() * 0.6;
    const fixed = pick([null, lo + rand() * (hi - lo), lo - 0.1, hi + 0.1, lo, hi]);
    const count = int(0, 8);
    const xs = items.spreadOut(count, [lo, hi], fixed);
    spreads.push({ count, lo, hi, fixed, xs, lanes: items.lanesFor(xs, fixed) });
  }
  // Ties, which only a stable sort orders the same way twice.
  const ties = [];
  for (let i = 0; i < 100; i += 1) {
    const xs = Array.from({ length: int(0, 7) }, () => pick([0.2, 0.4, 0.4, 0.6, 0.8]));
    const fixed = pick([null, 0.4, 0.5]);
    ties.push({ xs, fixed, lanes: items.lanesFor(xs, fixed) });
  }
  // The one on show exactly mid-floor, in numbers floating point holds exactly: splits
  // that mirror each other tie, and which one wins is the rule being pinned down.
  for (const [lo, hi] of [[0.25, 0.75], [0, 1], [0.125, 0.875]]) {
    for (let count = 1; count <= 8; count += 1) {
      const fixed = (lo + hi) / 2;
      const xs = items.spreadOut(count, [lo, hi], fixed);
      spreads.push({ count, lo, hi, fixed, xs, lanes: items.lanesFor(xs, fixed) });
    }
  }
  const clutch = [0, 1, 2, 3, 4, 7].map((n) => ({ n, spots: items.clutchSpots(nest, n) }));
  write('items', { areas, spreads, ties, clutch });
}

// ---- the hatchery ----
//
// Random walks through the actions from awkward starting saves, recording the game after
// every step and everything derived from it.
const canonical = (raw) => {
  const g = game.normalizeGame(raw);
  const entry = (e) => ({ id: e.id, species: nullish(e.species), progress: e.progress });
  const icon = g.icon && typeof g.icon === 'object' && typeof g.icon.species === 'string' && pixels.STAGES.includes(g.icon.stage)
    ? { species: g.icon.species, stage: g.icon.stage } : null;
  return {
    baseline: Number.isFinite(g.baseline) ? g.baseline : null,
    spent: g.spent,
    eggs: g.eggs.map(entry),
    creatures: g.creatures.map(entry),
    activeId: typeof g.activeId === 'string' && g.activeId ? g.activeId : null,
    icon,
    owned: g.owned,
    room: Object.fromEntries(Object.entries(g.room).filter(([, v]) => typeof v === 'string')),
    activeFrom: Number.isFinite(g.activeFrom) ? g.activeFrom : null,
  };
};
const derived = (g, total) => ({
  stars: game.stars(g, total),
  collection: game.collection(g).map((r) => ({ id: r.id, species: nullish(r.species), progress: r.progress, isCreature: r.kind === 'creature', stage: r.stage, tier: r.tier })),
  album: game.album(g),
  known: [...game.knownSpecies(g)].sort(),
  residents: game.residents(g),
  room: game.roomOf(g),
  face: game.iconFor(g),
  eggsLeft: game.eggsLeft(g),
  eggsWaiting: game.eggsWaiting(g),
  eggBlock: game.eggBlock(g),
  active: game.activeEntry(g) ? game.activeEntry(g).id : null,
  next: game.activeEntry(g) ? game.nextStage(game.progressOf(game.activeEntry(g)), game.tierOf(game.activeEntry(g).species)) : null,
});
const starts = [
  () => ({ ...game.emptyGame(), baseline: 0 }),
  () => game.emptyGame(),
  () => ({ baseline: 0, spent: 0, eggs: [], creatures: [] }), // written before the room existed
  () => ({ baseline: 3, spent: 'abc', eggs: 'not a list', creatures: null, owned: ['cushion', 7, null, 'from-a-later-version'], room: ['nope'] }),
  () => ({ baseline: 0, spent: 0, eggs: [{ id: 'e1', species: 'fox' }], creatures: [{ id: 'c1', species: 'cat', progress: 1 }], activeId: 'e1', activeFrom: 2 }),
  () => ({ baseline: 1, spent: 1, eggs: [{ id: 'e1', species: 'frog', progress: 0 }], creatures: [], activeId: 'e1', activeFrom: 0, icon: { species: 'inky', stage: 'adult' } }),
  () => ({ baseline: null, spent: 0, eggs: [{ id: 'e9', species: null, progress: 'x' }], room: { wallpaper: 'gone', nest: 'cushion' }, owned: [] }),
  // Owned, but claimed for a slot it does not fit: owning it is not enough.
  () => ({ baseline: 0, spent: 3, owned: ['cushion'], room: { nest: 'cushion', carpet: 'cushion' } }),
];
{
  const walks = [];
  const itemIds = [...items.ITEMS.map((it) => it.id), 'no-such-thing'];
  for (let w = 0; w < 150; w += 1) {
    const raw = starts[w % starts.length]();
    let g = game.normalizeGame(raw);
    let total = int(0, 6);
    const steps = [];
    for (let s = 0; s < 16; s += 1) {
      total += int(0, 3);
      const ids = [...g.eggs, ...g.creatures].map((x) => x.id);
      const options = [
        () => ['buyEgg', { total, id: newId() }],
        () => ['openEgg', { id: ids.length ? pick(ids) : 'none', pick: int(-50, 50) }],
        () => ['selectPet', { id: ids.length ? pick([...ids, 'none']) : 'none' }],
        () => ['feed', { total }],
        () => ['feed', { total, id: ids.length ? pick(ids) : 'none' }],
        () => ['buyItem', { total, item: pick(itemIds) }],
        () => ['equip', { item: pick(itemIds) }],
        () => ['pinIcon', { species: pick(pixels.SPECIES_IDS), stage: pick(pixels.STAGES) }],
        () => ['clearIcon', {}],
        () => ['migrate', { total }],
      ];
      const [action, args] = pick(options)();
      let next;
      switch (action) {
        case 'buyEgg': next = game.buyEgg(g, args.total, args.id); break;
        case 'openEgg': next = game.openEgg(g, args.id, args.pick); break;
        case 'selectPet': next = game.selectPet(g, args.id); break;
        case 'feed': next = game.feed(g, args.total, args.id); break;
        case 'buyItem': next = game.buyItem(g, args.total, args.item); break;
        case 'equip': next = game.equip(g, args.item); break;
        case 'pinIcon': next = game.pinIcon(g, args.species, args.stage); break;
        case 'clearIcon': next = game.clearIcon(g); break;
        case 'migrate': next = game.migrate(g, args.total); break;
        default: throw new Error(action);
      }
      steps.push({ action, args, total, result: next ? canonical(next) : null, after: derived(next || g, total) });
      if (next) g = game.normalizeGame(next);
    }
    walks.push({ start: raw, normalized: canonical(raw), steps });
  }
  write('game', walks);
}

// ---- the art ----
write('sprites', pixels.SPECIES_IDS.flatMap((species) => pixels.STAGES.map((stage) => {
  const s = pixels.SPRITES[species][stage];
  return { species, stage, box: pixels.contentBox(s.rows, s.w, s.h), head: pixels.headAnchor(s) };
})));

// ---- stars: the daily quest, the bonus, and the old daily limit ----
// Day logs whose ticks carry the day they were made on — or none, for ticks saved before
// the limit — over games from before the quest (with the old limit's debts) and after it
// (with rewards and bonuses collected), and what the rules make of them.
{
  const addDaysTo = (ds, n) => dates.toDateStr(dates.addDays(dates.fromDateStr(ds), n));
  const cases = [];
  for (let c = 0; c < 240; c += 1) {
    const today = addDaysTo('2026-12-10', int(-20, 20));
    const days = {};
    const taskDays = int(0, 6);
    for (let d = 0; d < taskDays; d += 1) {
      const ds = addDaysTo(today, int(-12, 2));
      const day = days[ds] || { oneOff: [], completed: {}, removedRecurring: [] };
      const n = int(0, 9);
      for (let i = 0; i < n; i += 1) {
        const id = `t${d}-${i}`;
        day.completed[id] = chance(0.85);
        if (!chance(0.3)) {
          day.tickedOn = day.tickedOn || {};
          day.tickedOn[id] = chance(0.5) ? today : addDaysTo(today, int(-6, 1));
        }
      }
      days[ds] = day;
    }
    const sorted = Object.fromEntries(Object.keys(days).sort().map((k) => [k, days[k]]));
    const g = { ...game.emptyGame(), baseline: chance(0.1) ? null : int(0, 6), spent: int(0, 25) };
    if (chance(0.4)) {
      g.debts = {};
      for (let k = int(1, 3); k > 0; k -= 1) g.debts[addDaysTo(today, int(-6, 3))] = int(1, 9);
      g.forgiven = int(0, 12);
    }
    if (chance(0.7)) {
      g.questFrom = addDaysTo(today, -int(0, 5));
      if (chance(0.7)) {
        g.claims = {};
        for (let k = int(1, 3); k > 0; k -= 1) g.claims[addDaysTo(today, -int(0, 5))] = some(game.QUEST.map((m) => m.at), 0.5);
      }
      if (chance(0.5)) g.bonus = Array.from({ length: int(1, 3) }, () => addDaysTo(today, -int(0, 4)));
    }
    const ng = game.normalizeGame(g);
    const total = game.countedTicks(sorted, ng, today);
    const settled = game.settleDebt(ng, total);
    const limits = {};
    for (let k = -7; k <= 4; k += 1) limits[addDaysTo(today, k)] = game.dailyLimit(ng, addDaysTo(today, k));
    const pending = game.pendingRewards(sorted, ng, today);
    const started = game.startQuest(ng, sorted, today);
    const quests = {};
    for (const k of [0, -1, -3]) quests[addDaysTo(today, k)] = game.questDay(sorted, ng, addDaysTo(today, k));
    // Every claim worth trying: each reward waiting, and each milestone on a few days.
    const tries = [];
    for (const k of [0, -1, -6, 1]) for (const m of game.QUEST) tries.push({ date: addDaysTo(today, k), at: m.at });
    cases.push({
      today,
      days: sorted,
      game: g,
      counts: game.tickCounts(sorted),
      total,
      limits,
      stars: game.stars(ng, total),
      settled: settled ? { forgiven: settled.forgiven } : null,
      quests,
      pending,
      claims: tries.map((t) => {
        const next = game.claimReward(ng, sorted, today, t.date, t.at);
        return { ...t, claims: next ? next.claims : null };
      }),
      started: started ? { questFrom: started.questFrom, baseline: started.baseline } : null,
      bonus: [false, true].map((allDone) => {
        const next = game.claimBonus(ng, today, allDone);
        return { allDone, state: game.bonusState(ng, today, allDone), bonus: next ? next.bonus : null };
      }),
      questStars: game.questStars(ng),
    });
  }
  write('stars', cases);
}

// ---- rarity ----
// Tier maps of every shape — including none, and nonsense — over games with pets at every
// stage, repeats and all, and what the rules make of them: what is unlocked, what an egg
// could hold, what the store says, what each roll opens, and stages by tier. Last, like
// the stars, so the sections above are unchanged by adding it.
{
  const tierNames = [...game.TIERS, 'mythic'];
  const cases = [];
  const ids = pixels.SPECIES_IDS;
  for (let c = 0; c < 300; c += 1) {
    const tiers = {};
    for (const s of ids) if (!chance(0.15)) tiers[s] = c % 5 === 0 ? 'common' : pick(tierNames);
    const entry = (species) => ({ id: newId(), species, progress: int(0, 8) });
    const g = {
      ...game.emptyGame(), baseline: 0,
      creatures: Array.from({ length: int(0, 4) }, () => ({ ...entry(pick(ids)), progress: chance(0.5) ? int(1, 8) : 1 })),
      eggs: Array.from({ length: int(0, 3) }, () => entry(chance(0.5) ? null : pick(ids))),
    };
    g.eggs.forEach((e) => { if (!e.species) e.progress = 0; });
    const unopened = g.eggs.filter((e) => !e.species).map((e) => e.id);
    const picks = [0, 1, 5, 6, 9, 11, 12, 14, 15, 17, -3, int(-1000, 1000)];
    cases.push({
      tiers,
      game: canonical(g),
      tierOf: Object.fromEntries([...ids, 'nobody'].map((s) => [s, game.tierOf(s, tiers)])),
      unlocks: game.unlocks(g, tiers),
      pool: game.eggPool(g, tiers),
      waiting: game.eggsWaiting(g, tiers),
      block: game.eggBlock(g, tiers),
      buys: game.buyEgg(g, 100, 'new', tiers) !== null,
      opens: unopened.map((id) => ({ id, species: picks.map((p) => game.openEgg(g, id, p, tiers).eggs.find((e) => e.id === id).species) })),
      picks,
      collection: game.collection(g, tiers).map((r) => ({ id: r.id, tier: r.tier, stage: r.stage })),
      fed: [...g.eggs, ...g.creatures].map((x) => {
        const next = game.feed(g, 100, x.id, tiers);
        return next ? canonical(next) : null;
      }),
    });
  }
  const stages = game.TIERS.map((tier) => ({
    tier,
    steps: game.TIER_STEPS[tier],
    at: Array.from({ length: 40 }, (_, p) => ({ stage: game.stageOf(p, tier), grown: game.isFullyGrown(p, tier), next: game.nextStage(p, tier) })),
  }));
  write('rarity', { cases, stages, weights: game.TIER_WEIGHT, rareAfterAdults: game.RARE_AFTER_ADULTS });
}

// ---- hidden achievements ----
// Logs with streaks and gaps, every-day and other repeating tasks, project goals achieved and
// not, over games with eggs and gifts — and `from` maps naming which pets the achievements
// bring. Last, so every section above is unchanged by adding it.
{
  const addDaysTo = (ds, n) => dates.toDateStr(dates.addDays(dates.fromDateStr(ds), n));
  const goalIds = ['p1', 'p2', 'o1'];
  const cases = [];
  for (let c = 0; c < 200; c += 1) {
    const today = addDaysTo('2026-12-10', int(-10, 10));
    const goals = [
      { id: 'p1', name: 'Move house', kind: 'project', achievedDate: chance(0.6) ? addDaysTo(today, -int(0, 20)) : null },
      { id: 'p2', name: 'Paint', kind: 'project', achievedDate: chance(0.3) ? addDaysTo(today, -int(0, 20)) : null },
      { id: 'o1', name: 'Home', kind: 'ongoing', achievedDate: null },
    ];
    const recurring = Array.from({ length: int(0, 3) }, (_, i) => {
      const r = { id: `r${i}`, name: `Repeat ${i}`, goalId: chance(0.5) ? pick(goalIds) : null, createdDate: addDaysTo(today, -int(5, 70)) };
      const shape = int(0, 4);
      if (shape === 0) r.days = [0, 1, 2, 3, 4, 5, 6];
      else if (shape === 1) r.days = [];
      else if (shape === 2) r.days = [1, 2, 3, 4, 5];
      else if (shape === 3) { r.freq = 'monthly'; r.monthDays = [1]; }
      if (chance(0.25)) r.endDate = addDaysTo(today, -int(0, 30));
      return r;
    });
    const days = {};
    // Some logs keep every repeat ticked, so the long runs reach DAILY_RUN.
    const steady = chance(0.35);
    // Runs of days with ticks, some long, with gaps between.
    let at = addDaysTo(today, -int(0, 3));
    for (let k = int(0, 4); k > 0; k -= 1) {
      const len = chance(0.4) ? int(20, 40) : int(1, 12);
      for (let d = 0; d < len; d += 1) {
        const ds = addDaysTo(at, -d);
        const day = days[ds] || { oneOff: [], completed: {}, removedRecurring: [] };
        recurring.forEach((r) => { if (steady || chance(0.9)) day.completed[r.id] = steady || chance(0.97); });
        for (let i = int(0, 2); i > 0; i -= 1) {
          const id = newId();
          day.oneOff.push({ id, name: 'Step', goalId: chance(0.6) ? pick(goalIds) : null });
          day.completed[id] = chance(0.85);
        }
        if (!Object.values(day.completed).some(Boolean)) day.completed.x = true;
        days[ds] = day;
      }
      at = addDaysTo(at, -(len + int(1, 6)));
    }
    const sorted = Object.fromEntries(Object.keys(days).sort().map((k) => [k, days[k]]));
    const from = {};
    const ids = game.ACHIEVEMENTS.map((a) => a.id);
    some(pixels.SPECIES_IDS, 0.5).forEach((s) => { const id = pick(ids); if (!Object.values(from).includes(id)) from[s] = id; });
    const entry = (species) => ({ id: newId(), species, progress: int(0, 5) });
    const g = game.normalizeGame({
      ...game.emptyGame(), baseline: 0,
      eggs: Array.from({ length: int(0, 3) }, () => entry(chance(0.5) ? null : pick(pixels.SPECIES_IDS))),
      creatures: Array.from({ length: int(0, 2) }, () => entry(pick(pixels.SPECIES_IDS))),
      gifts: chance(0.4) ? some([...ids, 'from-later'], 0.4) : undefined,
    });
    g.eggs.forEach((e) => { if (!e.species) e.progress = 0; });
    const facts = game.achievementFacts({ days: sorted, recurring, goals, today });
    cases.push({
      today, days: sorted, recurring, goals, from,
      game: canonical(g),
      gifts: g.gifts || [],
      facts,
      earned: game.earnedAchievements(facts),
      waiting: game.giftsWaiting(g, facts, from),
      accepted: ids.map((id) => {
        const next = game.acceptGift(g, id, 'gift', facts, from);
        return next ? { id, eggs: canonical(next).eggs, gifts: next.gifts } : { id, eggs: null, gifts: null };
      }),
      undiscovered: game.undiscovered(g, from),
      store: game.storePets(from),
      pool: game.eggPool(g, undefined, from),
      block: game.eggBlock(g, undefined, from),
    });
  }
  write('gifts', { cases, achievements: game.ACHIEVEMENTS });
}
