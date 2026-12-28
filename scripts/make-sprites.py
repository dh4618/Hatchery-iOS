#!/usr/bin/env python3
"""Turns the drawings in art/ into what the two apps draw.

    python3 scripts/make-sprites.py                                  the iOS app
    python3 scripts/make-sprites.py --android ../Hatchery-Android    and the Android app
    python3 scripts/make-sprites.py --web ../MyLedger                and the web prototype
    python3 scripts/make-sprites.py --check [--android ...] [--web ...]
                                                                     change nothing; say what is out of date

Run it after changing anything in art/, then commit what it changed in both repositories.
It needs only Python 3 — the one that comes with Xcode's command line tools will do.

What it reads (art/README.md says how to draw them):

    art/creatures/animations.json      the animations there are, for an egg and for a creature
    art/creatures/<species>/<stage>/<species>_<stage>_<animation>.png
                                       a file per animation: its frames side by side, 24x24 each
    art/room/*.png, art/effects/*.png, art/box/*.png
                                       pictures used as they are: furniture, wallpaper, the heart,
                                       the egg blind box

What it writes:

    iOS      HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift
             Hatchery/Assets.xcassets/<name>.imageset/
    Android  core/src/main/kotlin/io/github/dh4618/hatchery/core/CreatureArt.kt
             app/src/main/res/drawable-nodpi/<name>.png
             app/src/main/kotlin/io/github/dh4618/hatchery/ui/ArtDrawables.kt
    web      src/creatureArt.js, src/artPictures.js, src/assets/art/<name>.png

The creatures become data — a palette, and one string per row of each frame — so the apps
draw them crisp at any size and the core can measure them (where the heart goes, what a tap
lands on). Everything else is copied as it is.
"""

import argparse
import hashlib
import json
import re
import shutil
import struct
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / 'art'
ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz'
NAME = re.compile(r'^[a-z][a-z0-9_]*$')
TIERS = ('common', 'rare', 'legendary')
# The hidden achievements a pet can come from instead of a store egg: the ids the game's rules
# know (ACHIEVEMENTS in the web app's game.js, Achievements.swift, Achievements.kt).
ACHIEVEMENTS = ('streak-5', 'streak-10', 'project', 'daily-30')
WORKING_FILES = {'.aseprite', '.ase'}  # kept beside the drawings if you like; never read

IOS_CREATURES = 'HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift'
IOS_ASSETS = 'Hatchery/Assets.xcassets'
ANDROID_CREATURES = 'core/src/main/kotlin/io/github/dh4618/hatchery/core/CreatureArt.kt'
ANDROID_DRAWABLES = 'app/src/main/res/drawable-nodpi'
ANDROID_ART_NAMES = 'app/src/main/kotlin/io/github/dh4618/hatchery/ui/ArtDrawables.kt'
WEB_CREATURES = 'src/creatureArt.js'
WEB_PICTURES = 'src/artPictures.js'
WEB_ASSETS = 'src/assets/art'
OWNER = 'make-sprites'  # the author of the imagesets this script made, so it may remove them


class Problems(list):
    def add(self, where, what):
        self.append(f'{where}: {what}')


# ---- PNG, with the standard library alone ----

PNG_SIGNATURE = b'\x89PNG\r\n\x1a\n'


