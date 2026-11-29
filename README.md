# Hatchery for iOS

Hatchery is a daily task app where the day's work turns into stars, stars into eggs, and
eggs into pets. This is the real thing: a native SwiftUI app. It started as a web
prototype ([dh4618/MyLedger](https://github.com/dh4618/MyLedger)), whose rules were ported
here and checked against it case by case — from here on, this repository is the source of
truth.

| Milestone | What | State |
|---|---|---|
| 1 | The rules, as a Swift package with tests | **done** — `HatcheryCore/` |
| 2 | The app project, and storage — SwiftData, ready to sync through your iCloud | **done** — `HatcheryStore/` |
| 3 | Every screen of the prototype: the day, the task form, goals, Settings, Progress, the store, the pet room, themes and Chinese | **done** — `Hatchery/` |
| 4 | Developer account: signing, iCloud on, TestFlight | next |
| 5 | Release: real prices, privacy details, App Store listing, submission | |

## What's in the app

The prototype's every screen, natively:

- **Day** — goal filters with their counts, the date (tap it for a month calendar), the week
  strip with a progress ring per day, the day's progress and streak, and the tasks in
  sections: timed first, then a group per goal, then the rest. Each task has a menu: edit,
  and skip today or stop repeating for a repeat, or delete. The + adds a task.
- **The task form** — once or repeating; weekly on chosen days or monthly on chosen dates
  (the 31st means month end); start and end dates; a time; a goal; keep until complete;
  quick add from a goal's presets, or save one as a preset.
- **Settings** (the gear) — goals: add, rename, recolour, pick an icon, delete, and the
  achieved ones folded away; a goal's page with its kind, its repeats, its presets with
  one-tap *add to today*, and its whole history. Then language, the four colour themes,
  and backup: export as text or a file, restore from either.
- **Progress** — the streak, then a week or a month per goal: repeats scored against
  their schedule with a dot per due day, on-demand tasks counted.
- **Store** — your stars, the mystery egg, and furniture.
- **Pet** — the room with everyone you have opened in it, eggs in the nest and creatures
  wandering, blinking and bobbing; tap one to pet it. Below it: feeding the one on show,
  the collection, and the album, where you pin a picture as the app's face. A ta-da when
  something grows.

Ticking a task flies a star to the counter in the header. Both languages and all four
themes are the prototype's, word for word and colour for colour.

<table>
  <tr>
    <td><img src="docs/screenshots/day.png" width="200" alt="The Day tab"></td>
    <td><img src="docs/screenshots/pet.png" width="200" alt="The Pet tab"></td>
    <td><img src="docs/screenshots/progress.png" width="200" alt="The Progress tab"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/day-dracula.png" width="200" alt="The Day tab in Dracula"></td>
    <td><img src="docs/screenshots/settings.png" width="200" alt="Settings"></td>
    <td><img src="docs/screenshots/day-zh.png" width="200" alt="The Day tab in Chinese"></td>
  </tr>
</table>

The pictures are the app running on its demo week in CI; the rest are in
[`docs/screenshots/`](docs/screenshots).

## Layout

```
Hatchery.xcodeproj   the app — open this in Xcode
Hatchery/            the app's own code
  Model/             AppModel (every change a person can make), World (what the screens show), Demo
  Views/             the screens: Day, Pet, Store, Progress, Settings, the task form
  Support/           themes, the two languages and their strings, pixel art, goal icons
HatcheryStore/       where the app keeps things: SwiftData records, ready for iCloud
HatcheryCore/        the rules, as a Swift package — no UI, no storage
scripts/             how the strings, sprites and parity fixtures were made from the prototype,
                     and the screenshot script CI runs
```

Each layer only knows the one below it. The rules decide, the store saves, the screens show
— so the rules are tested without a phone, and the screens never decide anything.

The screens read a `World`: everything saved, rebuilt by SwiftData's queries whenever a
record changes, here or on another device. They change things only through `AppModel`,
which reads what is saved at that moment, asks the core what the change means, and has the
ledger save it.

## Running the app

1. Open `Hatchery.xcodeproj` in Xcode.
2. Select the **Hatchery** target → **Signing & Capabilities**, and choose your **Team**
   (your Apple ID works; the bundle identifier is `io.github.dh4618.hatchery`).
3. Pick a simulator or your iPhone at the top, and press ⌘R.

With a free Apple ID the app runs on your own phone for seven days at a time before it
needs reinstalling from Xcode. The paid Apple Developer Program lifts that, and is what
TestFlight, the App Store and iCloud sync need.

### Trying it with made-up data

A debug build launched with `-demo 1` opens on a made-up week, held in memory so it never
touches what you have saved: three goals, repeats, a streak, three creatures, an egg in
the nest. In Xcode: **Product → Scheme → Edit Scheme… → Run → Arguments**, and add `-demo 1`.
Other arguments open it on a particular screen — `-tab pet`, `-theme dracula`,
`-language zh-CN`, `-settings 1`, `-goal g-fitness`, `-form add` — see `Hatchery/Model/Demo.swift`.

### Screenshots

CI runs the app on the demo week in a simulator and photographs every tab, Settings, a
goal's page and the task form, in all four themes and in Chinese. They are kept with each
run, as the **screenshots** artifact on the run's page. To refresh the ones in
`docs/screenshots/`, run **Build and test** by hand from the Actions tab with *commit the
screenshots* ticked: it commits them, made smaller, to the branch it ran on.
`scripts/screenshots.sh` does the same on a Mac.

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
| `TaskForm.swift` | `src/TaskForm.jsx` and `saveTask` — what the form starts with and what saving it means |
| `Summaries.swift` | `summarizeRepeat` — "Weekdays", "Monthly · 1st, month end" |
| `Backup.swift` | the backup file, read forgivingly |
| `Snapshot.swift` | new: the saved records assembled, and copies from two devices resolved |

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

In the app:

- **No accounts.** The prototype signed in to a server; the app keeps everything on the
  phone and in your own iCloud, so there is no sign-in, password or sign-out.
- **Backup is a file as well as text**, shared and opened through the system's sheets.
- **System type.** The prototype's web fonts (Fraunces, Inter, IBM Plex Mono) become the
  system's serif, sans and monospaced faces; Swiss still swaps the serif for a bold sans.
- **Native controls** for the task menu, the date and time pickers and the sheets.
- **Whole-number pixel scales** everywhere: the pet being fed is 96 points (the prototype's
  104 is 4⅓ times the art), the collection 72 and the album 48.
- **Midnight moves you on.** If you were looking at today when the date changes, you are
  looking at the new today.

In the rules:

- **Days are walked in date order.** The prototype walks them in the order they were first
  written to its JSON. That only shows in how ties come out — two tasks carried onto the
  same day from different days — and date order is the one a person expects.
- **Names sort by the device's collation** (`localizedCompare`), which is what the
  prototype's `localeCompare` does in a browser.

### Testing values

Carried over from the prototype, and to be set together before release: `Game.eggPrice`
(1, real 10), `Game.stageSteps` (`[1, 1, 1]`, real `[5, 10, 15]`) and the cushion's price
(3). Setting them is the first deliberate change that will fail parity cases.
