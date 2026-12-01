#!/usr/bin/env python3
"""Turns the drawings in art/ into what the two apps draw.

    python3 scripts/make-sprites.py                                  the iOS app
    python3 scripts/make-sprites.py --android ../Hatchery-Android    and the Android app
    python3 scripts/make-sprites.py --check [--android ...]          change nothing; say what is out of date

Run it after changing anything in art/, then commit what it changed in both repositories.
It needs only Python 3 — the one that comes with Xcode's command line tools will do.

What it reads (art/README.md says how to draw them):

    art/creatures/animations.json      every animation: its name, and how many frames
    art/creatures/<species>/<species>_<stage>.png
                                       one sheet per creature per stage: a row per animation,
                                       a 24x24 cell per frame
    art/room/*.png, art/effects/*.png  pictures used as they are: furniture, wallpaper, the heart

What it writes:

    iOS      HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift
             Hatchery/Assets.xcassets/<name>.imageset/
    Android  core/src/main/kotlin/io/github/dh4618/hatchery/core/CreatureArt.kt
             app/src/main/res/drawable-nodpi/<name>.png
             app/src/main/kotlin/io/github/dh4618/hatchery/ui/ArtDrawables.kt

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
WORKING_FILES = {'.aseprite', '.ase'}  # kept beside a sheet if you like; never read

IOS_CREATURES = 'HatcheryCore/Sources/HatcheryCore/Sprites+Creatures.swift'
IOS_ASSETS = 'Hatchery/Assets.xcassets'
ANDROID_CREATURES = 'core/src/main/kotlin/io/github/dh4618/hatchery/core/CreatureArt.kt'
ANDROID_DRAWABLES = 'app/src/main/res/drawable-nodpi'
ANDROID_ART_NAMES = 'app/src/main/kotlin/io/github/dh4618/hatchery/ui/ArtDrawables.kt'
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
            if not isinstance(a.get('frames'), int) or a['frames'] < 1:
                problems.add(where, f'"{a.get("name")}": frames is a whole number, 1 or more')
        if rows[0].get('name') != 'idle':
            problems.add(where, f'the first {kind} animation is "idle": the still drawing everything else is measured on')
    return m


def read_creature(manifest, species, stage, problems, undrawn):
    """A sheet has a row per animation, in the order animations.json lists them, and a cell
    per frame. It may stop short: an animation whose row is missing or empty is one this
    creature hasn't been drawn doing yet, and is left out (and listed, so nothing is
    forgotten) rather than holding up the rest."""
    cell = manifest['cell']
    rows_def = manifest['animations']['egg' if stage == 'egg' else 'creature']
    path = ART / 'creatures' / species / f'{species}_{stage}.png'
    where = f'art/creatures/{species}/{path.name}'
    if not path.exists():
        problems.add(where, 'missing')
        return None
    try:
        w, h, px = read_png(path)
    except (ValueError, zlib.error, struct.error) as e:
        problems.add(where, str(e))
        return None
    if w % cell or h % cell or w == 0 or h == 0:
        problems.add(where, f'is {w}x{h}; a sheet is a grid of {cell}x{cell} cells, so both are a multiple of {cell}')
        return None
    if h > len(rows_def) * cell:
        problems.add(where, f'has {h // cell} rows, but animations.json lists {len(rows_def)} '
                            f'({", ".join(a["name"] for a in rows_def)}); add the new one there')
        return None
    palette, index, animations = [], {}, []

    def cell_rows(r, f):
        """A cell as rows of palette characters, and whether anything is drawn in it."""
        rows, drawn = [], False
        for y in range(cell):
            line = []
            for x in range(cell):
                sx, sy = f * cell + x, r * cell + y
                red, green, blue, alpha = px[sy][sx]
                if alpha == 0:
                    line.append('.')
                    continue
                drawn = True
                if alpha != 255:
                    problems.add(where, f'the pixel at {sx},{sy} ({rows_def[r]["name"]}, frame {f + 1}) is partly '
                                        f'transparent; every pixel is either solid or clear')
                colour = f'#{red:02X}{green:02X}{blue:02X}'
                if colour not in index:
                    index[colour] = len(palette)
                    palette.append(colour)
                line.append(ALPHABET[index[colour]] if index[colour] < len(ALPHABET) else '?')
            rows.append(''.join(line))
        return rows, drawn

    for r, a in enumerate(rows_def):
        if r * cell >= h:
            undrawn.append((where, a['name']))
            continue
        cells = [cell_rows(r, f) for f in range(w // cell)]
        if not any(drawn for _, drawn in cells):
            undrawn.append((where, a['name']))
            continue
        n = a['frames']
        if n > len(cells):
            problems.add(where, f'{a["name"]} has {n} frame{"s" if n > 1 else ""}, so the sheet needs to be '
                                f'at least {n * cell} wide; it is {w}')
            continue
        for f, (_, drawn) in enumerate(cells):
            if f < n and not drawn:
                problems.add(where, f'{a["name"]} frame {f + 1} is empty')
            if f >= n and drawn:
                problems.add(where, f'{a["name"]} has a drawing in frame {f + 1}, but animations.json gives it '
                                    f'{n} frame{"s" if n > 1 else ""}')
        animations.append((a['name'], [rows for rows, _ in cells[:n]]))
    if not animations or animations[0][0] != 'idle':
        problems.add(where, 'the first row, idle, is the one drawing every creature needs')
        return None
    if len(palette) > len(ALPHABET):
        problems.add(where, f'uses {len(palette)} colours; a stage can use at most {len(ALPHABET)}')
    if all(ch == '.' for ch in animations[0][1][0][-1]):
        problems.add(where, 'the idle frame should stand on the bottom row, so every creature stands on the floor')
    return {'w': cell, 'h': cell, 'palette': palette, 'animations': animations}


def read_creatures(manifest, problems, undrawn):
    folder = ART / 'creatures'
    for entry in sorted(folder.iterdir()):
        if entry.name.startswith('.') or entry.name == 'animations.json':
            continue
        if not entry.is_dir() or entry.name not in manifest['species']:
            problems.add(f'art/creatures/{entry.name}', 'is not one of the species in animations.json')
            continue
        expected = {f'{entry.name}_{stage}.png' for stage in manifest['stages']}
        for f in sorted(entry.iterdir()):
            if f.name.startswith('.') or f.suffix.lower() in WORKING_FILES:
                continue
            if f.name not in expected:
                problems.add(f'art/creatures/{entry.name}/{f.name}',
                             f'is not a sheet this reads; they are named {entry.name}_<stage>.png, '
                             f'for the stages {", ".join(manifest["stages"])}')
    return {(s, t): read_creature(manifest, s, t, problems, undrawn)
            for s in manifest['species'] for t in manifest['stages']}


def read_pictures(problems):
    pictures = {}
    for group in ('room', 'effects'):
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
    return hashlib.sha256(json.dumps(model, sort_keys=True).encode()).hexdigest()[:16]


def swift_creatures(manifest, creatures, mark):
    out = [
        '// The creatures, generated by scripts/make-sprites.py from the sheets in art/creatures.',
        '// Do not edit this file: change a sheet, and run the script again.',
        f'// Art {mark}: the same art as the Android app\'s CreatureArt.kt when that says the same.',
        '',
        'extension Sprites {',
        '    /// Every creature at every stage.',
        '    public static let creatures: [String: [Stage: Sprite]] = [',
    ]
    for s in manifest['species']:
        stages = ', '.join(f'.{t}: {camel(s, t)}' for t in manifest['stages'])
        out.append(f'        "{s}": [{stages}],')
    out.append('    ]')
    for s in manifest['species']:
        for t in manifest['stages']:
            c = creatures[(s, t)]
            out += ['', f'    static let {camel(s, t)} = Sprite(',
                    f'        w: {c["w"]},', f'        h: {c["h"]},',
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
        '// The creatures, generated by scripts/make-sprites.py in the iOS repository, from the sheets',
        '// in its art/creatures. Do not edit this file: change a sheet there, and run the script again.',
        f'// Art {mark}: the same art as the iOS app\'s Sprites+Creatures.swift when that says the same.',
        '',
        'internal object CreatureArt {',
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
        '// art/room and art/effects. Do not edit this file: add or rename a picture there, and run',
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


def imageset_contents(name):
    contents = {
        'images': [{'filename': f'{name}.png', 'idiom': 'universal', 'scale': '1x'}],
        'info': {'author': OWNER, 'version': 1},
    }
    return (json.dumps(contents, indent=2, separators=(',', ' : ')) + '\n').encode()


def plan(manifest, creatures, pictures, android):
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
    return files, mark


def differs(path, data):
    if data is None:
        return path.exists()
    return not path.is_file() or path.read_bytes() != data


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--android', type=Path, help='the Android repository, to write its copy too')
    parser.add_argument('--check', action='store_true', help='change nothing; fail if anything is out of date')
    args = parser.parse_args()
    android = args.android.resolve() if args.android else None
    if android and not (android / 'core').is_dir():
        sys.exit(f'{args.android} does not look like the Android repository (it has no core/)')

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
            sheets = [w.rsplit('/', 1)[1] for w, a in undrawn if a == name]
            print(f'  {name}: {len(sheets)} sheet{"s" if len(sheets) > 1 else ""} — {", ".join(sheets)}')

    files, mark = plan(manifest, creatures, pictures, android)
    stale = [p for p, data in files.items() if differs(p, data)]

    def shown(p):
        for base, label in ((android, 'Android'), (ROOT, 'iOS')):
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
    print(f'{"Nothing to change" if not stale else "Done"}: {len(creatures)} creature sheets, {count} frames, '
          f'{len(pictures)} pictures — art {mark}.')
    if not android:
        print('The Android app was left alone; add --android <its folder> to bring it up to date too.')


if __name__ == '__main__':
    main()
