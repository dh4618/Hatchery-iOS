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
            .overlay(alignment: .top) { SceneSwitcher().padding(.top, 6) }
    }

    private func room(width: CGFloat, s: CGFloat, now: Date) -> some View {
        let game = world.game
        // The room on screen. One you no longer have (a sync from a phone that never bought
        // it) falls back to the living room.
        let scene = Scenes.scene(model.viewingScene).flatMap { game.ownsScene($0.id) ? $0 : nil } ?? Scenes.all[0]
        let living = scene.isLivingRoom
        let furnishing = game.furnishing
        // The nest, the carpet and the wallpaper are the living room's; every room has its own
        // decorations.
        let nest = living ? Catalogue.item(furnishing.slots["nest"]) : nil
        let wall = Catalogue.item(furnishing.slots["wallpaper"])
        // Eggs sit in the living room's nest; each room has the pets that live in it, no more
        // than it has space for at a time.
        let onFloor = Set(game.showing(scene.id, visit: model.roomVisit).map(\.id))
        let residents = game.residents.filter { $0.stage == .egg ? living : onFloor.contains($0.id) }
        let clutch = residents.filter { $0.stage == .egg }.sorted { $0.id < $1.id }
        let spots = Placement.clutchSpots(nest, clutch.count)
        let walkers = residents.filter { $0.stage != .egg }
        // Every hatched pet has the run of the floor, the carpet included: none is tied to a
        // piece of furniture, and choosing one moves nobody. Awake, each walks about it
        // (Roaming, below); one standing still (asleep, or with less motion) stands at a spot
        // that changes with every visit to the tab, as if it moved about while nobody was
        // looking.
        let roomW = Double(width / s)
        let area = Placement.playArea(nestAt: nest?.at, nestWidth: nest?.pieces.first?.w ?? 0, roomWidth: roomW)
        let placed = Placement.scattered(walkers.map(\.id), in: area,
                                         visit: model.roomVisit, keep: model.roomKeep)
        // Remembered, so a pet asleep next time stays here.
        model.roomSpots = Dictionary(uniqueKeysWithValues: placed.map { ($0.id, $0.x) })
        let lanes = Placement.lanes(for: placed.map(\.x))
        var floor: [String: (x: Double, top: Int)] = [:]
        for (i, spot) in placed.enumerated() {
            floor[spot.id] = (spot.x, lanes[i] == .back ? Room.backLane : Room.frontLane)
        }
        let floorSpots = floor
        let items = ((living ? Catalogue.slots.compactMap { furnishing.slots[$0] } : []) + furnishing.accessories)
            .compactMap { Catalogue.item($0) }.filter { $0.scene == scene.id }
        let shade = Color.black.opacity(palette.isDark ? 0.38 : 0.2)
        let pieces = items.flatMap { item in item.pieces.map { (item: item, piece: $0) } }
            .filter { !$0.piece.overNested || !clutch.isEmpty }
            .sorted { $0.piece.layer < $1.piece.layer }

        return ZStack(alignment: .topLeading) {
            if living {
                Wallpaper(name: wall?.themed == false ? wall!.id.replacingOccurrences(of: "-", with: "_") : model.theme.roomTile, s: s)
            } else {
                Backdrop(scene: scene, night: palette.isDark, s: s)
            }

            ForEach(Array(pieces.enumerated()), id: \.offset) { _, entry in
                ArtView(name: entry.piece.art, w: entry.piece.w, h: entry.piece.h, scale: s)
                    .position(x: CGFloat(entry.item.at ?? 0.5) * width,
                              y: CGFloat(entry.piece.y) * s + CGFloat(entry.piece.h) * s / 2)
                    .zIndex(Double(entry.piece.layer))
            }

            // A decoration just bought sparkles where it stands, once.
            if let new = model.arrived, !new.isRoom, let item = items.first(where: { $0.id == new.id }),
               let piece = item.pieces.first {
                ArrivalSparkles(reach: CGFloat(max(piece.w, piece.h)) * s / 2,
                                t: reduceMotion ? 0.3 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9)
                    .position(x: CGFloat(item.at ?? 0.5) * width,
                              y: CGFloat(piece.y) * s + CGFloat(piece.h) * s / 2)
                    .zIndex(150)
                    .allowsHitTesting(false)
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
                // Awake, it walks from spot to spot anywhere on the floor it has (Roaming in
                // HatcheryCore): the whole floor in a room with no nest, the part beside the
                // nest in the living room.
                let roams = walks(who)
                let place = roams
                    ? Self.roaming(who.id, now: now, area: area, roomWidth: roomW)
                    : spot(who, clutch: clutch, spots: spots, nest: nest, floor: floorSpots)
                let half = CGFloat(Room.sprite) / 2 * s
                // Its shadow follows its walk but not its bob, so it stays on the floor; an egg
                // sits in the nest's.
                if who.stage != .egg {
                    let sprite = Sprites.sprite(who.species, who.stage)
                    let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
                    let shadow = Shadows.pet(contentWidth: box.w, floats: Sprites.floating.contains(who.species))
                    let left: CGFloat = CGFloat(place.centre) * width - half + place.dx * s
                    let middle: CGFloat = CGFloat(box.x * 2 + box.w) * s / 2
                    let x: CGFloat = left + middle - CGFloat(shadow.width) * s / 2
                    let y: CGFloat = CGFloat(place.top) * s + CGFloat(box.y + box.h + shadow.drop - 1) * s
                    FloorOval(shadow: shadow, s: s, color: shade)
                        .offset(x: x, y: y)
                        .zIndex(Double(Layer.floor) + 0.5)
                }
                resident(who, s: s, now: now)
                    .offset(x: CGFloat(place.centre) * width - half + place.dx * s, y: CGFloat(place.top) * s)
                    .zIndex(place.depth)
                // Which one is on show, when there is a choice: a pointer that goes with it.
                if who.id == game.activeId, residents.count > 1, petted?.id != who.id {
                    pointer(over: who, at: place, width: width, s: s, now: now)
                }
            }
        }
        .frame(width: width, height: CGFloat(Room.baseHeight) * s, alignment: .topLeading)
        .clipped()
    }

    /// The pointer over the pet on show, bobbing just above its head, in front of everyone.
    private func pointer(over who: Resident, at place: Spot, width: CGFloat, s: CGFloat, now: Date) -> some View {
        let sprite = Sprites.sprite(who.species, who.stage)
        let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        let arrow = Sprites.pointer
        let asleep = model.petsSleep && Sleep.isAsleep(who.species, stage: who.stage, hour: model.hour)
        let left: CGFloat = CGFloat(place.centre) * width - CGFloat(Room.sprite) / 2 * s + place.dx * s
        let middle: CGFloat = left + CGFloat(box.x * 2 + box.w) * s / 2
        // Aside for the zzz of a pet asleep, which rises from the same place.
        let x: CGFloat = middle - CGFloat(arrow.w) * s / 2 - (asleep ? 5 * s : 0)
        let bob: CGFloat = reduceMotion ? 0 : PetMotion.hover(0, at: now.timeIntervalSinceReferenceDate)
        let y: CGFloat = (CGFloat(place.top + box.y - arrow.h - 3) + bob) * s
        return PixelView(sprite: arrow, size: CGFloat(arrow.w) * s, fit: .canvas)
            .offset(x: x, y: y)
            .zIndex(140)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
        return Spot(centre: centre, top: top, depth: Self.depth(top))
    }

    private func resident(_ who: Resident, s: CGFloat, now: Date) -> some View {
        let sprite = Sprites.sprite(who.species, who.stage)
        let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        // Asleep, with "Pets can sleep" on, in its sleeping hours (Sleep in HatcheryCore): it
        // stays where it stands, and a tap does nothing.
        let asleep = model.petsSleep && Sleep.isAsleep(who.species, stage: who.stage, hour: model.hour)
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
    }

    /// Whether it moves about: not an egg, an asleep pet, or with less motion.
    private func walks(_ who: Resident) -> Bool {
        let asleep = model.petsSleep && Sleep.isAsleep(who.species, stage: who.stage, hour: model.hour)
        return who.stage != .egg && !reduceMotion && !asleep
    }

    /// Where a pet walking about a room with no nest is now.
    private static func roaming(_ id: String, now: Date, area: (lo: Double, hi: Double), roomWidth: Double) -> Spot {
        let at = Roaming.at(id, t: now.timeIntervalSinceReferenceDate, in: area, roomWidth: roomWidth)
        return Spot(centre: at.x, top: at.top, depth: depth(at.top))
    }

    /// Further down the room is nearer: in front of whoever stands behind.
    private static func depth(_ top: Int) -> Double { Double(Layer.pets + max(0, top - Roaming.back)) }

    private func pet(_ id: String) {
        petted = (id, Date())
        petTask?.cancel()
        petTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(PetMotion.petted))
            if !Task.isCancelled { petted = nil }
        }
    }
}

