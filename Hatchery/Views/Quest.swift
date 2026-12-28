import SwiftUI
import HatcheryStore

// The daily quest: tick tasks, reach a milestone, collect its stars. As the web app has it:
//
//   QuestRing     today's progress, drawn round the star in the header's counter
//   QuestSheet    the quest itself, opened from that counter
//   RewardBanner  a reached milestone, under the header, which collects itself
//   BonusChest    the all-done bonus, at the end of today's progress bar
//
// The rules are in HatcheryCore (Quest.swift); nothing here decides anything about stars.

private let goal = Quest.milestones.last!.at

/// One segment per task up to the last milestone, filled as today's tasks are ticked, round
/// whatever it holds.
struct QuestRing<Content: View>: View {
    let ticked: Int
    var size: CGFloat = 28
    var lineWidth: CGFloat = 2
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        let filled = min(ticked, goal)
        let gap = 0.16 / (2 * .pi)
        ZStack {
            ForEach(0..<goal, id: \.self) { i in
                let span = 1 / Double(goal)
                Circle()
                    .trim(from: Double(i) * span + gap / 2, to: Double(i + 1) * span - gap / 2)
                    .stroke(i < filled ? palette.accent : palette.muted.opacity(0.22), lineWidth: lineWidth)
                    .rotationEffect(.degrees(-90))
                    .padding(lineWidth / 2 + 0.5)
            }
            content
        }
        .frame(width: size, height: size)
    }
}

