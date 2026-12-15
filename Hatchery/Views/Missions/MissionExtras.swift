import SwiftUI
import HatcheryStore

// The don't-forget extras (docs/missions/MISSIONS-PLAN.md, section 6): a finished mission's
// chest, Plan today, and the pet's note. The rules are HatcheryCore's (MissionExtras.swift).

/// A mission achieved: a "done" card and its chest, over everything until collected, as a
/// quest reward is.
struct MissionChestPopup: View {
    let chest: MissionChest
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var shown = Date()

    /// The chest popping open, `e` seconds in, with sparks flying out.
    private func burst(_ e: Double) -> some View {
        let sparkY: CGFloat = -min(110, 20 + e * 160)
        let sparks: Double = e < 0.7 ? 1 : 0
        let sprite: Sprite = e < 0.5 ? Sprites.chest : Sprites.chestOpen
        let pop: CGFloat = e < 0.12 ? 0.4 : (e < 0.25 ? 1.18 : (e < 0.4 ? 0.94 : 1))
        return ZStack {
            ForEach(0..<8, id: \.self) { i in
                Rectangle().fill(palette.accent).frame(width: 6, height: 6)
                    .offset(y: sparkY)
                    .rotationEffect(.degrees(Double(i) * 45))
                    .opacity(sparks)
            }
            PixelView(sprite: sprite, size: 84, tint: palette.accentHex).scaleEffect(pop)
        }
    }

    var body: some View {
        ZStack {
            palette.bg.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 2) {
                TimelineView(.periodic(from: shown, by: 1.0 / 20)) { context in
                    burst(context.date.timeIntervalSince(shown))
                }
                .frame(height: 120)
                Text(lang.t("chest.missionTitle"))
                    .font(palette.pixel(30, weight: .bold))
                    .foregroundStyle(palette.accent)
                    .padding(.top, 12)
                Text(lang.t(chest.tasks == 1 ? "chest.missionTasksOne" : "chest.missionTasks", ["name": chest.name, "n": "\(chest.tasks)"]))
                    .font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink)
                    .multilineTextAlignment(.center)
                if let started = chest.started {
                    Text(lang.t("chest.missionStarted", ["date": lang.shortDate(started)]))
                        .font(palette.ui(13)).foregroundStyle(palette.muted).padding(.top, 2)
                }
                Text(chest.stars == 1 ? lang.t("chest.missionStarsOne") : lang.t("chest.missionStars", ["n": "\(chest.stars)"]))
                    .font(palette.pixel(15, weight: .semibold)).foregroundStyle(palette.accent).padding(.top, 6)
                CollectButton(label: lang.t("quest.collect"), large: true) { origin in
                    model.collect(chest, from: origin)
                }
                .padding(.top, 18)
            }
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onChange(of: chest) { shown = Date() }
    }
}

/// On a mission's page, once everything in it is done and it isn't yet achieved.
struct MissionDoneOffer: View {
    let missionId: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 12) {
            PixelView(sprite: Sprites.chest, size: 26, tint: palette.accentHex)
            Text(lang.t("mission.allDone")).font(palette.ui(13)).foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(lang.t("mission.achieve")) { model.achieve(missionId) }
                .buttonStyle(FilledButtonStyle(size: 13))
        }
        .padding(12)
        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Plan today: what is missed, due soon or waiting long, in Up next's order, the urgent ones
/// ticked to start with. "Add to today" plans the ticked ones; "Not today" closes it.
struct PlanDaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>?

    var body: some View {
        let plan = world.planToday
        let chosen = picked ?? plan.preticked
        VStack(alignment: .leading, spacing: 0) {
            Text(lang.headline(world.today)).font(palette.ui(13)).foregroundStyle(palette.muted)
            Text(lang.t("planDay.title")).font(palette.display(24)).foregroundStyle(palette.ink).padding(.top, 2)
            Text(lang.t("planDay.hint")).font(palette.ui(13)).foregroundStyle(palette.muted).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plan.items, id: \.id) { item in
                        let on = chosen.contains(item.id)
                        Button {
                            var next = chosen
                            if on { next.remove(item.id) } else { next.insert(item.id) }
                            picked = next
                        } label: {
                            HStack(spacing: 12) {
                                CheckCircle(done: on)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name).font(palette.ui(15, weight: .medium)).foregroundStyle(palette.ink)
                                        .multilineTextAlignment(.leading)
                                    FlowLayout(spacing: 6, lineSpacing: 4) {
                                        if let mission = world.goal(item.missionId) { MissionTag(mission: mission) }
                                        if let deadline = item.deadline { DeadlineText(deadline: deadline) }
                                        if let missed = item.missedOn {
                                            Text(lang.t("waiting.missed", ["date": lang.shortDate(missed)]))
                                                .font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.accent)
                                        } else if let waited = Missions.waited(since: item.addedOn, today: world.today) {
                                            Text(lang.t("waiting.weeks", ["n": "\(max(1, waited / 7))"]))
                                                .font(palette.ui(11)).foregroundStyle(palette.muted)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                            .hairline()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 10)
            HStack(spacing: 10) {
                Button(lang.t("planDay.notToday")) { model.showPlanDay = false; dismiss() }
                    .buttonStyle(QuietButtonStyle())
                Button(lang.t("planDay.add", ["n": "\(chosen.count)"])) {
                    model.planAll(plan.items.filter { chosen.contains($0.id) })
                    dismiss()
                }
                .buttonStyle(FilledButtonStyle(size: 15))
                .disabled(chosen.isEmpty)
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 12)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .presentationDetents([.medium, .large])
        .presentationBackground(palette.surface)
    }
}

/// The pet's note, under the room: the most urgent task with no day, once a day. "+ Today"
/// plans it; "Later" puts the note away until tomorrow.
struct PetNote: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if model.noteLaterDay != world.today, let (species, stage) = world.rememberingPet, let item = world.upNext.first {
            HStack(alignment: .top, spacing: 12) {
                PixelView(sprite: Sprites.sprite(species, stage), size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("note.title", ["pet": world.creatureName(species, lang)]))
                        .font(palette.pixel(13, weight: .semibold)).foregroundStyle(palette.muted)
                    Text(item.name).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink)
                    FlowLayout(spacing: 6, lineSpacing: 4) {
                        if let mission = world.goal(item.missionId) { MissionTag(mission: mission) }
                        if let deadline = item.deadline { DeadlineText(deadline: deadline) }
                    }
                    HStack(spacing: 8) {
                        Button(lang.t("upNext.today")) { model.plan(item, on: world.today) }
                            .buttonStyle(FilledButtonStyle(size: 13))
                        Button(lang.t("note.later")) { model.noteLater() }
                            .buttonStyle(QuietButtonStyle())
                    }
                    .padding(.top, 6)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
