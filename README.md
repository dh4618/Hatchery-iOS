# Hatchery for iOS

Hatchery is a daily task app where the day's work turns into stars, stars into eggs, and
eggs into pets. This is the real thing: a native SwiftUI app. It started as a web
prototype ([dh4618/MyLedger](https://github.com/dh4618/MyLedger)), whose rules were ported
here and checked against it case by case — from here on, this repository is the source of
truth.

| Milestone | What | State |
|---|---|---|
| 1 | The rules, as a Swift package with tests | **done** — `HatcheryCore/` |
| 2 | Storage — SwiftData, synced through your iCloud — and importing a web backup | next |
| 3 | The Day tab and the task form | |
| 4 | Goals, Settings and Progress | |
| 5 | The pet room, the hatchery and the store | |
| 6 | Themes, Chinese, the icon, privacy, submission | |

## Layout

```
HatcheryCore/     the rules, as a Swift package — no UI
scripts/          how the sprite data and the parity fixtures were made from the prototype
```

The app itself joins these as its own Xcode project from milestone 2.

## `HatcheryCore`

Everything the app decides, with no UI: when a repeating task falls, where a
keep-until-complete task lives, how the day page sorts and counts, the report and the
streak, the hatchery's economy, the room's catalogue and where pets stand, and the pixel
art as data. A package of its own so it builds and tests anywhere Swift runs — on your
Mac, in CI, and on Linux — without the app.

| File | Ported from the prototype's |
|---|---|
| `Dates.swift` | `src/dates.js` — date keys and civil-calendar arithmetic |
| `Seeds.swift` | `src/seeds.js` — per-pet random numbers, bit for bit |
| `Schedule.swift` | `src/schedule.js` — when a repeating task falls |
| `TaskLog.swift` | `src/tasks.js` — what falls on a day, carried tasks, a goal's history |
| `Streak.swift` | `src/streak.js` |
| `Goals.swift` | `src/goals.js` — colour slots, kinds, achieving |
| `DayView.swift` | `src/dayView.js` — the day page's sections and counts |
| `Report.swift` | `src/report.js` — the Progress tab |
| `Items.swift` | `src/items.js` — the room's catalogue and placement |
| `Game.swift` | `src/game.js` — eggs, feeding, the album, the room |
| `Sprites.swift`, `Sprites+Data.swift` | `src/pixels.js` — the art (the data file is generated) |
| `Records.swift`, `Lenient.swift` | the stored shapes, read as forgivingly as the prototype read them |

### Running the tests

Open `HatcheryCore/Package.swift` in Xcode and press ⌘U, or:

```bash
cd HatcheryCore
swift test
```

Nothing else is needed: the fixtures are committed.

### How the port is checked

Two kinds of test, for two different questions.

**Does it give the prototype's answers?** `scripts/make-fixtures.mjs` ran the prototype's own
rules over thousands of generated cases — random task logs, repeat schedules, a hundred
and fifty random walks through every hatchery action from awkward saves — and writes what
they returned to `HatcheryCore/Tests/HatcheryCoreTests/Fixtures/`. `ParityTests.swift`
runs each case through the port and requires the same result.

The fixtures were checked by breaking the port on purpose — the seed mix, planning ahead,
the month-end clamp, the report's order, the others filter, the streak's open today, the
spread's tie-break, reading a save, a slot holding an item from another slot — and each
break fails a test. The last two needed cases the random ones never produced, which are
now in the generator.

**Does it do what it is for?** `GameTests.swift` and `TaskTests.swift` are the
prototype's hand-written suites, ported: the rules said on purpose, with the reasons.

### Where the fixtures came from

They are a snapshot of the prototype at MyLedger commit
[`0a6a7aa`](https://github.com/dh4618/MyLedger/commit/0a6a7aabb0fca45a440a79f9a4ef8ed18f854e46),
and the art in `Sprites+Data.swift` was generated from the same commit. Both generators
are seeded, so either can be run again against that commit and writes the same files:

```bash
# with MyLedger cloned beside this repo (or HATCHERY_WEB pointing at a clone)
git -C ../MyLedger checkout 0a6a7aa
node scripts/make-fixtures.mjs
```

They are not a live link. The app leads now: when it changes a rule on purpose — the
real egg price, say — the parity cases that rule decides fail, and that is when to update
them, on purpose too. `Sprites+Data.swift` is now where the drawings live; don't
regenerate it over changes made there.

### Where it differs from the prototype, on purpose

- **Days are walked in date order.** The prototype walks them in the order they were first
  written to its JSON. That only shows in how ties come out — two tasks carried onto the
  same day from different days — and date order is the one a person expects.
- **Unknown fields are not kept.** A backup's fields the app does not know are dropped on
  reading, where the prototype carried them along. Fields of the wrong type are read as
  absent, as the prototype's rules treat them, rather than failing the import.
- **Names sort by the device's collation** (`localizedCompare`), which is what the
  prototype's `localeCompare` does in a browser.

### Testing values

Carried over from the prototype, and to be set together before release: `Game.eggPrice`
(1, real 10), `Game.stageSteps` (`[1, 1, 1]`, real `[5, 10, 15]`) and the cushion's price
(3). Setting them is the first deliberate change that will fail parity cases.
