# The art

Everything drawn for the apps, in one place. `scripts/make-sprites.py` turns it into what
the iOS and Android apps draw — nothing in either app is edited by hand for the art.

```
art/
  creatures/
    animations.json        the animations, in the order a sheet's rows go
    fox/
      fox_egg.png          one sheet per creature per stage
      fox_kid.png
      fox_young.png
      fox_adult.png
    frog/  cat/  inky/     the same
  room/                    furniture and wallpaper, used as they are
  effects/                 drawn over a pet: the heart
```

## Names

Lowercase letters, digits and underscores, like `nest_back.png` — Android's rule for its
pictures, used everywhere so that a name is the same in both apps and in the code.

- A creature's sheets are `<species>_<stage>.png` in its own folder. The species are `fox`,
  `frog`, `cat` and `inky`; the stages `egg`, `kid`, `young` and `adult`.
- An animation's name follows the same rule: `idle`, `blink`, `walk`, `wheel_run`.
- A room picture is named for what it is; the catalogue (`Items.swift`, `Items.kt`) asks for
  it by that name. The wallpaper drawn for each theme is `room_tile_<theme>`.

## A creature's sheet

A grid of 24×24 cells. **Each row is an animation**, in the order `animations.json` lists
them; **each cell along the row is a frame**, left to right.

| Stage | Size | Row 1 | Row 2 | Row 3 |
|---|---|---|---|---|
| egg | 48×48 | `idle` — still | `wobble` — a pixel one way, then the other (2 frames) | |
| kid, young, adult | 24×72 | `idle` — eyes open | `blink` — eyes shut | `pet` — ^^ and a blush |

The rules, which the script checks and explains when one is broken:

- **Every pixel is solid or clear.** No soft edges and no half-transparent pixels: draw with
  the pencil, and keep every layer at full opacity.
- **One canvas for everything.** Every frame of every stage is 24×24, so the stages keep
  their true sizes — a kid is smaller than an adult because it is drawn smaller.
- **Stand on the bottom row.** The idle frame touches the canvas's last row, so every
  creature stands on the floor whatever its shape.
- **The idle frame is the reference.** Where the heart appears and what a tap lands on are
  measured on it, so the other frames should keep the creature in the same place.
- **One palette per sheet**, of at most 36 colours, shared by all its frames.
- **A sheet may stop short.** A row that is missing or empty is an animation that creature
  hasn't been drawn doing yet: it is left out, and the script lists what is still to draw.
  Drawing in a cell beyond an animation's frames, though, is a mistake it stops at.

## Drawing in Aseprite

The simplest way: **open the sheet** (File → Open), turn on the grid (View → Grid → Grid
Settings, 24×24), draw, and save it as PNG.

To see an animation play, keep a working file beside the sheet — `fox_adult.aseprite` —
with **a tag for each animation**, named as `animations.json` names them, and in its order.
Export it over the sheet with **File → Export Sprite Sheet**: sheet type **By Rows** with
**Split Tags** on, so each tag gets a row of its own, and no padding or trimming. The script
reads only the PNG and ignores `.aseprite` files, but commit them too, so the drawings you
work from are never lost. Once a sheet has a working file, edit that and export, rather than
the PNG.

## Adding an animation

1. **List it** in `creatures/animations.json`, at the end of the `creature` list (or `egg`):
   `{ "name": "walk", "frames": 4, "about": "Walking right; the app mirrors it for left." }`.
   At the end, because the list's order is the rows' order: the sheets drawn so far keep
   their meaning.
2. **Draw it** as a new row at the bottom of the sheets — Sprite → Canvas Size to make room.
   One creature at a time is fine: the ones not drawn yet are listed, not refused.
3. **Run the script** (below), and commit what it changed in both repositories.

The apps don't show a new animation until code is written for it — a walk needs moving
across the room, a wheel needs a wheel — but its frames are ready for that code as
`sprite.frames("walk")`.

## Adding a picture

Put the PNG in `room/` (or `effects/`), named as above, and run the script: it is copied
into both apps. The catalogue then names it for whatever piece of furniture it is.

## Running the script

With both repositories cloned side by side:

```bash
python3 scripts/make-sprites.py --android ../Hatchery-Android
```

Without `--android` only the iOS app is brought up to date. `--check` changes nothing and
lists anything out of date; CI runs it on every push, so a sheet changed without running the
script fails the build. It needs only Python 3, which comes with Xcode's command line tools.

What it writes, all marked as generated:

| | |
|---|---|
| iOS | `HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift`, and an imageset per picture in `Hatchery/Assets.xcassets` |
| Android | `core/.../CreatureArt.kt`, `app/src/main/res/drawable-nodpi/`, and `app/.../ui/ArtDrawables.kt` (the list of pictures) |

Both creature files start with the same **Art** fingerprint when the two apps have the same
drawings.
