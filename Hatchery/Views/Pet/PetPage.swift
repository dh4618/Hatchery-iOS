import SwiftUI
import HatcheryStore

/// Where completed tasks turn into something: the room, the one you are feeding, what you
/// own, and every picture collected. It only ever reads the task log; nothing in here can
/// tick a task, which keeps the report and the streak honest while this sits on top.
struct PetPage: View {
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var tada: Tada?

    struct Tada: Equatable {
        var species: String
        var stage: Stage
        var at: Date
    }

    var body: some View {
        let stages = Dictionary(world.game.collection.map { ($0.id, $0.stage) }, uniquingKeysWith: { a, _ in a })
        TabScaffold {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    RoomView().padding(.bottom, 16)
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
        }
        .overlay {
            if let tada {
                TadaView(tada: tada) { self.tada = nil }
                    .transition(.opacity)
            }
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

private struct FeedingCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        if let active = game.activeEntry, let species = active.species {
            let tier = Tier.of(species)
            let stage = Game.stage(active.progress, tier: tier)
            let step = Game.nextStage(active.progress, tier: tier)
            let balance = world.balance
            let canFeed = step != nil && balance >= Game.feedCost
            HStack(spacing: 14) {
                LivePet(sprite: Sprites.sprite(species, stage), size: 96, seed: Seeds.fromId(active.id), isEgg: stage == .egg)
                    .accessibilityLabel(world.creatureName(species, lang))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(world.creatureName(species, lang)).font(palette.ui(15, weight: .semibold)).foregroundStyle(palette.ink)
                        TierBadge(tier: tier, size: 14)
                    }
                    Text(lang.t("stage.\(stage.rawValue)")).font(palette.ui(12)).foregroundStyle(palette.accent).padding(.top, 1)
                    if let step {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.line)
                                Capsule().fill(palette.accent).frame(width: proxy.size.width * CGFloat(step.done) / CGFloat(max(1, step.need)))
                            }
                        }
                        .frame(height: 6)
                        .padding(.top, 8)
                        Text(lang.t("game.toNext", ["done": "\(step.done)", "need": "\(step.need)", "stage": lang.t("stage.\(step.into.rawValue)")]))
                            .font(palette.ui(12)).foregroundStyle(palette.muted).padding(.top, 5)
                        // An egg is not fed, it is hatched: same star, same step, the right verb.
                        Button { model.feed() } label: {
                            HStack(spacing: 5) {
                                Text(lang.t(stage == .egg ? "game.hatch" : "game.feed"))
                                StarPrice(amount: Game.feedCost, tint: palette.onAccentHex)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FilledButtonStyle(size: 12))
                        .disabled(!canFeed)
                        .padding(.top, 10)
                        if !canFeed {
                            Text(lang.t("game.needMore", n: Game.feedCost - balance))
                                .font(palette.ui(12)).foregroundStyle(palette.muted).padding(.top, 5)
                        }
                    } else {
                        Text(lang.t("game.fullyGrown")).font(palette.ui(12)).foregroundStyle(palette.muted).padding(.top, 5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .card()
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
        if rows.isEmpty {
            EmptyNote(text: lang.t("game.collectionEmpty"))
        } else {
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
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(rows) { row in
                if let species = row.species {
                    // The card is the button: tapping a pet puts it on show.
                    let on = game.activeId == row.id
                    Button { model.select(row.id) } label: {
                        VStack(spacing: 5) {
                            PixelView(sprite: Sprites.sprite(species, row.stage), size: 72, fit: .canvas)
                            // Rarity shows as soon as the egg is opened, before the name does.
                            if let tier = row.tier { TierBadge(tier: tier) }
                            if Game.isFullyGrown(row.progress, tier: row.tier ?? .common) {
                                Text(lang.t("game.fullyGrown")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 8)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? palette.accent : palette.line, lineWidth: on ? 2 : 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(world.creatureName(species, lang)) · \(lang.t("tier.\((row.tier ?? .common).rawValue)")) · \(lang.t("stage.\(row.stage.rawValue)"))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                } else {
                    // Holds the Open button, so it is a plain card: a button inside a button
                    // is not a thing.
                    VStack(spacing: 5) {
                        PixelView(sprite: Sprites.mysteryEgg, size: 72, fit: .canvas)
                        Button { model.open(row.id) } label: {
                            Label(lang.t("game.open"), systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 8)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(palette.line, lineWidth: 1))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(lang.t("game.unopened"))
                }
            }
            // Every pet not yet met, greyed out: its shape and nothing else. Tapping one says
            // only what it would take to meet it — for a pet from a hidden achievement, a hint.
            ForEach(world.dex, id: \.species) { unmet in
                Button { peek = unmet } label: {
                    PixelView(sprite: Sprites.sprite(unmet.species, .adult).silhouette, size: 72, fit: .canvas, tint: palette.mutedHex)
                        .opacity(0.45)
                        .frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 8)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(palette.line, lineWidth: 1))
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
                        Text(world.creatureName(row.species, lang)).font(palette.ui(12, weight: .semibold)).foregroundStyle(palette.muted)
                        TierBadge(tier: row.tier, size: 14)
                    }
                    HStack(spacing: 8) {
                        ForEach(row.stages, id: \.self) { stage in
                            let pinned = game.isPinned(row.species, stage)
                            // Tapping the pinned picture again clears it, or the plain egg
                            // would be unreachable once anything was pinned.
                            Button {
                                if pinned { model.unpin() } else { model.pin(row.species, stage) }
                            } label: {
                                PixelView(sprite: Sprites.sprite(row.species, stage), size: 48, fit: .canvas)
                                    .padding(6)
                                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(pinned ? palette.accent : palette.line, lineWidth: pinned ? 2 : 1))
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
                    PixelView(sprite: Sprites.sprite(tada.species, tada.stage), size: 96)
                }
                .frame(width: 120, height: 120)
                .scaleEffect(Self.pop(e))
                Text(lang.t("game.tada"))
                    .font(palette.display(30))
                    .foregroundStyle(palette.accent)
                    .padding(.top, 12)
                    .scaleEffect(Self.word(e).scale)
                    .opacity(Self.word(e).opacity)
                Text(world.creatureName(tada.species, lang)).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink).padding(.top, 2)
                TierBadge(tier: Tier.of(tada.species), size: 14, withName: true).padding(.top, 4)
                Text(lang.t("stage.\(tada.stage.rawValue)")).font(palette.ui(13)).foregroundStyle(palette.muted).padding(.top, 1)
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
