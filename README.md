# Hatchery for iOS

Hatchery is a daily task app where the day's work turns into stars, stars into eggs, and
eggs into pets. This is the real thing: a native SwiftUI app. It started as a web
prototype ([dh4618/MyLedger](https://github.com/dh4618/MyLedger)), whose rules were ported
here and checked against it case by case — from here on, this repository is the source of
truth.

| Milestone | What | State |
|---|---|---|
| 1 | The rules, as a Swift package with tests | **done** — `HatcheryCore/` |
| 2 | The app project, and storage on the phone — SwiftData | **done** — `HatcheryStore/` |
| 3 | Every screen of the prototype: the day, the task form, goals, Settings, Progress, the store, the pet room, themes and Chinese | **done** — `Hatchery/` |
| 4 | Accounts and sync: sign in with Apple, Google or email, everything the same on every device | **done** — set up as below |
| 5 | Developer account: signing, Sign in with Apple, TestFlight | **ready** — the steps are in *Putting it on your iPhone* |
| 6 | Release: real prices, privacy details, App Store listing, submission | privacy policy written — [`docs/privacy.md`](docs/privacy.md) |
| 7 | Android: the same app in Kotlin and Jetpack Compose, on the same accounts | **done** — [dh4618/Hatchery-Android](https://github.com/dh4618/Hatchery-Android) |

## What's in the app

The prototype's every screen, natively:

- **Day** — goal filters with their counts, the date (tap it for a month calendar), the week
  strip with a progress ring per day, the day's progress, streak and stars, and the tasks in
  sections: timed first, then a group per goal, then the rest. Each task has a menu: edit,
  and skip today or stop repeating for a repeat, or delete. The + adds a task.
- **The task form** — its name, **When** (today, a day you pick, Repeat, or Someday) and its
  **Category**: one tree of categories with their missions under them, so a task goes in exactly
  one place, and a new category can be made right there. **Advanced settings** fold away the
  rest — time, start and end dates, deadline, carry over until done, save to Quick add — and
  their row says what is set. Quick add from a category's saved tasks.
- **A first launch** asks for a task and nothing else: the first task brings a blind box,
  as a gift, always with a Common egg in it; a card on Day points to the Pet tab to open it,
  then says to tick a task for a star, then points back, where one star hatches it. Category chips on Day appear once there are two categories;
  an empty Plans tab offers New mission and New category; Someday appears once it holds
  something; a new mission opens on its page, asking for its first task.
- **Plans** — Someday first, then each category as a card holding its missions, with what
  repeats in it and what is ready to add, and a *+ Mission* to start one in it; missions with
  no category after, on their own. The + makes a mission or a category. A category's page
  has its missions, its repeats, its presets with one-tap *add to today*, and its whole
  history; Edit changes its name, colour and icon, or deletes it. A category is only ever a
  category: a mission sits under one, or under none. The task and mission forms can make a
  new category on the spot.
- **Settings** (the gear) — language; **Preferences** — Light or Dark, or switch with the
  time of day (light 7:00–19:00); **Notifications** — the streak reminder; and the account:
  sign in with Apple, Google, or an email address and password to sync — or make an account with
  your email, or have a reset link emailed if you've forgotten the password — sign out, or
  delete the account. Last, **Your data** — backup: export as text or a file, restore from
  either.
- **Progress** — a pet in the middle of the week's seven days, each filling as that day is done
  (for a month, one ring), with how much you finished, your streak and stars, and a card for a
  mission done or a longest streak. Under it the week has the Day tab's circles, one per task per
  day: done, missed, still open today, or not due. The month says how much of each was done.
- **Store** — your stars, the egg blind box, rooms and furniture.
- **Pet** — the room with everyone you have opened in it, eggs in the nest and creatures
  wandering, blinking and bobbing; tap one to pet it. It stays put while the rest scrolls under it: feeding the one on show, and
  the collection. A ta-da when something grows.
- **Album** — a page of its own, from the collection's heading or the app's face at the top left:
  every pet met at each stage, the stages to come greyed out, and where a picture is chosen as
  the app's face.

Stars come from a **daily quest**: ticking 1, 3 and 5 tasks in a day pays 1, 2 and 2 stars,
each collected from a popup that stays until you tap Collect, and the stars fly to the counter
in the header. The ring round the counter's star is today's progress; tapping it opens the
quest. Finish every task on today's page — at least 3 of them — and a chest at the end of the
progress bar shakes: tap it for a bonus star, before midnight. Once collected it is kept, even
if more tasks are added to the day afterwards. A task counts on the day you tick it, collected
rewards are kept when tasks are unticked, and stars from before the quest are kept. The rules
are in `Quest.swift` (and `DailyStars.swift` for the stars from before it), held to the web
app's by the parity cases. Settings → Language opens a page listing every language. Some pets come from **hidden achievements** instead of store eggs — a best streak of 5 and
10 days, a project of at least 5 tasks achieved, an every-day task done 30 days running — and
arrive as an egg of their own (or wait on the doorstep while the shelf is full). The collection
ends with every pet not yet met, greyed out, with a hint for those. The art says which pet comes
from which (see [art/README.md](art/README.md#pets-from-hidden-achievements)); the rules are in
`Achievements.swift`. Both languages are the prototype's, word for word.

**Two themes, Light and Dark**, where the prototype has four: Light grew from Swiss's whites
and Dark from Dracula's greys, and they share the app's rose accent (brighter in the dark), the
goal colours' order and serif headings, so they read as one app in two lights. A theme saved
before is carried over — Dracula as Dark, the rest as Light. With **switch with the time of
day** on, the theme is Light from 7:00 to 19:00 by the phone's clock and Dark otherwise,
turning over while the app is open.

**Pets can sleep** (Preferences, off until turned on): a pet sleeps through its sleeping
hours — a daytime pet 21:00–7:00, a nocturnal one (the art says which; Moonmoth) 9:00–17:00,
`Sleep` in HatcheryCore — showing its blink frame, breathing rather than walking, with the zzz
above its head (four 16×16 frames, half a second each); a tap does nothing. Eggs never sleep.

**The streak reminder** (Notifications, off until turned on, which asks the phone's
permission) goes off at 3pm when a streak would end at midnight because nothing is ticked yet
today; no streak, no reminder. The phone can't decide that at 3pm itself, so the app works out
the next one whenever the log changes — `Reminders.nextStreak` in HatcheryCore — and leaves
just that one waiting: today's at 3pm, or, once today is ticked, tomorrow's.

Every pet is **Common, Rare or Legendary**, shown as one to three sparkles in the
collection, the album, the feeding card and on hatch. The tier is set beside the drawings
(see [art/README.md](art/README.md#rarity)); Cloudlet is Rare and the rest Common for now. Ember
and Moonmoth come from hidden achievements instead of the store, and Fox, Frog and Tabby Cat are
archived: found no more, though one already had stays. Rarer pets are
earned: an egg only ever holds a pet you don't have yet, Rare pets join the draw once two
pets are adults and Legendary ones once a Rare pet is, and within that each pet is weighted
6 / 3 / 1 on its own. So the store sells an egg only while there is a new pet for it, and
otherwise says what to do to find more. The rules are in `Rarity.swift`, held to the web's by
the parity cases.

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
  Model/             AppModel (every change a person can make), World (what the screens show),
                     the store the app model writes to, Demo
  Sync/              accounts (Firebase Auth: Apple, Google, email) and the account's store (Firestore)
  Views/             the screens: Day, Pet, Store, Progress, Settings, the task form
  Support/           themes, the two languages and their strings, pixel art, goal icons
Config/              what comes from your Firebase project: Google sign-in's callback URL
HatcheryStore/       the store on the phone: SwiftData records
HatcheryCore/        the rules, as a Swift package — no UI, no storage
firestore.rules      who may read and write what in the cloud
docs/                the account's data format, the screenshots, and the pages GitHub Pages
                     publishes: the privacy policy and the support page
art/                 every drawing — the creatures, the room, the heart — see art/README.md
scripts/             make-sprites.py, which turns art/ into what the apps draw; how the strings
                     and parity fixtures were made from the prototype; the screenshot script CI runs
```

Each layer only knows the one below it. The rules decide, the store saves, the screens show
— so the rules are tested without a phone, and the screens never decide anything.

The screens read a `World`: everything saved, rebuilt whenever the store says something
changed, here or on another device. They change things only through `AppModel`, which
reads what is saved at that moment, asks the core what the change means, and has the store
save it.

## Running the app

1. Open `Hatchery.xcodeproj` in Xcode 26.2 or later (Firebase needs it). The first open
   fetches the Firebase and Google Sign-In packages, which takes a minute.
2. Select the **Hatchery** target → **Signing & Capabilities**, and choose your **Team**
   (your Apple ID works; the bundle identifier is `io.github.dh4618.hatchery`).
3. Pick a simulator or your iPhone at the top, and press ⌘R.

With a free Apple ID the app runs on your own phone for seven days at a time before it
needs reinstalling from Xcode. The paid Apple Developer Program lifts that, and is what
TestFlight, the App Store and Sign in with Apple need. A free team can't sign the Sign in
with Apple capability: to try it on a free Apple ID, remove that capability on the
**Signing & Capabilities** tab, and don't commit the change.

### Putting it on your iPhone (TestFlight)

TestFlight puts the app on your phone the way the App Store would: it installs from the
TestFlight app, updates when you upload a new build, and needs no App Review for you and
up to 100 people on your own team. Each build lasts 90 days. The App Store release later
is made from the same uploads.

The project is ready for it. The Sign in with Apple capability is in
`Config/Hatchery.entitlements`, and the privacy manifest that App Store Connect asks every
upload for is `Hatchery/PrivacyInfo.xcprivacy`. Your Team is the one setting that isn't
in the repository; Xcode keeps it on your Mac.

1. **Join the Apple Developer Program** at [developer.apple.com/programs](https://developer.apple.com/programs/),
   with your Apple ID, as an individual. It is $99 a year, and approval takes from a few
   hours to a couple of days.
2. **Open the project on your Mac** as in *Running the app* above, with your
   `GoogleService-Info.plist` in `Hatchery/`. Without that file the app works but keeps
   everything on the phone.
3. **Signing.** On the **Hatchery** target's **Signing & Capabilities** tab, choose your
   paid team and leave **Automatically manage signing** on. Xcode registers the bundle
   identifier and Sign in with Apple with Apple for you.
4. **Try it on the phone.** Plug the iPhone in and turn on **Developer Mode** (on the
   phone: **Settings → Privacy & Security**). Pick the phone at the top of Xcode and press
   ⌘R.
5. **Make the app in App Store Connect.** At [appstoreconnect.apple.com](https://appstoreconnect.apple.com):
   **Apps → + → New App**. Choose iOS. Name it Hatchery; App Store names are unique, so
   if it's taken, try something like *Hatchery: Tasks & Pets*. The name on the home
   screen stays Hatchery either way. Choose the bundle identifier
   `io.github.dh4618.hatchery`. The SKU is only for you, e.g. `hatchery`.
6. **Upload a build.** In Xcode, set the destination at the top to **Any iOS Device
   (arm64)**, then choose **Product → Archive**. When the Organizer opens, choose
   **Distribute App → App Store Connect → Upload**. Each upload needs a higher **Build**
   number than the last: it is on the target's **General** tab, under Identity.
7. **Install it.** The build appears under the app's **TestFlight** tab in App Store
   Connect after 10–30 minutes of processing. Make an **Internal Testing** group and add
   yourself, with the Apple ID your iPhone uses. Then install **TestFlight** from the App
   Store on the phone and accept the invitation.

#### Sending it to TestFlight from GitHub

Once the app is in App Store Connect (step 5), GitHub can do step 6: the *TestFlight*
workflow builds `main`, signs it and uploads it, with the date as its build number. It runs
only when started by hand. Setting it up, once:

1. **A place for the keys.** In this repository on GitHub: **Settings → Environments → New
   environment**, named `testflight`. Under **Deployment branches and tags** choose
   **Selected branches and tags** and add `main`. The repository is public, and this is what
   keeps the keys from every other branch.
2. **An Apple key.** In App Store Connect: **Users and Access → Integrations → App Store
   Connect API → Team Keys → +**. Name it `GitHub`, with **Admin** access, which signing
   without a Mac of your own needs. Download the `.p8` file: Apple offers it once.
3. **Five secrets**, in the `testflight` environment under **Environment secrets**:

   | Name | What it is |
   |---|---|
   | `ASC_KEY_P8` | the whole text of the `.p8` file |
   | `ASC_KEY_ID` | the key's **Key ID**, in the list of keys |
   | `ASC_ISSUER_ID` | the **Issuer ID**, above the list of keys |
   | `APPLE_TEAM_ID` | the **Team ID**, at [developer.apple.com/account](https://developer.apple.com/account) under Membership details |
   | `GOOGLE_SERVICE_INFO` | the whole text of your `GoogleService-Info.plist` |

4. **Send one.** **Actions → TestFlight → Run workflow**, on `main`.

An Admin key can do nearly anything in your App Store Connect account. Keep the `.p8` file
somewhere safe or delete it, and if it is ever seen by someone else, **revoke** it on the page
it came from.

For Sign in with Apple to also be revoked when an account is deleted, set up its Services
ID and key as in step 5 of *Turning on accounts and sync*. Without them, signing in with
Apple still works.

Without your Firebase settings file the app runs exactly the same, keeping everything on
the phone, and Settings says syncing isn't set up — see *Turning on accounts and sync*.

### Trying it with made-up data

A debug build launched with `-demo 1` opens on a made-up week, held in memory so it never
touches what you have saved: three goals, repeats, a streak, three creatures, an egg in
the nest. In Xcode: **Product → Scheme → Edit Scheme… → Run → Arguments**, and add `-demo 1`.
Other arguments open it on a particular screen — `-tab pet`, `-theme dark`,
`-language zh-CN`, `-settings 1`, `-goal g-home`, `-form add`, `-fresh 1` — see `Hatchery/Model/Demo.swift`.

### Screenshots

Run by hand from the Actions tab, **Build and test** also runs the app on the demo week in
a simulator and photographs every tab, Settings, a goal's page and the task form, in both
themes and in Chinese. (Pull requests and pushes to main only build and test, which keeps
them quick: Macs are the scarce runners.) The pictures are kept with the run, as the
**screenshots** artifact on its page. To refresh the ones in `docs/screenshots/`, tick
*commit the screenshots* when you run it: it commits them, made smaller, to the branch it
ran on.
`scripts/screenshots.sh` does the same on a Mac.

## The art

Every drawing is in [`art/`](art): for each creature, a folder per stage with a PNG per
animation — `fox/adult/fox_adult_blink.png`, its frames side by side, 24×24 each — and the
room's pictures and the heart.
`scripts/make-sprites.py` turns them into what the apps draw: the creatures become data
(`Sprites+Creatures.swift` here and `CreatureArt.kt` in the Android app), and the pictures
are copied into the asset catalogue here and the drawables there. Run it with
`--android ../hatchery-android`; the web prototype is no longer updated. Draw, run the
script, commit both repositories — [`art/README.md`](art/README.md) has the rules and the steps, including
how to work from Aseprite and how to add an animation. CI fails if a drawing changed and the
script wasn't run.

## Storage and sync

Two stores behind one door (`RecordStore`, in `Hatchery/Model/Stores.swift`):

- **The phone**, while nobody is signed in: SwiftData, through `Ledger` in `HatcheryStore`.
  It never syncs by itself.
- **The account**, once someone is: Firestore, under `users/{their id}`, through
  `CloudStore` in `Hatchery/Sync/`. Firestore keeps a copy on the phone, so the app works
  offline and catches up when it is back online, and every device hears every change as it
  lands. It reads the whole account from the server only on a phone's first sync and once a
  week; otherwise it starts from that copy and asks only for what changed, so a long history
  costs no more to open than a new one (see [`docs/cloud-format.md`](docs/cloud-format.md)).

Signing in is never required. The first time a phone that has been used signs in, what it
holds joins the account — goals, tasks and ticks the account doesn't have are added, and
the two hatcheries are combined so that nothing anyone raised, bought or earned is lost —
and the phone's own store is cleared. Signing out leaves everything in the account; the
phone starts empty until someone signs in again. The joining rules are in the core
(`Records+Join.swift`) and tested there.

The records are small and many — a goal, a task, a tick — because that is what syncs well:
two devices changing different things never touch the same record. A tick or a skip is
filed under what it is about, so there is only ever one of each, and the latest word wins.
The hatchery is kept as one copy per device and the copies merged on reading
(`Game.merging`), so two phones feeding pets offline at once both keep what they did. The
document shapes are in the core too (`Documents.swift`): the records' own fields, in plain
JSON values, so the Android app can read and write the very same documents.
[`docs/cloud-format.md`](docs/cloud-format.md) sets them out for that.

Two rules for changing the records once people's data is in the cloud: a change is an
addition — a new field with a default — never a rename or a removal; and every field is
read forgivingly, since older copies of the app will keep writing the old shape for a
while.

## Turning on accounts and sync

Accounts are Firebase Auth, with Apple, Google, and an email address and password as the
ways in; the data is in Firestore.
Firebase is free at this size. The steps:

1. **Make the Firebase project.** At [console.firebase.google.com](https://console.firebase.google.com),
   create a project, then **Add app → iOS** with the bundle identifier
   `io.github.dh4618.hatchery`. Download the `GoogleService-Info.plist` it gives you and put
   it in the `Hatchery/` folder. It is in `.gitignore`: keep your own copy safe, since a
   fresh clone won't have it.
2. **Turn on sign-in.** **Authentication → Sign-in method**: enable **Apple**, **Google**
   and **Email/Password** — just *Email/Password*, not *Email link (passwordless sign-in)*,
   which the app doesn't use. Leave **Anonymous** off: the app never signs in anonymously,
   and with it on anyone could make throwaway accounts on your project. The emails Firebase
   sends — confirming a new address, resetting a password — are in **Authentication →
   Templates**, where you can set the sender's name and the language.
3. **Make the database.** **Firestore Database → Create database**, in production mode.
   Then **Rules**: paste in `firestore.rules` from this repository and publish. Without
   them a new database refuses everything.
4. **Google's callback URL.** `Config/Firebase.xcconfig` holds the `REVERSED_CLIENT_ID`
   from `GoogleService-Info.plist`, and already has the one for this app's Firebase project.
   With a project of your own, copy yours in. If it doesn't match the settings file, the app
   hides *Sign in with Google*.
5. **Sign in with Apple** (needs the paid developer account).
   - The capability is already on the app (`Config/Hatchery.entitlements`), and Xcode
     registers it when you choose your team.
   - In Apple's developer site, under **Certificates, Identifiers & Profiles**: make a
     **Services ID** with Sign in with Apple on, and give it the return URL
     `https://YOUR-PROJECT-ID.firebaseapp.com/__/auth/handler`. Then make a **Key** with
     Sign in with Apple on, and download its private key file — Apple lets you download it
     only once.
   - In Firebase's **Apple** sign-in method, fill in the Services ID, your Team ID, and the
     key's ID and private key.

   Signing in works with just the capability, but the key is what lets the app revoke its
   Sign in with Apple when an account is deleted, as the App Store requires: Firebase asks
   Apple with it. Without the key the account is still deleted, and the app tells the
   person to remove Hatchery from their Apple Account settings themselves. The same
   Services ID and key are what Sign in with Apple on Android needs.

Then sign in on two devices with the same Apple or Google account, or the same email.

Before release, the store listings need to say what is collected: the email address
Apple or Google shares, or that the person signs up with, and the tasks and pets themselves,
linked to the account and used only to run the app. Both stores also require a privacy
policy link: the policy is [`docs/privacy.md`](docs/privacy.md), one for both apps,
published with GitHub Pages at <https://dh4618.github.io/Hatchery-iOS/privacy/> (the
repository's **Settings → Pages**: from the `main` branch, the `/docs` folder). The page
above it, <https://dh4618.github.io/Hatchery-iOS/>, can be the App Store's support link.

Deleting the account, which both stores require, is in Settings; it removes everything in
the account and, for Apple, revokes the app's Sign in with Apple — or, when that can't be
done, says where the person can remove it themselves. Google Play also asks for a web page
that explains how to ask for deletion without the app: that is the policy's
[*Deleting your account*](https://dh4618.github.io/Hatchery-iOS/privacy/#delete-account).
It promises a reply and deletion within 30 days, which is done by hand in the Firebase
console: the user under **Authentication → Users**, and their data under
`users/{their id}` in **Firestore Database**.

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
| `Recap.swift` | new: what the pet on the Progress tab reports |
| `Items.swift` | `src/items.js` — the room's catalogue and placement |
| `Game.swift` | `src/game.js` — eggs, feeding, the album, the room |
| `Sprites.swift`, `Sprites+Glyphs.swift`, `Sprites+Creatures.swift` | `src/pixels.js` — the art; the creatures are now drawn in `art/` and generated (see *The art*) |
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
and the art came from the same commit. The fixture generator is seeded, so it can be run
again against that commit and writes the same files:

```bash
# with MyLedger cloned beside this repo (or HATCHERY_WEB pointing at a clone)
git -C ../MyLedger checkout 0a6a7aa
node scripts/make-fixtures.mjs
```

The rarity, game, gifts and sprites fixtures were made again when Starling, Duo, Wobbly,
Cap, Lotl, Pip and Toast joined, from MyLedger
[`31939ee`](https://github.com/dh4618/MyLedger/commit/31939ee) with this repository's art
written into a scratch copy of it (the web prototype itself is no longer updated):

```bash
git -C ../MyLedger archive 31939ee | tar -x -C /tmp/web
# The apps' project achievement takes at least 5 ticked tasks, where the prototype's took more.
sed -i 's/facts.project > a.at/facts.project >= a.at/' /tmp/web/src/game.js
python3 scripts/make-sprites.py --web /tmp/web
HATCHERY_WEB=/tmp/web node scripts/make-fixtures.mjs
```

They are not a live link. The app leads now: when it changes a rule on purpose — the
real egg price, say — the parity cases that rule decides fail, and that is when to update
them, on purpose too. The drawings live in `art/` now — see *The art*.

### Where it differs from the prototype, on purpose

In the app:

- **Accounts are optional.** The prototype required an email sign-in to a server; the app
  works without an account, and signing in — with Apple, Google, or an email and password —
  is how it syncs. The prototype's emailed sign-in links are gone: a forgotten password is
  reset through a link instead.
- **Backup is a file as well as text**, shared and opened through the system's sheets.
- **System type.** The prototype's web fonts (Fraunces, Inter, IBM Plex Mono) become the
  system's serif, sans and monospaced faces.
- **Native controls** for the task menu, the date and time pickers and the sheets.
- **Whole-number pixel scales** everywhere: the pet being fed is 96 points (the prototype's
  104 is 4⅓ times the art), the collection 72 and the album 56.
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
(1, real 10), `Game.stageSteps` (`[1, 1, 1]`, real `[5, 10, 15]`), `Tier.steps` (`[1, 1, 1]`
for every tier; real Common `[5, 10, 15]`, Rare `[8, 15, 22]`, Legendary `[10, 20, 30]`) and
the cushion's price (3). Setting them is the first deliberate change that will fail parity cases.
