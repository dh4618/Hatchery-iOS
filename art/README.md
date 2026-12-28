# The art

Everything drawn for the apps, in one place. `scripts/make-sprites.py` turns it into what
the iOS and Android apps draw — nothing in either app is edited by hand for the art.

```
art/
  creatures/
    animations.json            the animations there are, for an egg and for a creature
    fox/
      egg/
        fox_egg_idle.png       24×24
        fox_egg_wobble.png     48×24 — 2 frames
      kid/
        fox_kid_idle.png       24×24
        fox_kid_blink.png      24×24
        fox_kid_pet.png        24×24
      young/  adult/           the same
    frog/  cat/  inky/         the same
  room/                        furniture and wallpaper, used as they are
  effects/                     drawn over a pet: the heart, and the zzz of one asleep
  box/                         the egg blind box, and its opening
```

## Names

Lowercase letters, digits and underscores, like `nest_back.png` — Android's rule for its
pictures, used everywhere so that a name is the same in both apps and in the code.

- A creature's drawings are `<species>_<stage>_<animation>.png`, in a folder per species
  and a folder per stage inside it. The species are the ids listed in
  `creatures/animations.json` (`dumpling`, `cloudlet`, …); the stages `egg`, `kid`, `young` and `adult`. The name says it all on its own, so a tab in
  Aseprite reads `fox_adult_walk.png`, not just `walk.png`.
- An animation's name follows the same rule: `idle`, `blink`, `walk`, `wheel_run`.
- A room picture is named for what it is; the catalogue (`Items.swift`, `Items.kt`) asks for
  it by that name. The room's wall and floor are one 32×72 tile per theme,
  `room_tile_<theme>`: the wall on top (y 0–45) and the floor under it (y 46–71), repeated
  across the room's width. It is one neutral room: `room_tile_light` by day for the Light
  theme, and `room_tile_dark`, the same pixels darker and bluer, for Dark.

## The egg blind box

One box for every pet, so no egg is drawn into it:

- `box/egg_box.png` (32×36) is the box shut, for the store and the Pet tab.
- `box/unbox_back.png` and `box/unbox_front.png` (624×58) are its opening: thirteen frames of
  48×58 side by side. The back is the glow and the inside of the foil bag; the front is the box,
  the bag, the strip torn off it and the sparkles. The app draws the pet's own egg between them.

Frames 0–4 play once: shut, two shakes, the flap, the bag coming out. 5, the bag alone, waits for
a tap or a swipe. 6–10 then play once: the tear, and the egg jumping clear. 11 and 12 take turns
until a tap. How long each is held, and
where the egg is in it, are in `Unboxing` (`PetPage.swift`, `Pet.kt`).

## Rarity

Each species in `creatures/animations.json` names its tier — `common`, `rare` or
`legendary`:

```json
"species": [
  { "id": "fox", "tier": "common" },
  { "id": "moth", "tier": "rare" }
]
```

A species written as just its name, `"fox"`, is Common, and so is any species whose tier
isn't one of the three — the script says which. The list's order is the album's order. What
a tier does — when a Rare pet can come out of an egg, how many meals it takes to grow — is in
the game's rules, not here; the README beside the code says.

### Pets from hidden achievements

A pet can come from a **hidden achievement** instead of the store's eggs. Name it with
`"from"` beside the tier:

```json
{ "id": "pinky", "tier": "rare", "from": "streak-5" }
```

The achievements are `streak-5` and `streak-10` (a best streak of 5, then 10 days), `project` (a
project goal of at least 5 tasks achieved) and `daily-30` (an every-day task done 30 days
running). The numbers can change in the rules without changing these names. One pet per
achievement — the script says if two share one — and a pet with `"from"` never comes out of an
egg bought in the store. Its hint, shown on its greyed-out card in the collection, is the
`hint.<achievement>` string in each app.

Today Ember comes from `streak-5` and Moonmoth from `daily-30`.

### Archived pets

A pet can be retired without taking it from anyone who has one:

```json
{ "id": "fox", "tier": "common", "archived": true }
```

An archived pet is never found again — no store egg holds it, and it isn't among the greyed-out
pets in the collection — but one already had stays, drawn, named and growing, so its drawings
stay here. An archived pet can't also have `"from"`; the script says so. Fox, Frog and Tabby Cat
(`cat`) are archived.

### Pets that float

Every pet is checked to stand on the bottom row of its canvas, which is what puts its feet on
the room's floor. A pet drawn floating on purpose says so, and skips that check:

```json
{ "id": "cloudlet", "tier": "rare", "floats": true }
```

In the apps a floating pet hovers instead of bobbing — 0, up one, up two, up one sprite pixel,
a step every 0.4 seconds — and is not hopped when petted (`PetMotion.hover`). Cloudlet, Wobbly,
Puff, Lumi and Ringo float.

### Lopsided pets

The heart, the zzz and the pointer over the pet on show go over the middle of what a pet draws.
Where that isn't its head — a mug with a handle, sparkles to one side — say which column the
middle of its head is in, counted from 0, for each stage that needs it:

```json
{ "id": "mocha", "tier": "rare", "head": { "kid": 10, "young": 9, "adult": 13 } }
```

