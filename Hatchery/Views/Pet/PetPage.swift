import SwiftUI
import HatcheryStore

/// Where completed tasks turn into something: the room, the one you are feeding, what you
/// own, and every picture collected. It only ever reads the task log; nothing in here can
/// tick a task, which keeps the report and the streak honest while this sits on top.
struct PetPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var tada: Tada?
    @State private var peek = Peek()
    private static let top = "top"
    private static let collection = "collection"

    struct Tada: Equatable {
        var species: String
        var stage: Stage
        var at: Date
    }

    var body: some View {
        let stages = Dictionary(world.game.collection.map { ($0.id, $0.stage) }, uniquingKeysWith: { a, _ in a })
        TabScaffold {
            // Stays put while the rest scrolls under it: whoever you tap below, you see up here.
            RoomView()
            ScrollViewReader { page in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        RoomStatus()
                        // Clear of the room, whether or not the line above is there.
                        Color.clear.frame(height: 16)
                        BoxCard().padding(.horizontal, 20).padding(.bottom, 16)
                        MovedNote().padding(.horizontal, 20).padding(.bottom, 16)
                        PetNote().padding(.horizontal, 20).padding(.bottom, 16)
                        VStack(alignment: .leading, spacing: 0) {
                            FieldLabel(text: lang.t("game.raising")).padding(.top, 2).padding(.bottom, 6)
                            FeedingCard()
                            FieldLabel(text: lang.t("game.collection")).padding(.top, 20).padding(.bottom, 6).id(Self.collection)
                            CollectionGrid(peek: $peek)
                            FieldLabel(text: lang.t("game.album")).padding(.top, 20).padding(.bottom, 6)
                            AlbumList()
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 30)
                    .id(Self.top)
                }
                .coordinateSpace(.named(Peek.space))
                // Up to the Feeding card, at once rather than gliding: a hatching or an opened box
                // covers the page meanwhile, and is gone to show the pet on show there and in its room.
                .onChange(of: model.roomCalls) { page.scrollTo(Self.top, anchor: .top) }
                .onAppear { if model.showCollection { page.scrollTo(Self.collection, anchor: .top) } }
            }
        }
        // A tap anywhere closes a pet's hint, and still does whatever else it does. Judged just
        // after, so that a tap on another greyed-out pet has moved the hint there by then.
        .simultaneousGesture(TapGesture().onEnded {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(50))
                if Date().timeIntervalSince(peek.tapped) > 0.3 { peek.unmet = nil }
            }
        }, including: peek.unmet == nil ? .subviews : .all)
        .overlay {
            if let unboxed = model.unboxed {
                UnboxView(unboxed: unboxed) { model.unboxed = nil }
                    .id(unboxed.id)
                    .transition(.opacity)
            } else if let tada {
                TadaView(tada: tada) { self.tada = nil }
                    .transition(.opacity)
            }
        }
        // Pets a room can't fit move first, to rooms with space; then the tab opens on the room
        // something just bought is in, or else the one the pet on show lives in.
        .onAppear {
            model.settleRooms()
            if !model.showUnseen(), let game = try? model.world().game, let id = game.activeId {
                model.viewingScene = game.homeOf(id)
            }
            model.showBox()
        }
        .sheet(isPresented: Binding(get: { model.noRoomToHatch }, set: { model.noRoomToHatch = $0 })) {
            NoRoomSheet()
                .ambient(model: model, world: world, palette: palette, lang: lang)
                .presentationDetents([.height(210)])
        }
        // Watches every entry's stage, not only the one on show, so it does not quietly
        // depend on feeding growing only that one.
        .onChange(of: stages) { before, after in
            for (id, stage) in after where before[id] != nil && before[id] != stage {
                guard let species = world.game.collection.first(where: { $0.id == id })?.species else { continue }
                let shown = Tada(species: species, stage: stage, at: Date())
                tada = shown
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2.2))
                    if tada == shown { tada = nil }
                }
                return
            }
        }
    }
}

