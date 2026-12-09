import SwiftUI
import HatcheryStore

// The room: the wallpaper, every piece of furniture at its own depth, and everyone you
// have opened — eggs in the nest, creatures on the floor.
//
// Drawn on the 128×72 base-pixel canvas the art was made on, at a whole-number scale —
// 3 where the screen is wide enough for the whole scene, 2 below — and as wide as the
// screen, so the scene spreads rather than sitting in an island. Everything placed here
// comes from the catalogue in HatcheryCore: a new piece of furniture is an entry there
// and an image in the asset catalogue, not a change to this file.

struct RoomView: View {
    @Environment(\.world) private var world
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var petted: (id: String, at: Date)?
    @State private var petTask: Task<Void, Never>?
    @State private var width: CGFloat = 0

    var body: some View {
        let s: CGFloat = width >= 384 ? 3 : 2
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(Room.baseHeight) * s)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .topLeading) {
                if width > 0 {
                    TimelineView(.periodic(from: .now, by: reduceMotion ? 60 : 1.0 / 20)) { context in
                        room(width: width, s: s, now: context.date)
                    }
                }
            }
    }

    private func room(width: CGFloat, s: CGFloat, now: Date) -> some View {
        let game = world.game
        let furnishing = game.furnishing
        let nest = Catalogue.item(furnishing.slots["nest"])
        let wall = Catalogue.item(furnishing.slots["wallpaper"])
        let residents = game.residents
        let clutch = residents.filter { $0.stage == .egg }.sorted { $0.id < $1.id }
        let spots = Placement.clutchSpots(nest, clutch.count)
        let walkers = residents.filter { $0.stage != .egg }
        // Every hatched pet has the run of the floor, the carpet included: none is tied to a
        // piece of furniture, and choosing one moves nobody. Where each stands changes with
        // every visit to the tab, as if they moved about while nobody was looking.
        let roomW = Double(width / s)
        let placed = Placement.scattered(walkers.map(\.id),
                                         in: Placement.playArea(nestAt: nest?.at, nestWidth: nest?.pieces.first?.w ?? 0, roomWidth: roomW),
                                         visit: model.roomVisit, keep: model.roomKeep)
        // Remembered, so a pet asleep next time stays here.
        model.roomSpots = Dictionary(uniqueKeysWithValues: placed.map { ($0.id, $0.x) })
        let lanes = Placement.lanes(for: placed.map(\.x))
        var floor: [String: (x: Double, top: Int)] = [:]
        for (i, spot) in placed.enumerated() {
            floor[spot.id] = (spot.x, lanes[i] == .back ? Room.backLane : Room.frontLane)
        }
        let floorSpots = floor
        let items = (Catalogue.slots.compactMap { furnishing.slots[$0] } + furnishing.accessories).compactMap { Catalogue.item($0) }
        let shade = Color.black.opacity(palette.isDark ? 0.38 : 0.2)
        let pieces = items.flatMap { item in item.pieces.map { (item: item, piece: $0) } }
            .filter { !$0.piece.overNested || !clutch.isEmpty }
            .sorted { $0.piece.layer < $1.piece.layer }

        return ZStack(alignment: .topLeading) {
            Wallpaper(name: wall?.themed == false ? wall!.id.replacingOccurrences(of: "-", with: "_") : model.theme.roomTile, s: s)

            ForEach(Array(pieces.enumerated()), id: \.offset) { _, entry in
                ArtView(name: entry.piece.art, w: entry.piece.w, h: entry.piece.h, scale: s)
                    .position(x: CGFloat(entry.item.at ?? 0.5) * width,
                              y: CGFloat(entry.piece.y) * s + CGFloat(entry.piece.h) * s / 2)
                    .zIndex(Double(entry.piece.layer))
            }

            // Shadows on the floor (Shadows in HatcheryCore): under every piece that stands on
            // it, over the rug, under everything else.
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                if let found = Shadows.item(item) {
                    FloorOval(shadow: found.shadow, s: s, color: shade)
                        .offset(x: CGFloat(item.at ?? 0.5) * width - CGFloat(found.shadow.width) * s / 2,
                                y: CGFloat(found.feet - 1) * s)
                        .zIndex(Double(Layer.floor) + 0.5)
                }
            }

            // Siblings of the furniture, so one table of depths orders the lot: an egg goes
            // under the nest's near rim, and every pet stands in front of the furniture.
            ForEach(residents) { who in
                let place = spot(who, clutch: clutch, spots: spots, nest: nest, floor: floorSpots)
                let half = CGFloat(Room.sprite) / 2 * s
                // Its shadow follows its walk but not its bob, so it stays on the floor; an egg
                // sits in the nest's.
                if who.stage != .egg {
                    let sprite = Sprites.sprite(who.species, who.stage)
                    let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
                    let shadow = Shadows.pet(contentWidth: box.w, floats: Sprites.floating.contains(who.species))
                    let walk: CGSize = walkOffset(who, s: s, now: now)
                    let left: CGFloat = CGFloat(place.centre) * width - half + place.dx * s + walk.width
                    let middle: CGFloat = CGFloat(box.x * 2 + box.w) * s / 2
                    let x: CGFloat = left + middle - CGFloat(shadow.width) * s / 2
                    let y: CGFloat = CGFloat(place.top) * s + walk.height + CGFloat(box.y + box.h + shadow.drop - 1) * s
                    FloorOval(shadow: shadow, s: s, color: shade)
                        .offset(x: x, y: y)
                        .zIndex(Double(Layer.floor) + 0.5)
                }
                resident(who, s: s, now: now)
                    .offset(x: CGFloat(place.centre) * width - half + place.dx * s, y: CGFloat(place.top) * s)
                    .zIndex(place.depth)
            }

            if residents.isEmpty {
                Text(lang.t("game.habitatEmpty"))
                    .font(palette.mono(12, weight: .regular))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .frame(width: width, height: CGFloat(Room.baseHeight) * s)
                    .background(palette.bg.opacity(0.78))
                    .zIndex(100)
            }
        }
        .frame(width: width, height: CGFloat(Room.baseHeight) * s, alignment: .topLeading)
        .clipped()
    }

    private struct Spot {
        var centre: Double
        var dx: CGFloat = 0
        var top: Int
        var depth: Double
    }

    /// Where someone is, and how far forward. Eggs are in the nest, at their place in the
    /// clutch, under its near rim; everyone else is spread over the floor at alternating
    /// depths. On the floor, whoever stands
    /// further down the room is nearer, so they overlap the ones behind.
    private func spot(_ who: Resident, clutch: [Resident], spots: [ClutchSpot], nest: Item?,
                      floor: [String: (x: Double, top: Int)]) -> Spot {
        if who.stage == .egg, let nest {
            let seat = clutch.firstIndex { $0.id == who.id } ?? 0
            let dx = seat < spots.count ? spots[seat].dx : 0
            let dy = seat < spots.count ? spots[seat].dy : 0
            return Spot(centre: nest.at ?? 0.25, dx: CGFloat(dx), top: (nest.seatY ?? 37) + dy,
                        depth: Double(Layer.nested + seat))
        }
        let top: Int
        let centre: Double
        if let place = floor[who.id] {
            top = place.top
            centre = place.x
        } else {
            top = Room.frontLane
            centre = 0.5
        }
        // The furniture's front layer sits under every pet; the stack above it is by depth.
        return Spot(centre: centre, top: top, depth: Double(Layer.pets + max(0, top - Room.backLane)))
    }

    private func resident(_ who: Resident, s: CGFloat, now: Date) -> some View {
        let sprite = Sprites.sprite(who.species, who.stage)
        let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        // Asleep, with "Pets can sleep" on, in its sleeping hours (Sleep in HatcheryCore): it
        // stays where it stands, and a tap does nothing.
        let asleep = model.petsSleep && Sleep.isAsleep(who.species, stage: who.stage, hour: model.hour)
        let wander = walkOffset(who, s: s, now: now)
        let name = world.creatureName(who.species, lang)
        return ZStack(alignment: .topLeading) {
            PetView(sprite: sprite, size: CGFloat(sprite.w) * s, seed: who.seed, isEgg: who.stage == .egg,
                    floats: Sprites.floating.contains(who.species),
                    pettedAt: petted?.id == who.id ? petted?.at : nil, asleep: asleep, now: now)
                .allowsHitTesting(false)
            // What a tap lands on: the pixels it draws, not the empty corners of its
            // canvas — in the nest the eggs' boxes overlap almost completely.
            Color.clear
                .frame(width: CGFloat(box.w) * s, height: CGFloat(box.h) * s)
                .contentShape(Rectangle())
                .offset(x: CGFloat(box.x) * s, y: CGFloat(box.y) * s)
                .onTapGesture { if !asleep { pet(who.id) } }
                .accessibilityElement()
                .accessibilityLabel(lang.t(asleep ? "game.asleepAria" : "game.petAria", ["name": name]))
                .accessibilityAddTraits(asleep ? [] : .isButton)
        }
        .frame(width: CGFloat(sprite.w) * s, height: CGFloat(sprite.h) * s, alignment: .topLeading)
        .offset(x: wander.width, y: wander.height)
    }

    /// Where its walk has taken it: nowhere for an egg, an asleep pet, or with less motion.
    private func walkOffset(_ who: Resident, s: CGFloat, now: Date) -> CGSize {
        let asleep = model.petsSleep && Sleep.isAsleep(who.species, stage: who.stage, hour: model.hour)
        let walks = who.stage != .egg && !reduceMotion && !asleep
        return walks ? Self.wander(who.seed, s: s, at: now.timeIntervalSinceReferenceDate) : .zero
    }

    private func pet(_ id: String) {
        petted = (id, Date())
        petTask?.cancel()
        petTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(PetMotion.petted))
            if !Task.isCancelled { petted = nil }
        }
    }

    /// A gentle sway rather than a stroll: far enough to read as alive, short enough that
    /// a pet does not walk into its neighbour or off the edge of the room. Six held steps
    /// between each of the four marks.
    static func wander(_ seed: UInt32, s: CGFloat, at t: TimeInterval) -> CGSize {
        let duration = 7 + PetMotion.seconds(seed, 3, mod: 81)
        let delay = PetMotion.seconds(seed, 4, mod: 150)
        let sway = UInt32(Room.walkSwayMax - Room.walkSwayMin + 1)
        let drift = CGFloat(Room.walkSwayMin + Int(Seeds.at(seed, 5) % sway)) / 100 * CGFloat(Room.sprite) * s
        let marks: [CGSize] = [
            .zero,
            CGSize(width: drift, height: -2 * s),
            CGSize(width: drift * 0.4, height: 1 * s),
            CGSize(width: drift * -0.7, height: -1 * s),
            .zero,
        ]
        let p = PetMotion.phase(t, duration: duration, delay: delay) * 4
        let i = min(3, Int(p))
        let step = (CGFloat(p - Double(i)) * 6).rounded(.down) / 6
        let a = marks[i], b = marks[i + 1]
        return CGSize(width: a.width + (b.width - a.width) * step, height: a.height + (b.height - a.height) * step)
    }
}

/// The wall: one tile, repeated across the room's width.
private struct Wallpaper: View {
    let name: String
    let s: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let tile = CGFloat(Room.tileWidth) * s
            HStack(spacing: 0) {
                ForEach(0..<Int((proxy.size.width / tile).rounded(.up)), id: \.self) { _ in
                    ArtView(name: name, w: Room.tileWidth, h: Room.baseHeight, scale: s)
                }
            }
        }
    }
}

/// A shadow on the floor: its three rows of base pixels, drawn flat in the shadow colour.
private struct FloorOval: View {
    let shadow: FloorShadow
    let s: CGFloat
    let color: Color

    var body: some View {
        Canvas { context, _ in
            for (i, w) in shadow.rows.enumerated() {
                let rect = CGRect(x: CGFloat(shadow.width - w) / 2 * s, y: CGFloat(i) * s, width: CGFloat(w) * s, height: s)
                context.fill(Path(rect), with: .color(color.opacity(shadow.strength)))
            }
        }
        .frame(width: CGFloat(shadow.width) * s, height: CGFloat(shadow.rows.count) * s)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