def read_png(path):
    """(width, height, rows of (r, g, b, a)). 8-bit colour of any kind, and indexed images of
    1, 2, 4 or 8 bits — everything Aseprite saves."""
    data = path.read_bytes()
    if data[:8] != PNG_SIGNATURE:
        raise ValueError('not a PNG')
    pos, ihdr, plte, trns, idat = 8, None, None, None, []
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'IHDR':
            ihdr = struct.unpack('>IIBBBBB', body)
        elif kind == b'PLTE':
            plte = [tuple(body[i:i + 3]) for i in range(0, len(body), 3)]
        elif kind == b'tRNS':
            trns = body
        elif kind == b'IDAT':
            idat.append(body)
        elif kind == b'IEND':
            break
    w, h, depth, ctype, _, _, interlace = ihdr
    if interlace:
        raise ValueError('interlaced; save it without interlacing')
    if ctype not in (0, 2, 3, 4, 6) or (depth != 8 and not (ctype in (0, 3) and depth in (1, 2, 4))):
        raise ValueError(f'{depth}-bit colour of type {ctype} is not supported; save it as 8-bit RGBA')
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    bits = channels * depth
    stride = (w * bits + 7) // 8
    bpp = max(1, bits // 8)
    raw = zlib.decompress(b''.join(idat))
    out, prev, i = [], bytearray(stride), 0
    for _ in range(h):
        kind = raw[i]
        line = bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if kind == 1:
                line[x] = (line[x] + a) & 255
            elif kind == 2:
                line[x] = (line[x] + b) & 255
            elif kind == 3:
                line[x] = (line[x] + (a + b) // 2) & 255
            elif kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        prev = line
        row = []
        for x in range(w):
            if depth < 8:
                per = 8 // depth
                v = (line[x // per] >> (8 - depth * (x % per + 1))) & ((1 << depth) - 1)
            else:
                v = line[x * channels]
            if ctype == 6:
                row.append(tuple(line[x * 4:x * 4 + 4]))
            elif ctype == 2:
                rgb = tuple(line[x * 3:x * 3 + 3])
                clear = trns is not None and len(trns) == 6 and rgb == (trns[1], trns[3], trns[5])
                row.append(rgb + (0 if clear else 255,))
            elif ctype == 3:
                row.append(tuple(plte[v]) + (trns[v] if trns is not None and v < len(trns) else 255,))
            elif ctype == 0:
                g = v if depth == 8 else v * 255 // ((1 << depth) - 1)
                row.append((g, g, g, 255))
            else:
                row.append((line[x * 2],) * 3 + (line[x * 2 + 1],))
        out.append(row)
    return w, h, out


def write_png(path, w, h, rows):
    """8-bit RGBA."""
    raw = b''.join(b'\x00' + bytes(c for p in row for c in p) for row in rows)

    def chunk(kind, body):
        return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body) & 0xffffffff)

    path.write_bytes(PNG_SIGNATURE + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                     + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


# ---- reading the art ----

def read_manifest(problems):
    path = ART / 'creatures' / 'animations.json'
    m = json.loads(path.read_text(encoding='utf-8'))
    where = 'art/creatures/animations.json'
    for key in ('cell', 'species', 'stages', 'animations'):
        if key not in m:
            problems.add(where, f'needs "{key}"')
    # A species is its name, or { "id": name, "tier": "common" | "rare" | "legendary",
    # "from": achievement, "floats": true, "archived": true, "nocturnal": true,
    # "head": { stage: column } }; with no tier it is common, and
    # with no "from" it comes out of the store's eggs. A pet with "from" comes only from that
    # hidden achievement. One that "floats" may hover above the floor. An "archived" pet is
    # found no more — no egg holds one and it is not among the pets still to meet — but one
    # already had is kept, so its drawings stay. A "nocturnal" pet sleeps by day, not by night.
    # "head" is for a lopsided pet, at the stages where its head isn't in the middle of what it
    # draws: the column its middle is in, counted from 0.
    ids, tiers, sources, floats, archived, nocturnal, heads = [], {}, {}, set(), [], [], {}
    for entry in m.get('species', []):
        sid, tier = (entry, 'common') if isinstance(entry, str) else (entry.get('id', ''), entry.get('tier', 'common'))
        if tier not in TIERS:
            problems.add(where, f'"{sid}": a tier is one of {", ".join(TIERS)}')
        source = None if isinstance(entry, str) else entry.get('from')
        if source is not None:
            if source not in ACHIEVEMENTS:
                problems.add(where, f'"{sid}": "from" is one of {", ".join(ACHIEVEMENTS)}')
            elif source in sources.values():
                problems.add(where, f'"{sid}": another pet already comes from "{source}"; one pet per achievement')
            else:
                sources[sid] = source
        if not isinstance(entry, str):
            if entry.get('floats') is True:
                floats.add(sid)
            for stage, column in entry.get('head', {}).items():
                if stage not in m.get('stages', []) or type(column) is not int or not 0 <= column < m.get('cell', 0):
                    problems.add(where, f'"{sid}": "head" gives a stage the column its head is in the middle of, from 0')
                heads[(sid, stage)] = column
            if entry.get('nocturnal') is True:
                nocturnal.append(sid)
            if entry.get('archived') is True:
                if source is not None:
                    problems.add(where, f'"{sid}": an archived pet is found no more, so it comes from nothing; drop its "from"')
                archived.append(sid)
        ids.append(sid)
        tiers[sid] = tier
    m['species'], m['tiers'], m['from'], m['floats'], m['archived'] = ids, tiers, sources, floats, archived
    m['nocturnal'], m['heads'] = nocturnal, heads
    for word in m.get('species', []) + m.get('stages', []):
        if not NAME.match(word):
            problems.add(where, f'"{word}": use lowercase letters, digits and underscores')
    for kind in ('egg', 'creature'):
        rows = m.get('animations', {}).get(kind)
        if not rows:
            problems.add(where, f'animations needs an "{kind}" list')
            continue
        seen = set()
        for a in rows:
            if not NAME.match(a.get('name', '')):
                problems.add(where, f'"{a.get("name")}": an animation\'s name uses lowercase letters, digits and underscores')
            if a.get('name') in seen:
                problems.add(where, f'"{a["name"]}" is listed twice under {kind}')
            seen.add(a.get('name'))
        if rows[0].get('name') != 'idle':
            problems.add(where, f'the first {kind} animation is "idle": the still drawing everything else is measured on')
    return m


def read_creature(manifest, species, stage, problems, undrawn):
    """A creature at a stage is a folder with a PNG per animation —
    art/creatures/<species>/<stage>/<species>_<stage>_<animation>.png — its frames side by
    side, each one cell square, so a file's width says how many frames it has. An animation
    with no file is one this creature hasn't been drawn doing yet: it is left out, and listed
    so nothing is forgotten, rather than holding up the rest. The stage's files share one
    palette, in the order animations.json lists them."""
    cell = manifest['cell']
    names = [a['name'] for a in manifest['animations']['egg' if stage == 'egg' else 'creature']]
    folder = ART / 'creatures' / species / stage
    here = f'art/creatures/{species}/{stage}'
    prefix = f'{species}_{stage}_'
    if not folder.is_dir():
        problems.add(here, f'missing: a folder with {prefix}idle.png in it, at least')
        return None
    for f in sorted(folder.iterdir()):
        if f.name.startswith('.') or f.suffix.lower() in WORKING_FILES:
            continue
        animation = f.stem[len(prefix):] if f.stem.startswith(prefix) else None
        if f.suffix != '.png' or animation not in names:
            problems.add(f'{here}/{f.name}', f'is not a drawing this reads: they are named {prefix}<animation>.png, for '
                                             f'the animations in animations.json ({", ".join(names)}) — a new animation '
                                             f'is added there first')
    palette, index, animations = [], {}, []
    for name in names:
        path = folder / f'{prefix}{name}.png'
        where = f'{here}/{path.name}'
        if not path.exists():
            undrawn.append((where, name))
            continue
        try:
            w, h, px = read_png(path)
        except (ValueError, zlib.error, struct.error) as e:
            problems.add(where, str(e))
            continue
        if h != cell or w % cell or w == 0:
            problems.add(where, f'is {w}x{h}; frames are {cell}x{cell}, side by side, so it is {cell} high and '
                                f'{cell} wide for each frame')
            continue
        frames = []
        for f in range(w // cell):
            rows, drawn = [], False
            for y in range(cell):
                line = []
                for x in range(cell):
                    red, green, blue, alpha = px[y][f * cell + x]
                    if alpha == 0:
                        line.append('.')
                        continue
                    drawn = True
                    if alpha != 255:
                        problems.add(where, f'the pixel at {f * cell + x},{y} (frame {f + 1}) is partly transparent; '
                                            f'every pixel is either solid or clear')
                    colour = f'#{red:02X}{green:02X}{blue:02X}'
                    if colour not in index:
                        index[colour] = len(palette)
                        palette.append(colour)
                    line.append(ALPHABET[index[colour]] if index[colour] < len(ALPHABET) else '?')
                rows.append(''.join(line))
            if not drawn:
                problems.add(where, f'frame {f + 1} is empty')
            frames.append(rows)
        animations.append((name, frames))
    if not animations or animations[0][0] != 'idle':
        if not any(w.endswith(f'{prefix}idle.png') for w in problems):
            problems.add(here, f'needs {prefix}idle.png: the one drawing every creature has')
        return None
    if len(palette) > len(ALPHABET):
        problems.add(here, f'uses {len(palette)} colours across its files; a stage can use at most {len(ALPHABET)}')
    if species not in manifest['floats'] and all(ch == '.' for ch in animations[0][1][0][-1]):
        problems.add(f'{here}/{prefix}idle.png', 'should stand on the bottom row, so every creature stands on the floor')
    return {'w': cell, 'h': cell, 'palette': palette, 'animations': animations}


def read_creatures(manifest, problems, undrawn):
    folder = ART / 'creatures'
    for entry in sorted(folder.iterdir()):
        if entry.name.startswith('.') or entry.name == 'animations.json':
            continue
        if not entry.is_dir() or entry.name not in manifest['species']:
            problems.add(f'art/creatures/{entry.name}', 'is not one of the species in animations.json')
            continue
        for f in sorted(entry.iterdir()):
            if f.name.startswith('.') or f.suffix.lower() in WORKING_FILES:
                continue
            if not f.is_dir() or f.name not in manifest['stages']:
                problems.add(f'art/creatures/{entry.name}/{f.name}',
                             f'is not a stage: the drawings go in a folder per stage — '
                             f'{", ".join(manifest["stages"])}')
    return {(s, t): read_creature(manifest, s, t, problems, undrawn)
            for s in manifest['species'] for t in manifest['stages']}


def read_pictures(problems):
    pictures = {}
    for group in ('room', 'effects', 'box'):
        for f in sorted((ART / group).iterdir()):
            if f.name.startswith('.') or f.suffix.lower() in WORKING_FILES:
                continue
            where = f'art/{group}/{f.name}'
            if f.suffix != '.png':
                problems.add(where, 'only PNGs are read here')
                continue
            if not NAME.match(f.stem):
                problems.add(where, 'name it with lowercase letters, digits and underscores, like nest_back.png')
                continue
            if f.stem in pictures:
                problems.add(where, 'has the same name as a picture in another folder')
            try:
                read_png(f)
            except (ValueError, zlib.error, struct.error) as e:
                problems.add(where, str(e))
                continue
            pictures[f.stem] = f.read_bytes()
    return pictures


# ---- writing it out ----

def camel(*words):
    parts = [p for w in words for p in w.split('_')]
    return parts[0] + ''.join(p.capitalize() for p in parts[1:])


def fingerprint(manifest, creatures):
    model = [[s, t, creatures[(s, t)]] for s in manifest['species'] for t in manifest['stages']]
    model.append(manifest['tiers'])
    # Only once a pet comes from an achievement, so the art's mark stayed as it was until then.
    if manifest['from']:
        model.append(manifest['from'])
    if manifest['archived']:
        model.append(manifest['archived'])
    if manifest['nocturnal']:
        model.append({'nocturnal': manifest['nocturnal']})
    if manifest['heads']:
        model.append({'heads': [[s, t, x] for (s, t), x in sorted(manifest['heads'].items())]})
    return hashlib.sha256(json.dumps(model, sort_keys=True).encode()).hexdigest()[:16]


def swift_creatures(manifest, creatures, mark):
    out = [
        '// The creatures, generated by scripts/make-sprites.py from the drawings in art/creatures.',
        '// Do not edit this file: change a drawing, and run the script again.',
        f'// Art {mark}: the same art as the Android app\'s CreatureArt.kt when that says the same.',
        '',
        'extension Sprites {',
        '    /// Each species\' rarity: "common", "rare" or "legendary".',
        '    public static let tiers: [String: String] = [',
    ]
    out += [f'        "{s}": "{manifest["tiers"][s]}",' for s in manifest['species']]
    out += ['    ]', '',
            '    /// Every pet, in the album\'s order: animations.json\'s.',
            '    public static let speciesOrder: [String] = [' + ', '.join(f'"{s}"' for s in manifest['species']) + ']',
            '',
            '    /// Pets found no more: no egg holds one, and they are not among the pets still to meet. One',
            '    /// already had is kept.',
            '    public static let archived: [String] = [' + ', '.join(f'"{s}"' for s in manifest['archived']) + ']',
            '',
            '    /// Pets that sleep by day rather than by night.',
            '    public static let nocturnal: [String] = [' + ', '.join(f'"{s}"' for s in manifest['nocturnal']) + ']',
            '',
            '    /// Pets that float: drawn a little above the floor, they hover rather than bob or hop.',
            '    public static let floating: [String] = [' + ', '.join(f'"{s}"' for s in manifest['species'] if s in manifest['floats']) + ']',
            '',
            '    /// The hidden achievement a pet comes from, for a pet that never comes out of a store egg.',
            '    public static let from: [String: String] = [' + ('' if manifest['from'] else ':]')]
    if manifest['from']:
        out += [f'        "{s}": "{a}",' for s, a in manifest['from'].items()] + ['    ]']
    out += ['',
            '    /// Every creature at every stage.',
            '    public static let creatures: [String: [Stage: Sprite]] = [']
    for s in manifest['species']:
        stages = ', '.join(f'.{t}: {camel(s, t)}' for t in manifest['stages'])
        out.append(f'        "{s}": [{stages}],')
    out.append('    ]')
    for s in manifest['species']:
        for t in manifest['stages']:
            c = creatures[(s, t)]
            out += ['', f'    static let {camel(s, t)} = Sprite(',
                    f'        w: {c["w"]},', f'        h: {c["h"]},',
                    *([f'        headX: {manifest["heads"][(s, t)]},'] if (s, t) in manifest['heads'] else []),
                    f'        palette: [{", ".join(json.dumps(p) for p in c["palette"])}],',
                    '        animations: [']
            for name, frames in c['animations']:
                out.append(f'            "{name}": [')
                for rows in frames:
                    out.append('                [')
                    out += [f'                    "{r}",' for r in rows]
                    out.append('                ],')
                out.append('            ],')
            out += ['        ]', '    )']
    out.append('}')
    return '\n'.join(out) + '\n'


def kotlin_creatures(manifest, creatures, mark):
    out = [
        'package io.github.dh4618.hatchery.core',
        '',
        '// The creatures, generated by scripts/make-sprites.py in the iOS repository, from the drawings',
        '// in its art/creatures. Do not edit this file: change a drawing there, and run the script again.',
        f'// Art {mark}: the same art as the iOS app\'s Sprites+Creatures.swift when that says the same.',
        '',
        'internal object CreatureArt {',
        '    /** Each species\' rarity: "common", "rare" or "legendary". */',
        '    val tiers: Map<String, String> = mapOf(',
    ]
    out += [f'        "{s}" to "{manifest["tiers"][s]}",' for s in manifest['species']]
    out += ['    )', '',
        '    /** Every pet, in the album\'s order: animations.json\'s. */',
        '    val speciesOrder: List<String> = listOf(' + ', '.join(f'"{s}"' for s in manifest['species']) + ')',
        '',
        '    /** Pets found no more: no egg holds one, and they are not among the pets still to meet. One',
        '     *  already had is kept. */',
        '    val archived: List<String> = listOf(' + ', '.join(f'"{s}"' for s in manifest['archived']) + ')',
        '',
        '    /** Pets that sleep by day rather than by night. */',
        '    val nocturnal: List<String> = listOf(' + ', '.join(f'"{s}"' for s in manifest['nocturnal']) + ')',
        '',
        '    /** Pets that float: drawn a little above the floor, they hover rather than bob or hop. */',
        '    val floating: List<String> = listOf(' + ', '.join(f'"{s}"' for s in manifest['species'] if s in manifest['floats']) + ')',
        '',
        '    /** The hidden achievement a pet comes from, for a pet that never comes out of a store egg. */',
        '    val from: Map<String, String> = mapOf(',
        *[f'        "{s}" to "{a}",' for s, a in manifest['from'].items()],
        '    )', '',
        '    /** Every creature at every stage. */',
        '    val creatures: Map<String, Map<Stage, Sprite>> = mapOf(',
    ]
    for s in manifest['species']:
        stages = ', '.join(f'Stage.{t.upper()} to {camel(s, t)}()' for t in manifest['stages'])
        out.append(f'        "{s}" to mapOf({stages}),')
    out.append('    )')
    out += ['', '    // A function each, so that no one method holds all the art: the JVM limits how big a',
            '    // method can be, and there will be more of it.']
    for s in manifest['species']:
        for t in manifest['stages']:
            c = creatures[(s, t)]
            out += ['', f'    private fun {camel(s, t)}() = Sprite(',
                    f'        w = {c["w"]},', f'        h = {c["h"]},',
                    *([f'        headX = {manifest["heads"][(s, t)]},'] if (s, t) in manifest['heads'] else []),
                    f'        palette = listOf({", ".join(json.dumps(p) for p in c["palette"])}),',
                    '        animations = mapOf(']
            for name, frames in c['animations']:
                out.append(f'            "{name}" to listOf(')
                for rows in frames:
                    out.append('                listOf(')
                    out += [f'                    "{r}",' for r in rows]
                    out.append('                ),')
                out.append('            ),')
            out += ['        ),', '    )']
    out.append('}')
    return '\n'.join(out) + '\n'


def kotlin_art_names(pictures):
    out = [
        'package io.github.dh4618.hatchery.ui',
        '',
        'import androidx.annotation.DrawableRes',
        'import io.github.dh4618.hatchery.R',
        '',
        '// Generated by scripts/make-sprites.py in the iOS repository, from the pictures in its',
        '// art/room, art/effects and art/box. Do not edit this file: add or rename a picture there, and run',
        '// the script again.',
        '',
        '/** The drawable for a picture\'s name, as the catalogue and the themes name them; null for a',
        ' *  name there is no picture of. */',
        '@DrawableRes',
        'fun artDrawable(name: String): Int? = when (name) {',
    ]
    out += [f'    "{n}" -> R.drawable.{n}' for n in sorted(pictures)]
    out += ['    else -> null', '}']
    return '\n'.join(out) + '\n'


def js_creatures(manifest, creatures, mark):
    out = [
        '// The creatures, generated by scripts/make-sprites.py in the Hatchery-iOS repository, from',
        '// the drawings in its art/creatures. Do not edit this file: change a drawing there, and run',
        '// the script again with --web pointing here. pixels.js builds the sprites the app draws from',
        '// this.',
        f'// Art {mark}: the same art as the iOS and Android apps when they say the same.',
        '',
        f"export const ART_MARK = '{mark}';",
        '',
        "// Each species' rarity: 'common', 'rare' or 'legendary'.",
        'export const SPECIES_TIERS = {',
        *[f"  {s}: '{manifest['tiers'][s]}'," for s in manifest['species']],
        '};',
        '',
        "// Pets found no more: no egg holds one, and they are not among the pets still to meet. One",
        "// already had is kept.",
        'export const SPECIES_ARCHIVED = [' + ', '.join(f"'{s}'" for s in manifest['archived']) + '];',
        '',
        "// Pets that sleep by day rather than by night.",
        'export const SPECIES_NOCTURNAL = [' + ', '.join(f"'{s}'" for s in manifest['nocturnal']) + '];',
        '',
        "// The hidden achievement a pet comes from, for a pet that never comes out of a store egg.",
        'export const SPECIES_FROM = {',
        *[f"  {s}: '{a}'," for s, a in manifest['from'].items()],
        '};',
        '',
        '// species -> stage -> { w, h, palette, animations: { name: [frame, ...] } }, a frame being',
        '// one string per row.',
        'export const CREATURES = {',
    ]
    for s in manifest['species']:
        out.append(f'  {s}: {{')
        for t in manifest['stages']:
            c = creatures[(s, t)]
            out += [f'    {t}: {{', f'      w: {c["w"]},', f'      h: {c["h"]},',
                    f'      palette: [{", ".join(json.dumps(p).replace(chr(34), chr(39)) for p in c["palette"])}],',
                    '      animations: {']
            for name, frames in c['animations']:
                out.append(f'        {name}: [')
                for rows in frames:
                    out.append('          [')
                    out += [f"            '{r}'," for r in rows]
                    out.append('          ],')
                out.append('        ],')
            out += ['      },', '    },']
        out.append('  },')
    out.append('};')
    return '\n'.join(out) + '\n'


def js_pictures(pictures):
    out = [
        '// The pictures, generated by scripts/make-sprites.py in the Hatchery-iOS repository, from',
        '// its art/room, art/effects and art/box; the files beside this one in assets/art are its copies. Do',
        '// not edit this file: add or rename a picture there, and run the script again.',
        '//',
        '// Each is under a kilobyte, so Vite inlines it as a data URI: the app makes no image',
        '// requests and works offline from the first paint.',
        '',
    ]
    out += [f"import {camel(n)} from './assets/art/{n}.png';" for n in sorted(pictures)]
    out += ['', '// Every picture, by the name the catalogue and the themes use for it.',
            'export const PICTURES = {']
    out += [f'  {n}: {camel(n)},' for n in sorted(pictures)]
    out += ['};']
    return '\n'.join(out) + '\n'


def imageset_contents(name):
    contents = {
        'images': [{'filename': f'{name}.png', 'idiom': 'universal', 'scale': '1x'}],
        'info': {'author': OWNER, 'version': 1},
    }
    return (json.dumps(contents, indent=2, separators=(',', ' : ')) + '\n').encode()


def plan(manifest, creatures, pictures, android, web):
    """Every file as it should be (bytes), and every file that should not be there (None)."""
    files = {}
    mark = fingerprint(manifest, creatures)
    files[ROOT / IOS_CREATURES] = swift_creatures(manifest, creatures, mark).encode()
    assets = ROOT / IOS_ASSETS
    for name, data in pictures.items():
        files[assets / f'{name}.imageset' / f'{name}.png'] = data
        files[assets / f'{name}.imageset' / 'Contents.json'] = imageset_contents(name)
    for imageset in sorted(assets.glob('*.imageset')):
        try:
            author = json.loads((imageset / 'Contents.json').read_text())['info']['author']
        except (OSError, ValueError, KeyError):
            continue
        if author == OWNER and imageset.stem not in pictures:
            files[imageset] = None
    if android:
        files[android / ANDROID_CREATURES] = kotlin_creatures(manifest, creatures, mark).encode()
        files[android / ANDROID_ART_NAMES] = kotlin_art_names(pictures).encode()
        drawables = android / ANDROID_DRAWABLES
        for name, data in pictures.items():
            files[drawables / f'{name}.png'] = data
        for f in sorted(drawables.glob('*.png')) if drawables.exists() else []:
            if f.stem not in pictures:
                files[f] = None
    if web:
        files[web / WEB_CREATURES] = js_creatures(manifest, creatures, mark).encode()
        files[web / WEB_PICTURES] = js_pictures(pictures).encode()
        folder = web / WEB_ASSETS
        for name, data in pictures.items():
            files[folder / f'{name}.png'] = data
        for f in sorted(folder.glob('*.png')) if folder.exists() else []:
            if f.stem not in pictures:
                files[f] = None
    return files, mark


def differs(path, data):
    if data is None:
        return path.exists()
    return not path.is_file() or path.read_bytes() != data


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--android', type=Path, help='the Android repository, to write its copy too')
    parser.add_argument('--web', type=Path, help='the web prototype (MyLedger), to write its copy too')
    parser.add_argument('--check', action='store_true', help='change nothing; fail if anything is out of date')
    args = parser.parse_args()
    android = args.android.resolve() if args.android else None
    if android and not (android / 'core').is_dir():
        sys.exit(f'{args.android} does not look like the Android repository (it has no core/)')
    web = args.web.resolve() if args.web else None
    if web and not (web / 'src' / 'pixels.js').is_file():
        sys.exit(f'{args.web} does not look like the web prototype (it has no src/pixels.js)')

    problems, undrawn = Problems(), []
    manifest = read_manifest(problems)
    if problems:
        sys.exit('The art has problems:\n  ' + '\n  '.join(problems))
    creatures = read_creatures(manifest, problems, undrawn)
    pictures = read_pictures(problems)
    if problems:
        sys.exit('The art has problems:\n  ' + '\n  '.join(problems))
    if undrawn:
        print('Not drawn yet, so left out for now:')
        for name in dict.fromkeys(a for _, a in undrawn):
            files = [w.rsplit('/', 1)[1] for w, a in undrawn if a == name]
            print(f'  {name}: {len(files)} file{"s" if len(files) > 1 else ""} — {", ".join(files)}')

    files, mark = plan(manifest, creatures, pictures, android, web)
    stale = [p for p, data in files.items() if differs(p, data)]

    def shown(p):
        for base, label in ((android, 'Android'), (web, 'web'), (ROOT, 'iOS')):
            if base and p.is_relative_to(base):
                return f'{label}: {p.relative_to(base)}'
        return str(p)

    if args.check:
        if stale:
            sys.exit('Out of date with art/ — run scripts/make-sprites.py:\n  ' + '\n  '.join(shown(p) for p in stale))
        print(f'Up to date: art {mark}.')
        return
    for p in stale:
        data = files[p]
        if data is None:
            shutil.rmtree(p) if p.is_dir() else p.unlink()
            print(f'removed  {shown(p)}')
        else:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data)
            print(f'wrote    {shown(p)}')
    count = sum(len(f) for c in creatures.values() for _, f in c['animations'])
    print(f'{"Nothing to change" if not stale else "Done"}: {len(creatures)} creatures at a stage, {count} frames, '
          f'{len(pictures)} pictures — art {mark}.')
    for label, path, flag in (('The Android app', android, '--android'), ('The web prototype', web, '--web')):
        if not path:
            print(f'{label} was left alone; add {flag} <its folder> to bring it up to date too.')


if __name__ == '__main__':
    main()