/// The blind boxes still shut, first on the page and nowhere else until they are opened, one at
/// a time, the first bought first.
private struct BoxCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let boxes = world.game.eggs.filter { $0.species == nil }
        if let next = boxes.first {
            HStack(spacing: 14) {
                EggBoxView(height: 72)
                VStack(alignment: .leading, spacing: 2) {
                    Text(boxes.count == 1 ? lang.t("box.one") : lang.t("box.many", ["n": "\(boxes.count)"]))
                        .font(palette.pixel(17, weight: .semibold))
                        .foregroundStyle(palette.ink)
                    Text(lang.t("box.inside")).font(palette.ui(12)).foregroundStyle(palette.muted)
                }
                Spacer(minLength: 0)
                Button(lang.t("game.open")) { model.open(next.id) }
                    .buttonStyle(FilledButtonStyle(size: 15, pixel: true))
            }
            .pixelCard(on: true, padding: 14)
        }
    }
}

/// Under the room, once there is more than one: how many of its spaces are taken. A room can
/// hold more than it has space for (a living room from before rooms, or two hatcheries
/// joined) when no other room has space: then they take turns on the floor, and the way to
/// another room is the store.
private struct RoomStatus: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        let scene = Scenes.scene(model.viewingScene).flatMap { game.ownsScene($0.id) ? $0 : nil } ?? Scenes.all[0]
        let n = game.livingIn(scene.id).count
        let counts = ["n": "\(n)", "cap": "\(Scenes.capacity)"]
        if n > Scenes.capacity {
            Button { model.tab = .store } label: {
                HStack {
                    Text(lang.t("game.overfull", counts)).foregroundStyle(palette.muted)
                    Spacer()
                    Text(lang.t("tab.store") + " ›").fontWeight(.semibold).foregroundStyle(palette.accent)
                }
                .font(palette.ui(13))
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else if game.scenes.count > 1 {
            Text(lang.t("game.spaces", counts))
                .font(palette.ui(13))
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
    }
}

/// "Blip moved to the Garden, where there's more room.": after `settleRooms` moved someone.
private struct MovedNote: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if let moves = model.moved, let firstMove = moves.first {
            let rows = Dictionary(world.game.collection.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let first = rows[firstMove.id]
            HStack(alignment: .top, spacing: 12) {
                if let species = first?.species, let stage = first?.stage {
                    PixelView(sprite: Sprites.sprite(species, stage), size: 40)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(text(moves, rows: rows)).font(palette.ui(15)).foregroundStyle(palette.ink)
                    HStack(spacing: 8) {
                        Button(lang.t("moved.go")) {
                            model.showRoom(firstMove.to)
                            model.moved = nil
                        }
                        .buttonStyle(FilledButtonStyle(size: 13))
                        Button(lang.t("moved.ok")) { model.moved = nil }
                            .buttonStyle(QuietButtonStyle())
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func text(_ moves: [Game.Move], rows: [String: Owned]) -> String {
        var rooms: [String] = []
        var names: [String: [String]] = [:]
        for move in moves {
            if names[move.to] == nil { rooms.append(move.to) }
            names[move.to, default: []].append(world.creatureName(rows[move.id]?.species, lang))
        }
        return rooms.map { room in
            let here = names[room] ?? []
            let place = lang.t("scene.\(room)")
            if here.count == 1 { return lang.t("moved.one", ["name": here[0], "room": place]) }
            let list = here.dropLast().joined(separator: lang.t("moved.comma")) + lang.t("moved.and") + (here.last ?? "")
            return lang.t("moved.many", ["names": list, "room": place])
        }.joined(separator: " ")
    }
}

/// An egg about to hatch with every room full: it can't until there is space, and the way to a
/// new room is the store.
private struct NoRoomSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(lang.t("hatch.noRoomTitle")).font(palette.ui(18, weight: .semibold)).foregroundStyle(palette.ink)
            Text(lang.t("hatch.noRoomBody")).font(palette.ui(14)).foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Spacer()
                Button(lang.t("common.cancel")) { model.noRoomToHatch = false }
                    .foregroundStyle(palette.muted)
                Button(lang.t("hatch.toStore")) {
                    model.noRoomToHatch = false
                    model.tab = .store
                }
                .fontWeight(.semibold)
                .foregroundStyle(palette.accent)
            }
            .font(palette.ui(15))
            .padding(.top, 6)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(palette.bg.ignoresSafeArea())
    }
}

/// Where the pet on show lives, and the way to move it to another room with space: only once
/// there is more than one room.
private struct LivesIn: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        if game.scenes.count > 1 {
            let home = game.homeOf(id)
            Menu {
                ForEach(game.scenes) { scene in
                    let here = scene.id == home
                    let full = !here && !game.hasSpace(scene.id)
                    Button {
                        if !here { model.move(to: scene.id) }
                    } label: {
                        if here {
                            Label(lang.t("scene.\(scene.id)"), systemImage: "checkmark")
                        } else {
                            Text(lang.t("scene.\(scene.id)") + (full ? " · " + lang.t("game.full") : ""))
                        }
                    }
                    .disabled(full)
                }
            } label: {
                HStack(spacing: 4) {
                    Text(lang.t("game.livesIn")).foregroundStyle(palette.muted)
                    Text(lang.t("scene.\(home)")).fontWeight(.semibold).foregroundStyle(palette.accent)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accent)
                }
                .font(palette.ui(12))
            }
            .padding(.top, 4)
        }
    }
}