/// The quest, opened from the header's counter.
struct QuestSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let quest = world.quest
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(lang.t("quest.title")).font(palette.display(19, weight: .bold)).foregroundStyle(palette.ink)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 17)).foregroundStyle(palette.muted)
                    }
                    .accessibilityLabel(lang.t("common.close"))
                }
                .padding(.bottom, 10)
                HStack(spacing: 14) {
                    QuestRing(ticked: quest.ticked, size: 44, lineWidth: 4) {
                        Text("\(min(quest.ticked, goal))").font(palette.pixel(16)).foregroundStyle(palette.ink)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.t(quest.ticked == 1 ? "quest.tickedOne" : "quest.ticked", n: quest.ticked))
                            .font(palette.pixel(15, weight: .semibold)).foregroundStyle(palette.ink)
                        Text(lang.t("quest.collected", ["n": "\(quest.collected)", "max": "\(quest.max)"]))
                            .font(palette.ui(12)).foregroundStyle(palette.muted)
                    }
                }
                .padding(.bottom, 8)
                ForEach(quest.steps, id: \.at) { step in
                    row(name: lang.t(step.at == 1 ? "quest.tickOne" : "quest.tickN", n: step.at),
                        stars: step.stars, state: step.claimed ? .claimed : step.reached ? .ready : .locked,
                        status: step.reached ? nil : lang.t("quest.toGo", n: step.at - quest.ticked),
                        progress: step.reached ? 1 : Double(quest.ticked) / Double(step.at)) { origin in
                        model.collect(Quest.Reward(date: quest.date, at: step.at, stars: step.stars), from: origin)
                    }
                }
                row(name: lang.t("quest.bonus"), stars: Quest.bonusStars, state: world.bonus, status: nil,
                    chest: true) { origin in
                    model.collectBonus(from: origin)
                }
            }
            .padding(20)
        }
        .background(palette.surface)
    }

    /// A milestone's row is shaded from the left as far as today's ticks have taken it: with
    /// one of three ticked, a third. The bonus chest has no shading.
    private func row(name: String, stars: Int, state: BonusState, status: String?, progress: Double = 0,
                     chest: Bool = false, note: String? = nil,
                     collect: @escaping (CGRect?) -> Void) -> some View {
        HStack(spacing: 12) {
            if chest {
                PixelView(sprite: state == .claimed ? Sprites.chestOpen : Sprites.chest, size: 24, tint: palette.accentHex)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(palette.pixel(14, weight: .semibold)).foregroundStyle(palette.ink)
                HStack(spacing: 3) {
                    ForEach(0..<stars, id: \.self) { _ in PixelView(sprite: Sprites.starSmall, size: 14) }
                    Text("+\(stars)").font(palette.pixel(12)).foregroundStyle(palette.accent).padding(.leading, 3)
                    if let note { Text("· \(note)").font(palette.ui(12)).foregroundStyle(palette.muted) }
                }
            }
            Spacer(minLength: 8)
            switch state {
            case .claimed:
                Text(lang.t("quest.done")).font(palette.ui(12)).foregroundStyle(palette.muted)
            case .ready:
                CollectButton(label: lang.t("quest.collect"), action: collect)
            case .locked:
                if let status { Text(status).font(palette.ui(12)).foregroundStyle(palette.muted) }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(alignment: .leading) {
            GeometryReader { geo in
                Rectangle()
                    .fill(palette.accent.opacity(0.14))
                    .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
        }
        .pixelCard(on: state == .ready)
        .opacity(state == .claimed ? 0.6 : 1)
    }
}

/// A button that knows where it is on screen, so the stars it pays can be thrown from it.
struct CollectButton: View {
    let label: String
    var large = false
    let action: (CGRect?) -> Void
    @Environment(\.palette) private var palette
    @State private var frame: CGRect = .zero

    var body: some View {
        Button { action(frame == .zero ? nil : frame) } label: {
            Text(label)
                // The big one closes a popup, in the reading face; the small one sits in a quest
                // row, a game button like a price.
                .font(large ? palette.ui(15, weight: .semibold) : palette.pixel(14, weight: .semibold))
                .foregroundStyle(palette.onAccent)
                .padding(.vertical, large ? 13 : 8)
                .padding(.horizontal, large ? 48 : 12)
                .background(palette.accent, in: RoundedRectangle(cornerRadius: large ? 12 : 8))
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
    }
}

/// A quest milestone reached: a banner under the header says so, then collects it by itself
/// (its stars fly to the counter) and goes. Nothing to tap, and nothing stops the next tick.
struct RewardBanner: View {
    let next: Quest.Reward?
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var shown: Quest.Reward?
    @State private var starFrame: CGRect?

    /// How long a reached milestone shows before it collects itself, and stays after.
    static let collectsAfter = 0.9
    static let staysAfter = 1.6

    var body: some View {
        ZStack {
            if let reward = shown {
                HStack(spacing: 12) {
                    HStack(spacing: 2) {
                        ForEach(0..<reward.stars, id: \.self) { i in
                            PixelView(sprite: Sprites.star, size: 22)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if i == 0 { starFrame = $0 } }
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(lang.t("quest.complete")).font(palette.pixel(15, weight: .bold)).foregroundStyle(palette.accent)
                        Text(when(reward)).font(palette.ui(12)).foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 0)
                    Text(lang.t(reward.stars == 1 ? "quest.rewardOne" : "quest.reward", n: reward.stars))
                        .font(palette.pixel(13, weight: .semibold)).foregroundStyle(palette.accent)
                }
                .pixelCard(on: true, padding: 12)
                .padding(.horizontal, 20)
                .accessibilityElement(children: .combine)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.55), value: shown)
        .task(id: next) {
            guard let next else {
                // Collected: it stays a moment so it can be read, then goes.
                try? await Task.sleep(for: .seconds(Self.staysAfter))
                if !Task.isCancelled { shown = nil }
                return
            }
            shown = next
            try? await Task.sleep(for: .seconds(Self.collectsAfter))
            if Task.isCancelled { return }
            model.collect(next, from: starFrame)
        }
    }

    private func when(_ reward: Quest.Reward) -> String {
        let one = reward.at == 1
        if reward.date == world.today {
            return lang.t(one ? "quest.reachedOne" : "quest.reached", n: reward.at)
        }
        return lang.t(one ? "quest.reachedOneOn" : "quest.reachedOn", ["n": "\(reward.at)", "date": lang.shortDate(reward.date)])
    }
}

/// The all-done bonus at the end of today's progress bar: shut and quiet until every task
/// today is ticked, then shaking with a dot on it until it is tapped for the star, then open.
/// Tapping it any other time opens the quest, which says what it is for.
struct BonusChest: View {
    let state: BonusState
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame: CGRect = .zero

    var body: some View {
        Button {
            if state == .ready { model.collectBonus(from: frame) } else { model.showQuest = true }
        } label: {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                PixelView(sprite: state == .claimed ? Sprites.chestOpen : Sprites.chest, size: 24,
                          tint: state == .locked ? palette.mutedHex : palette.accentHex)
                    .opacity(state == .locked ? 0.55 : state == .claimed ? 0.7 : 1)
                    .rotationEffect(.degrees(state == .ready && !reduceMotion ? Self.shake(context.date) : 0))
                    .overlay(alignment: .topTrailing) {
                        if state == .ready {
                            Circle().fill(palette.danger).frame(width: 8, height: 8)
                                .overlay(Circle().stroke(palette.bg, lineWidth: 2))
                                .offset(x: 4, y: -3)
                        }
                    }
                    .padding(4)
            }
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .accessibilityLabel(lang.t(state == .ready ? "quest.bonusReady" : state == .claimed ? "quest.bonusClaimed" : "quest.bonus"))
    }

    /// A rattle, then a rest, in held frames: every 1.6 seconds, five tilts.
    static func shake(_ date: Date) -> Double {
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
        switch t {
        case ..<0.06: return 0
        case ..<0.12: return -8
        case ..<0.18: return 8
        case ..<0.24: return -6
        case ..<0.30: return 6
        default: return 0
        }
    }
}

/// A hidden achievement's egg arriving. Like a reward it stays until it is taken in; nothing
/// says which achievement it was for, and the pet's name stays ??? until it hatches.
struct GiftPopup: View {
    let gift: Achievements.Gift
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var shown = Date()
    @State private var boxFrame: CGRect?

    var body: some View {
        ZStack {
            palette.bg.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 2) {
                TimelineView(.periodic(from: shown, by: 1.0 / 20)) { context in
                    let e = context.date.timeIntervalSince(shown)
                    ZStack {
                        ForEach(0..<8, id: \.self) { i in
                            Rectangle().fill(palette.accent).frame(width: 6, height: 6)
                                .offset(y: -min(110, 20 + e * 160))
                                .rotationEffect(.degrees(Double(i) * 45))
                                .opacity(e < 0.7 ? 1 : 0)
                        }
                        Group {
                            if let species = gift.species { PixelView(sprite: Sprites.sprite(species, .egg), size: 96) } else { EggBoxView(height: 110) }
                        }
                            .scaleEffect(e < 0.12 ? 0.4 : e < 0.25 ? 1.18 : e < 0.4 ? 0.94 : 1)
                    }
                }
                .frame(height: 130)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { boxFrame = $0 }
                // The starter comes in its blind box, which flies to the Pet tab to be opened.
                let starter = gift.id == Game.starterGift
                Text(lang.t(starter ? "starter.giftTitle" : "gift.title"))
                    .font(palette.pixel(32, weight: .bold))
                    // Any tracking at all turns ligatures off: the pixel face's "fi" reads as "A".
                    .tracking(0.01)
                    .foregroundStyle(palette.accent)
                    .padding(.top, 12)
                if starter {
                    Text(lang.t("starter.giftBody")).font(palette.ui(16, weight: .medium)).foregroundStyle(palette.ink)
                        .multilineTextAlignment(.center).padding(.top, 4)
                } else {
                    Text(lang.t("gift.body")).font(palette.pixel(18, weight: .semibold)).foregroundStyle(palette.ink)
                }
                Button { model.acceptGift(gift.id, from: boxFrame) } label: {
                    Text(lang.t(starter ? "starter.gotIt" : "gift.accept"))
                        .font(palette.ui(15, weight: .semibold))
                        .foregroundStyle(palette.onAccent)
                        .padding(.vertical, 13)
                        .padding(.horizontal, 48)
                        .background(palette.accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .padding(.top, 18)
            }
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onChange(of: gift) { shown = Date() }
    }
}

extension Sprite {
    /// A pet not yet met: its shape in one flat colour — whatever it is drawn in.
    var silhouette: Sprite { Sprite(w: w, h: h, palette: palette.map { _ in "currentColor" }, animations: animations) }
}
