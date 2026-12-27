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
    private static let room = "room"

    struct Tada: Equatable {
        var species: String
        var stage: Stage
        var at: Date
    }

    var body: some View {
        let stages = Dictionary(world.game.collection.map { ($0.id, $0.stage) }, uniquingKeysWith: { a, _ in a })
        TabScaffold {
            ScrollViewReader { page in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        RoomView().id(Self.room)
                        RoomStatus()
                        // Clear of the room, whether or not the line under it is there.
                        Color.clear.frame(height: 16)
                        MovedNote().padding(.horizontal, 20).padding(.bottom, 16)
                        PetNote().padding(.horizontal, 20).padding(.bottom, 16)
                        VStack(alignment: .leading, spacing: 0) {
                            FieldLabel(text: lang.t("game.raising")).padding(.top, 2).padding(.bottom, 6)
                            FeedingCard()
                            FieldLabel(text: lang.t("game.collection")).padding(.top, 20).padding(.bottom, 6)
                            CollectionGrid()
                            FieldLabel(text: lang.t("game.album")).padding(.top, 20).padding(.bottom, 6)
                            AlbumList()
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 30)
                }
                // At once, not gliding: a hatching or an opened box covers the page meanwhile, and
                // is gone to show the pet in its room.
                .onChange(of: model.roomCalls) { page.scrollTo(Self.room, anchor: .top) }
            }
        }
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
    /// The greyed-out pet whose card is open, if any.
    @State private var peek: Achievements.Unmet?

    var body: some View {
        let game = world.game
        let rows = game.collection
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
        // Every card is a square, whatever is under its picture — a tier, "Fully grown", an Open
        // button or nothing — so the grid reads as a grid; the picture and what is under it sit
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
                } else {
                    // Holds the Open button, so it is a plain card: a button inside a button
                    // is not a thing.
                    VStack(spacing: 3) {
                        PixelView(sprite: Sprites.blindBox, size: 56, fit: .canvas)
                        Button { model.open(row.id) } label: {
                            Label(lang.t("game.open"), systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .pixelCard()
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(lang.t("game.unopened"))
                }
            }
            // Every pet not yet met, greyed out: its shape and nothing else. Tapping one says
            // only what it would take to meet it — for a pet from a hidden achievement, a hint.
            ForEach(world.dex, id: \.species) { unmet in
                Button { peek = unmet } label: {
                    PixelView(sprite: Sprites.sprite(unmet.species, .adult).silhouette, size: 56, fit: .canvas, tint: palette.mutedHex)
                        .opacity(0.45)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .pixelCard()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("dex.unknown"))
            }
        }
        .sheet(isPresented: Binding(get: { peek != nil }, set: { if !$0 { peek = nil } })) {
            if let unmet = peek {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        PixelView(sprite: Sprites.sprite(unmet.species, .adult).silhouette, size: 72, fit: .canvas, tint: palette.mutedHex)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(lang.t("game.unknownName")).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink)
                            Text(lang.t(unmet.from.map { "hint.\($0)" } ?? "dex.fromEgg"))
                                .font(palette.ui(14)).foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button { peek = nil } label: {
                        Text(lang.t("common.close")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                .padding(20)
                .presentationDetents([.height(200)])
                .presentationBackground(palette.surface)
            }
        }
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

/// A blind box opened: it shakes, its lid flies off, and the egg inside rises out, with its
/// rarity. A tap while it plays skips to the egg; one after that closes it, and so does time.
private struct UnboxView: View {
    let unboxed: AppModel.Unboxed
    let close: () -> Void
    @State private var skipped = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tier = Tier.of(unboxed.species)
        let line = lang.t("box.reveal", ["tier": lang.t("tier.\(tier.rawValue)")])
        // Six points to a pixel: whole on every screen.
        let u: CGFloat = 6
        let side = u * 24
        TimelineView(.periodic(from: unboxed.at, by: 1.0 / 20)) { context in
            let e = reduceMotion || skipped ? 10 : context.date.timeIntervalSince(unboxed.at)
            let lid = Unboxing.lid(e)
            let shake = Unboxing.shake(e)
            VStack(spacing: 0) {
                ZStack {
                    ForEach(0..<8, id: \.self) { i in
                        let spark = TadaView.spark(e - Unboxing.opens)
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: u, height: u)
                            .scaleEffect(spark.scale)
                            .offset(y: spark.y * 1.2)
                            .rotationEffect(.degrees(Double(i) * 45 + 22.5))
                            .opacity(spark.opacity)
                    }
                    Group {
                        PixelView(sprite: Sprites.boxBack, size: side, fit: .canvas)
                        // In the box until it opens: its top would show over the lid.
                        PixelView(sprite: Sprites.sprite(unboxed.species, .egg), size: side, fit: .canvas)
                            .offset(y: Unboxing.rise(e) * u)
                            .opacity(e < Unboxing.opens ? 0 : 1)
                        PixelView(sprite: Sprites.boxFront, size: side, fit: .canvas)
                        PixelView(sprite: Sprites.boxLid, size: side, fit: .canvas)
                            .offset(x: lid.x * u, y: lid.y * u)
                            .opacity(lid.opacity)
                    }
                    .offset(x: shake * u)
                }
                .frame(width: side, height: side)
                .padding(.top, u * 12)
                VStack(spacing: 6) {
                    Text(line).font(palette.pixel(28, weight: .bold)).foregroundStyle(palette.accent)
                    TierBadge(tier: tier, size: 14)
                    Text(lang.t("box.nest")).font(palette.ui(15)).foregroundStyle(palette.ink).padding(.top, 2)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .opacity(e < Unboxing.told ? 0 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.bg.opacity(0.9))
            .contentShape(Rectangle())
            .onTapGesture { if e < Unboxing.told { skipped = true } else { close() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(line) \(lang.t("box.nest"))")
            .accessibilityAddTraits(.isButton)
        }
        .task {
            guard !model.holdArrived else { return }
            try? await Task.sleep(for: .seconds(Unboxing.lasts))
            if !Task.isCancelled { close() }
        }
    }
}

/// The opening, in held steps like everything pixel: where each part is, in sprite pixels.
private enum Unboxing {
    /// When the lid goes, when the words come, and when it closes by itself.
    static let opens: TimeInterval = 1.0
    static let told: TimeInterval = 1.7
    static let lasts: TimeInterval = 4.6

    /// The box rattles, harder as it goes.
    static func shake(_ e: TimeInterval) -> CGFloat {
        let steps: [CGFloat] = [0, -1, 1, 0, 0, -1, 1, -2, 2, -1]
        let i = Int(e / 0.1)
        return e >= 0 && i < steps.count ? steps[i] : 0
    }

    static func lid(_ e: TimeInterval) -> (x: CGFloat, y: CGFloat, opacity: Double) {
        if e < opens { return (0, 0, 1) }
        let steps: [(CGFloat, CGFloat, Double)] = [(1, -5, 1), (4, -11, 1), (8, -14, 1), (13, -14, 1), (18, -11, 0.6)]
        let i = Int((e - opens) / 0.08)
        return i < steps.count ? steps[i] : (18, -11, 0)
    }

    /// The egg, up out of the box until only its foot is behind the edge.
    static func rise(_ e: TimeInterval) -> CGFloat {
        if e < opens { return 0 }
        let steps: [CGFloat] = [0, -2, -5, -8, -11, -13, -12]
        return steps[min(steps.count - 1, Int((e - opens) / 0.09))]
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