private struct FeedingCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        if let active = game.activeEntry, let species = active.species {
            let tier = Tier.of(species)
            let stage = Game.stage(active.progress, tier: tier, species: active.species)
            let step = Game.nextStage(active.progress, tier: tier, species: active.species)
            let balance = world.balance
            let canFeed = step != nil && balance >= Game.feedCost
            HStack(spacing: 14) {
                LivePet(sprite: Sprites.sprite(species, stage), size: 96, seed: Seeds.fromId(active.id), isEgg: stage == .egg,
                        floats: Sprites.floating.contains(species))
                    .accessibilityLabel(world.creatureName(species, lang))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(world.creatureName(species, lang)).font(palette.pixel(17, weight: .semibold)).foregroundStyle(palette.ink)
                        TierBadge(tier: tier, size: 14)
                    }
                    Text(lang.t("stage.\(stage.rawValue)")).font(palette.pixel(12)).foregroundStyle(palette.accent).padding(.top, 1)
                    if stage != .egg { LivesIn(id: active.id) }
                    // Every pet's card is the same size, whatever it shows, so choosing another
                    // pet never moves what is under it: two lines are kept for the line about
                    // the pet, and room for the bar and the button once it is fully grown.
                    //
                    // A line about the pet, once it has hatched: an opened egg is not named
                    // yet, and this would name it. A pet drawn without one has none.
                    let about = stage != .egg ? lang.maybe("about.\(species)") : nil
                    Text(about ?? " ").font(palette.ui(12)).foregroundStyle(palette.muted)
                        .lineLimit(2, reservesSpace: true)
                        .padding(.top, 4)
                        .accessibilityHidden(about == nil)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.line)
                            Capsule().fill(palette.accent)
                                .frame(width: proxy.size.width * CGFloat(step?.done ?? 0) / CGFloat(max(1, step?.need ?? 1)))
                        }
                    }
                    .frame(height: 6)
                    .padding(.top, 8)
                    .opacity(step == nil ? 0 : 1)
                    Group {
                        if let step {
                            Text(lang.t("game.toNext", ["done": "\(step.done)", "need": "\(step.need)", "stage": lang.t("stage.\(step.into.rawValue)")]))
                        } else {
                            Text(lang.t("game.fullyGrown"))
                        }
                    }
                    .font(palette.ui(12)).foregroundStyle(palette.muted).padding(.top, 5)
                    // An egg is not fed, it is hatched: same star, same step, the right verb.
                    Button { model.feed() } label: {
                        HStack(spacing: 5) {
                            Text(lang.t(stage == .egg ? "game.hatch" : "game.feed"))
                            StarPrice(amount: Game.feedCost, tint: palette.onAccentHex)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FilledButtonStyle(size: 14, pixel: true))
                    .disabled(!canFeed)
                    .padding(.top, 10)
                    .opacity(step == nil ? 0 : 1)
                    .accessibilityHidden(step == nil)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .tierCard(tier, padding: 14)
        } else {
            EmptyNote(text: lang.t("game.nothingRaising"))
        }
    }
}