/// The wall: one tile, repeated across the room's width.
/// A bought room's own scene: its wall over its floor, each 128 wide and repeated across
/// the room's width, the night drawing in the dark theme.
private struct Backdrop: View {
    let scene: RoomScene
    let night: Bool
    let s: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let tile = CGFloat(Room.baseWidth) * s
            let n = Int((proxy.size.width / tile).rounded(.up))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<n, id: \.self) { _ in
                        if let wall = scene.wallArt(night: night) { ArtView(name: wall, w: Room.baseWidth, h: Scenes.wallHeight, scale: s) }
                    }
                }
                HStack(spacing: 0) {
                    ForEach(0..<n, id: \.self) { _ in
                        if let floor = scene.floorArt(night: night) { ArtView(name: floor, w: Room.baseWidth, h: Scenes.floorHeight, scale: s) }
                    }
                }
            }
        }
    }
}

/// Which room is on screen, with the way to the others, over the top of the room: only
/// once there is more than one.
private struct SceneSwitcher: View {
    @Environment(\.world) private var world
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let scenes = world.game.scenes
        if scenes.count > 1 {
            let at = scenes.firstIndex { $0.id == model.viewingScene } ?? 0
            let scene = scenes[at]
            HStack(spacing: 2) {
                IconButton(symbol: "chevron.left", size: 13, label: lang.t("common.previous")) {
                    model.showRoom(scenes[(at + scenes.count - 1) % scenes.count].id)
                }
                // The room's name, and a dot for each room you have: where you are among them.
                VStack(spacing: 3) {
                    HStack(spacing: 5) {
                        Text(lang.t("scene.\(scene.id)"))
                            .font(palette.pixel(12, weight: .semibold))
                            .foregroundStyle(palette.ink)
                        // Just bought: "New", once.
                        if let new = model.arrived, new.isRoom, new.id == scene.id {
                            Text(lang.t("room.new"))
                                .font(palette.pixel(10, weight: .bold))
                                .foregroundStyle(palette.onAccent)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(palette.accent, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    HStack(spacing: 4) {
                        ForEach(scenes.indices, id: \.self) { i in
                            Circle().fill(i == at ? palette.ink : palette.line).frame(width: 5, height: 5)
                        }
                    }
                }
                .padding(.vertical, 4)
                IconButton(symbol: "chevron.right", size: 13, label: lang.t("common.next")) {
                    model.showRoom(scenes[(at + 1) % scenes.count].id)
                }
            }
            .padding(.horizontal, 2)
            .background(palette.surface.opacity(0.88), in: Capsule())
        }
    }
}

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
