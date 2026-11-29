# Hatchery for iOS

Hatchery is a daily task app where the day's work turns into stars, stars into eggs, and
eggs into pets. This is the real thing: a native SwiftUI app. It started as a web
prototype ([dh4618/MyLedger](https://github.com/dh4618/MyLedger)), whose rules were ported
here and checked against it case by case — from here on, this repository is the source of
truth.

| Milestone | What | State |
|---|---|---|
| 1 | The rules, as a Swift package with tests | **done** — `HatcheryCore/` |
| 2 | The app project, and storage — SwiftData, ready to sync through your iCloud | **done** — `HatcheryStore/`, `Hatchery/` |
| 3 | The Day tab and the task form | next |
| 4 | Goals, Settings and Progress | |
| 5 | The pet room, the hatchery and the store | |
| 6 | Themes, Chinese, the icon, privacy, submission | |

## Layout

```
Hatchery.xcodeproj   the app — open this in Xcode
Hatchery/            the app's own code: its screens
HatcheryStore/       where the app keeps things: SwiftData records, ready for iCloud
HatcheryCore/        the rules, as a Swift package — no UI, no storage
scripts/             how the sprite data and the parity fixtures were made from the prototype
```

Each layer only knows the one below it. The rules decide, the store saves, the screens show
— so the rules are tested without a phone, and the screens never decide anything.

## Running the app

1. Open `Hatchery.xcodeproj` in Xcode.
2. Select the **Hatchery** target → **Signing & Capabilities**, and choose your **Team**
   (your Apple ID works; the bundle identifier is `io.github.dh4618.hatchery`).
3. Pick a simulator or your iPhone at the top, and press ⌘R.

With a free Apple ID the app runs on your own phone for seven days at a time before it
needs reinstalling from Xcode. The paid Apple Developer Program lifts that, and is what
TestFlight, the App Store and iCloud sync need.

Until milestone 3 the app is one plain screen — today's tasks, a box to add one, ticks, and
counts of what is saved — there to show the storage working, not to look like anything.

## Storage: `HatcheryStore`

SwiftData, through one door: `Ledger` saves and fetches, and `Snapshot` (in the core) turns
what is saved back into goals, days and the hatchery. The screens read a snapshot and change
things through the ledger; SwiftData's queries rebuild the snapshot whenever anything is
saved, here or on another device.

The records are small and many — a goal, a task, a tick — because that is what syncs well:
two devices changing different things never touch the same record. iCloud has no unique
keys, so a record identified by what it is about — the tick for one task on one day, the one
hatchery — can exist twice when two devices each create it before they sync. Every device
resolves those the same way, by rules in `Snapshot.swift` that are tested in the core: the
latest word on a tick wins, and two hatcheries merge so that nothing anyone raised, bought or
earned is lost. The next change to such a record folds the copies back into one.

Two rules for changing the records once the app syncs, because iCloud keeps every field it
has ever seen: a change is always an addition — a new property with a default — never a
rename or a removal; and every property has a default, nothing is unique, and there are no
required relationships.

## Turning on iCloud sync

The store syncs through the person's own iCloud as soon as the app has the capability —
`HatcheryStore.container()` asks SwiftData for `.automatic`, which picks it up — and keeps
everything on the device until then. It needs the paid developer membership. In Xcode, on
the **Hatchery** target's **Signing & Capabilities**:

1. **+ Capability → iCloud**, tick **CloudKit**, and add the container
   `iCloud.io.github.dh4618.hatchery`.
2. **+ Capability → Background Modes**, tick **Remote notifications** — how a change on one
   device reaches the others promptly.

Then run it on two devices signed in to the same iCloud account. Before the first App Store
release, the CloudKit schema has to be deployed from the development environment to
production in the CloudKit Console; the app's records appear there once it has run.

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

Open `HatcheryCore/Package.swift` (or `HatcheryStore/Package.swift`) in Xcode and press
⌘U, or:

```bash
cd HatcheryCore && swift test    # anywhere Swift runs
cd HatcheryStore && swift test   # on a Mac: SwiftData is Apple's
```

Nothing else is needed: the fixtures are committed. CI runs both, and builds the app.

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
- **Names sort by the device's collation** (`localizedCompare`), which is what the
  prototype's `localeCompare` does in a browser.

### Testing values

Carried over from the prototype, and to be set together before release: `Game.eggPrice`
(1, real 10), `Game.stageSteps` (`[1, 1, 1]`, real `[5, 10, 15]`) and the cushion's price
(3). Setting them is the first deliberate change that will fail parity cases.