private struct CollectionGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Binding var peek: Peek

    var body: some View {
        let game = world.game
        // What is still in its blind box is not here yet: it has a card of its own (BoxCard).
        let rows = game.collection.filter { $0.species != nil }
        if !rows.isEmpty {
            Hint(text: lang.t("game.collectionHint")).padding(.bottom, 8)
        }
        // An earned egg with no space for it yet. It arrives, with its popup, when a hatch
        // makes room.
        if world.gift != nil && !world.giftFits {
            Text(lang.t("gift.doorstep"))
                .font(palette.ui(13, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 10)
        }
        // Every card is a square, whatever is under its picture — a tier, a name or nothing — so the grid reads as a grid; the picture and what is under it sit
        // together in the middle.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(rows) { row in
                if let species = row.species {
                    // The card is the button: tapping a pet puts it on show.
                    let on = game.activeId == row.id
                    Button { model.select(row.id) } label: {
                        VStack(spacing: 3) {
                            PixelView(sprite: Sprites.sprite(species, row.stage), size: 56, fit: .canvas)
                            // Rarity shows as soon as the egg is opened, before the name does.
                            if let tier = row.tier { TierBadge(tier: tier) }
                            // Fully grown, it has earned its name, and the card shows it.
                            if Game.isFullyGrown(row.progress, tier: row.tier ?? .common, species: row.species) {
                                Text(world.creatureName(species, lang)).font(palette.pixel(12, weight: .semibold)).foregroundStyle(palette.muted)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .tierCard(row.tier, on: on)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(world.creatureName(species, lang)) · \(lang.t("tier.\((row.tier ?? .common).rawValue)")) · \(lang.t("stage.\(row.stage.rawValue)"))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // Every pet not yet met, greyed out: its shape and nothing else. Tapping one says
            // only what it would take to meet it, in a bubble over its card.
            ForEach(world.dex, id: \.species) { unmet in
                Button { peek.tap(unmet) } label: {
                    PixelView(sprite: Sprites.sprite(unmet.species, .adult).silhouette, size: 56, fit: .canvas, tint: palette.mutedHex)
                        .opacity(0.45)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .pixelCard()
                        .overlay { if peek.unmet?.species == unmet.species { PixelFrame().fill(palette.muted) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .anchorPreference(key: PeekedCard.self, value: .bounds) { peek.unmet?.species == unmet.species ? $0 : nil }
                .accessibilityLabel(lang.t("dex.unknown"))
                .accessibilityValue(peek.unmet?.species == unmet.species ? hint(unmet) : "")
            }
        }
        .overlayPreferenceValue(PeekedCard.self) { card in
            GeometryReader { grid in
                let y: CGFloat = grid.frame(in: .named(Peek.space)).minY
                ZStack(alignment: .topLeading) {
                    if let unmet = peek.unmet, let card {
                        HintBubble(text: hint(unmet), card: grid[card], top: -y) { peek.unmet = nil }
                            .id(unmet.species)
                            .transition(.opacity)
                            // Scrolling closes it.
                            .onChange(of: y) { if !model.holdHint { peek.unmet = nil } }
                    }
                }
                .animation(.easeOut(duration: 0.15), value: peek.unmet?.species)
            }
        }
        // Over what comes after the grid, when a bubble is under the last row.
        .zIndex(1)
        .task(id: peek) {
            guard peek.unmet != nil, !model.holdHint else { return }
            try? await Task.sleep(for: .seconds(Peek.shown))
            if !Task.isCancelled { peek.unmet = nil }
        }
        .onAppear { if model.holdHint { peek.unmet = world.dex.first { $0.from != nil } } }
    }

    /// What it would take to meet it: a hint, for a pet from a hidden achievement.
    private func hint(_ unmet: Achievements.Unmet) -> String {
        lang.t(unmet.from.map { "hint.\($0)" } ?? "dex.fromEgg")
    }
}

private struct AlbumList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        let album = game.album
        if album.isEmpty {
            EmptyNote(text: lang.t("game.albumEmpty"))
        } else {
            // Says which of the two modes the icon is in, so "nothing is ringed" reads as
            // "the plain egg" rather than as nothing having been set.
            Hint(text: lang.t(game.icon != nil ? "game.pinHint" : "game.following"))
            ForEach(album, id: \.species) { row in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(world.creatureName(row.species, lang)).font(palette.pixel(13, weight: .semibold)).foregroundStyle(palette.muted)
                        TierBadge(tier: row.tier, size: 14)
                    }
                    HStack(spacing: 10) {
                        ForEach(row.stages, id: \.self) { stage in
                            let pinned = game.isPinned(row.species, stage)
                            // Tapping the pinned picture again clears it, or the plain egg
                            // would be unreachable once anything was pinned.
                            Button {
                                if pinned { model.unpin() } else { model.pin(row.species, stage) }
                            } label: {
                                PixelView(sprite: Sprites.sprite(row.species, stage), size: 48, fit: .canvas)
                                    .pixelCard(on: pinned, padding: 8)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(world.creatureName(row.species, lang)) · \(lang.t("stage.\(stage.rawValue)"))")
                            .accessibilityAddTraits(pinned ? .isSelected : [])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .hairline()
            }
        }
    }
}

/// A stage change, over the page for two seconds: the thing the stars were for. Hatching
/// shows both the animal and its name here, for the first time.
private struct TadaView: View {
    let tada: PetPage.Tada
    let close: () -> Void
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: tada.at, by: 1.0 / 20)) { context in
            let e = reduceMotion ? 10 : context.date.timeIntervalSince(tada.at)
            VStack(spacing: 0) {
                ZStack {
                    ForEach(0..<8, id: \.self) { i in
                        let spark = Self.spark(e)
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 6, height: 6)
                            .scaleEffect(spark.scale)
                            .offset(y: spark.y)
                            .rotationEffect(.degrees(Double(i) * 45))
                            .opacity(spark.opacity)
                    }
                    // On a card dressed for its tier, so a rare hatch looks the part.
                    PixelView(sprite: Sprites.sprite(tada.species, tada.stage), size: 96)
                        .padding(14)
                        .tierCard(Tier.of(tada.species))
                }
                .frame(width: 128, height: 128)
                .scaleEffect(Self.pop(e))
                Text(lang.t("game.tada"))
                    .font(palette.pixel(32, weight: .bold))
                    .foregroundStyle(palette.accent)
                    .padding(.top, 12)
                    .scaleEffect(Self.word(e).scale)
                    .opacity(Self.word(e).opacity)
                // Just the name: the moment is meeting it, not reading its stage or tier, which
                // the Feeding card and the collection already say.
                Text(world.creatureName(tada.species, lang)).font(palette.pixel(18, weight: .semibold)).foregroundStyle(palette.ink).padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.bg.opacity(0.76))
            .contentShape(Rectangle())
            .onTapGesture(perform: close)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // Held frames, as the prototype's keyframes: each value holds until the next mark.

    static func pop(_ e: TimeInterval) -> CGFloat {
        let p = e / 0.55
        if p < 0.22 { return 0.4 }
        if p < 0.45 { return 1.18 }
        if p < 0.70 { return 0.94 }
        return 1
    }

    static func word(_ e: TimeInterval) -> (scale: CGFloat, opacity: Double) {
        let p = e / 0.5
        if p < 0.34 { return (0.6, 0) }
        if p < 0.62 { return (1.12, 1) }
        return (1, 1)
    }

    static func spark(_ e: TimeInterval) -> (y: CGFloat, scale: CGFloat, opacity: Double) {
        let p = e / 0.7
        if p < 0.14 { return (-20, 1, 0) }
        if p < 0.42 { return (-52, 1, 1) }
        if p < 0.70 { return (-80, 1, 1) }
        if p < 1 { return (-98, 0.5, 1) }
        return (-110, 0.5, 0)
    }
}

/// A blind box opened: it shakes, and a foil bag slides out and waits. A tap or a swipe tears
/// it, and the egg inside jumps clear, with its rarity, and hovers until another tap closes it.
private struct UnboxView: View {
    let unboxed: AppModel.Unboxed
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tier = Tier.of(unboxed.species)
        let line = lang.t("box.reveal", ["tier": lang.t("tier.\(tier.rawValue)")])
        // Six points to a pixel: whole on every screen.
        let u: CGFloat = 6
        TimelineView(.animation) { context in
            // With less motion there is nothing to play: the egg, at once and still.
            let torn = reduceMotion ? Unboxing.tearing : unboxed.tornAt.map { context.date.timeIntervalSince($0) }
            let played = context.date.timeIntervalSince(unboxed.at)
            let told = (torn ?? 0) >= Unboxing.tearing
            let sealed = torn == nil && played >= Unboxing.sealed
            let frame = Unboxing.frame(played: played, torn: torn)
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    ArtFrame(name: "unbox_back", w: 48, h: 58, frames: 13, frame: frame, scale: u)
                    if let egg = Unboxing.egg[frame] {
                        PixelView(sprite: Sprites.sprite(unboxed.species, .egg), size: 24 * u, fit: .canvas)
                            .offset(x: egg.x * u, y: egg.y * u)
                    }
                    ArtFrame(name: "unbox_front", w: 48, h: 58, frames: 13, frame: frame, scale: u)
                }
                ZStack(alignment: .top) {
                    Text(lang.t("box.tear")).font(palette.pixel(20, weight: .semibold)).foregroundStyle(palette.ink)
                        .opacity(sealed ? 1 : 0)
                    VStack(spacing: 6) {
                        Text(line).font(palette.pixel(28, weight: .bold)).foregroundStyle(palette.accent)
                        TierBadge(tier: tier, size: 14)
                        Text(lang.t("box.nest")).font(palette.ui(15)).foregroundStyle(palette.ink).padding(.top, 2)
                    }
                    .opacity(told ? 1 : 0)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.bg.opacity(0.96))
            .contentShape(Rectangle())
            .onTapGesture {
                if told { close() } else if sealed { tear() } else if torn == nil {
                    // Still in the box: on to the bag.
                    model.unboxed?.at = Date().addingTimeInterval(-Unboxing.sealed)
                }
            }
            .gesture(DragGesture(minimumDistance: 16).onChanged { _ in if sealed { tear() } })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told ? "\(line) \(lang.t("box.nest"))" : lang.t("box.tear"))
            .accessibilityAddTraits(.isButton)
        }
        // Felt as it tears.
        .sensoryFeedback(.impact(weight: .medium), trigger: unboxed.tornAt)
    }

    private func tear() {
        if model.unboxed?.tornAt == nil { model.unboxed?.tornAt = Date() }
    }
}

/// The opening's frames (art/box): how long each is held, and where the egg is in it, in
/// pixels of the art, once it shows.
private enum Unboxing {
    /// Frames 0 to 4, once: the box, until the bag is out of it. 5 is the bag, sealed.
    static let box: [TimeInterval] = [0.2, 0.07, 0.07, 0.11, 0.14]
    /// Frames 6 to 10, once: the tear, and the egg jumping clear. 11 and 12 then take turns.
    static let tear: [TimeInterval] = [0.09, 0.09, 0.1, 0.09, 0.14]
    static let hover: TimeInterval = 0.45
    static let sealed = box.reduce(0, +)
    static let tearing = tear.reduce(0, +)
    static let egg: [Int: (x: CGFloat, y: CGFloat)] = [8: (12, 15), 9: (12, 11), 10: (12, 3), 11: (12, 7), 12: (12, 6)]

    static func frame(played: TimeInterval, torn: TimeInterval?) -> Int {
        guard let torn else { return at(played, in: box) ?? 5 }
        return at(torn, in: tear).map { 6 + $0 } ?? 11 + Int((torn - tearing) / hover) % 2
    }

    /// Which of these it is `e` seconds in; nil once they have all played.
    private static func at(_ e: TimeInterval, in holds: [TimeInterval]) -> Int? {
        var end = 0.0
        for (i, held) in holds.enumerated() {
            end += held
            if e < end { return i }
        }
        return nil
    }
}

/// A pet's rarity: one sparkle for Common, two for Rare, three for Legendary. Common is
/// quiet, in the muted ink; the rarer ones take the accent. The word is the accessibility
/// label, and `withName` writes it out too, for the hatch card.
struct TierBadge: View {
    let tier: Tier
    var size: CGFloat = 7
    var withName = false
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let tint = tier == .common ? palette.mutedHex : palette.accentHex
        HStack(spacing: 2) {
            ForEach(0..<tier.sparkles, id: \.self) { _ in PixelView(sprite: Sprites.sparkle, size: size, tint: tint) }
            if withName {
                Text(lang.t("tier.\(tier.rawValue)"))
                    .font(palette.ui(12, weight: .semibold))
                    .foregroundStyle(tier == .common ? palette.muted : palette.accent)
                    .padding(.leading, 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lang.t("tier.\(tier.rawValue)"))
    }
}