### Pets that sleep by day

With **Pets can sleep** on (Preferences, in each app), a pet sleeps through its sleeping hours:
21:00 to 7:00 for most, 9:00 to 17:00 for one that is nocturnal:

```json
{ "id": "moonmoth", "tier": "common", "from": "daily-30", "nocturnal": true }
```

Asleep, a pet shows its `blink` drawing, stops walking (a slow one-pixel breath every 2.5s is all
that moves), and a tap does nothing. Above its head, from the same anchor as the heart, it wears
`effects/zzz.png`: **64×16, four frames of 16×16** side by side — z, z z, z z Z, then the first z
gone — played at 0.5s a frame, stepped, looping. The frame's top-left sits at the head's centre
plus one, fourteen above the top of the head. With reduced motion, frame 2 (z z Z) is held still.
It's one colour with no outline, so it reads on Light and Dark alike. Moonmoth is nocturnal.

### Adding a pet

Draw its four stages into `creatures/<id>/<stage>/`, add it to `animations.json` where it
should sit in the album, and run `make-sprites.py`: the list of pets in all three apps comes
from that file, so there is no code to change. Its name goes into each app's strings as
`species.<id>`.

## An animation's file

**One file per animation, its frames side by side**, left to right, each 24×24. The file's
width says how many frames there are: 24 wide is one, 96 is four.

| Stage | Animation | Frames |
|---|---|---|
| egg | `idle` — still | 1 |
| egg | `wobble` — a pixel one way, then the other | 2 |
| kid, young, adult | `idle` — eyes open | 1 |
| kid, young, adult | `blink` — eyes shut | 1 |
| kid, young, adult | `pet` — ^^ and a blush | 1 |

The rules, which the script checks and explains when one is broken:

- **Every pixel is solid or clear.** No soft edges and no half-transparent pixels: draw with
  the pencil, and keep every layer at full opacity.
- **One canvas for everything.** Every frame of every stage is 24×24, so the stages keep
  their true sizes — a kid is smaller than an adult because it is drawn smaller.
- **Stand on the bottom row.** The idle frame touches the canvas's last row, so every
  creature stands on the floor whatever its shape.
- **Idle is the reference.** Every creature has an idle drawing. Where the heart appears and
  what a tap lands on are measured on it, so the other drawings should keep the creature in
  the same place.
- **One palette per stage**, of at most 36 colours, shared by all its files.
- **No file means not drawn yet.** A creature without, say, a walk is left out of walking
  for now, and the script lists what is still to draw rather than refusing.
- **Only listed names.** A file whose animation isn't in `animations.json` — a typo like
  `fox_adult_wlak.png` — is a mistake the script stops at.

## Drawing in Aseprite

The simplest way: **open a file**, draw, and save it as PNG. For an animation, turn on the
grid (View → Grid → Grid Settings, 24×24) so the frames are easy to keep apart — or
File → Import Sprite Sheet (24×24) to edit them as real frames, with onion skin.

To see a stage's animations play side by side, keep one working file per stage —
`fox_adult.aseprite` — with **a tag for each animation**, named as `animations.json` names
it. Export each tag to its own file with **File → Export Sprite Sheet**: **Split Tags** on,
the file name `fox_adult_{tag}.png`, sheet type **Horizontal Strip**, and no padding or
trimming. The script reads only the PNGs and ignores `.aseprite` files, but commit them too,
so the drawings you work from are never lost.

## Adding an animation

1. **List it** in `creatures/animations.json`, under `creature` (or `egg`):
   `{ "name": "walk", "about": "Walking right; the app mirrors it for left." }`.
2. **Draw it**: a new file in each stage folder, `fox_adult_walk.png`, as wide as it has
   frames. One creature at a time is fine: the ones not drawn yet are listed, not refused.
3. **Run the script** (below), and commit what it changed in both repositories.

The apps don't show a new animation until code is written for it — a walk needs moving
across the room, a wheel needs a wheel — but its frames are ready for that code as
`sprite.frames("walk")`.

## Adding a picture

Put the PNG in `room/` (or `effects/`), named as above, and run the script: it is copied
into both apps. The catalogue then names it for whatever piece of furniture it is.

## Running the script

With the repositories cloned side by side:

```bash
python3 scripts/make-sprites.py --android ../Hatchery-Android --web ../MyLedger
```

Without `--android` or `--web`, that app is left as it is; only the iOS app is always brought
up to date. `--check` changes nothing and
lists anything out of date; CI runs it on every push, so a drawing changed without running
the script fails the build. It needs only Python 3, which comes with Xcode's command line
tools.

What it writes, all marked as generated:

| | |
|---|---|
| iOS | `HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift`, and an imageset per picture in `Hatchery/Assets.xcassets` |
| Android | `core/.../CreatureArt.kt`, `app/src/main/res/drawable-nodpi/`, and `app/.../ui/ArtDrawables.kt` (the list of pictures) |
| web (MyLedger) | `src/creatureArt.js`, `src/artPictures.js` (the list of pictures), and `src/assets/art/` |

Every creature file starts with the same **Art** fingerprint when the apps have the same
drawings.
