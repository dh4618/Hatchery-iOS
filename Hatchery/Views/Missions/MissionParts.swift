import SwiftUI
import HatcheryStore

// The pieces the Missions tab, a mission's page, Someday and Up next share: how a deadline
// reads, a mission's tag, a waiting task's row and the sheet that plans one for a day.
// The rules behind them are HatcheryCore's (Missions.swift).

/// "due in 3 days" in colour within a week, "due today", "overdue since Wed"; further off,
/// plainly "due 11 Dec".
struct DeadlineText: View {
    let deadline: DateKey
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let (text, hot) = DeadlineText.words(deadline, today: world.today, lang: lang)
        Text(text)
            .font(palette.ui(11, weight: hot ? .semibold : .regular))
            .foregroundStyle(hot ? palette.accent : palette.muted)
    }

    static func words(_ deadline: DateKey, today: DateKey, lang: Lang) -> (String, Bool) {
        switch Missions.mark(deadline, today: today) {
        case .later(let d): (lang.t("mark.due", ["date": lang.shortDate(d)]), false)
        case .soon(let n): (n == 1 ? lang.t("mark.dueTomorrow") : lang.t("mark.dueIn", ["n": "\(n)"]), true)
        case .today: (lang.t("mark.dueToday"), true)
        case .overdue(let d): (lang.t("mark.overdue", ["date": lang.shortDate(Dates.addDays(d, 1))]), true)
        }
    }
}

/// A mission's flag and name, in its category's colour.
struct MissionTag: View {
    let mission: Goal
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flag").font(.system(size: 9, weight: .bold))
            Text(mission.name).font(palette.ui(11))
        }
        .foregroundStyle(palette.goal(world.colorSlot(world.category(of: mission.id))))
    }
}

/// A task waiting on a list with no day: tick it to do it now, or plan it for a day.
/// Which mission a one-off task is in, as a submenu of the task's menu: none, or any mission
/// still open (and the one it is in, even achieved). Picking moves it at once. Nothing shows
/// when there is no mission to move it to.
struct MissionMenu: View {
    let current: String?
    let pick: (String?) -> Void
    @Environment(\.world) private var world
    @Environment(\.lang) private var lang

    var body: some View {
        let missions = world.missions.filter { !$0.isAchieved || $0.id == current }
        if current != nil || !missions.isEmpty {
            Menu(lang.t(current == nil ? "task.addToMission" : "task.changeMission")) {
                Picker(selection: Binding(get: { current }, set: { pick($0) })) {
                    Text(lang.t("task.outOfMission")).tag(String?.none)
                    ForEach(missions, id: \.id) { m in
                        Label(m.name, systemImage: "flag").tag(String?.some(m.id))
                    }
                } label: { EmptyView() }
                .pickerStyle(.inline)
            }
        }
    }
}

struct WaitingRow: View {
    let item: Waiting
    /// On a mission's own page the mission goes without saying.
    var showMission = true
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 12) {
            Button { model.tickFromList(item) } label: {
                HStack(spacing: 12) {
                    CheckCircle(done: false)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(palette.ui(15, weight: .medium))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.leading)
                        meta
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { model.planning = item } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(item.missedOn != nil ? palette.accent : palette.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lang.t("plan.title"))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .hairline()
        .contextMenu {
            Button(lang.t("plan.title")) { model.planning = item }
            MissionMenu(current: item.missionId) { model.setMission(item.id, missionId: $0) }
            if let undated = world.undated.first(where: { $0.id == item.id }) {
                Button(lang.t("common.edit")) { model.openEdit(undated) }
                Button(lang.t("common.delete"), role: .destructive) { model.deleteUndated(undated.id) }
            } else {
                Button(lang.t("common.delete"), role: .destructive) { model.deleteTask(item.id) }
            }
        }
    }

    @ViewBuilder
    private var meta: some View {
        let mission = showMission ? world.goal(item.missionId) : nil
        let waited = Missions.waited(since: item.addedOn, today: world.today)
        if mission != nil || item.deadline != nil || item.missedOn != nil || waited != nil {
            FlowLayout(spacing: 6, lineSpacing: 4) {
                if let mission { MissionTag(mission: mission) }
                if let deadline = item.deadline { DeadlineText(deadline: deadline) }
                if let missed = item.missedOn {
                    Text(lang.t("waiting.missed", ["date": lang.shortDate(missed)]))
                        .font(palette.ui(11, weight: .semibold))
                        .foregroundStyle(palette.accent)
                } else if let waited {
                    Text(lang.t("waiting.weeks", ["n": "\(max(1, waited / 7))"]))
                        .font(palette.ui(11))
                        .foregroundStyle(palette.muted)
                }
            }
        }
    }
}

/// A date that matters, as a small label: in the accent when it is close or gone, else
/// quiet on the page's colour, so it still stands out on Up next's grey.
struct DateChip: View {
    let text: String
    let hot: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text)
            .font(palette.ui(11, weight: .semibold))
            .foregroundStyle(hot ? palette.accent : palette.ink)
            .padding(.vertical, 2)
            .padding(.horizontal, 7)
            .background(hot ? palette.accentSoft : palette.bg, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// A row of Up next, on today's page: tick it to do it now, or put it on today.
struct UpNextRow: View {
    let item: Waiting
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 12) {
            Button { model.tickFromList(item) } label: {
                HStack(spacing: 12) {
                    CheckCircle(done: false)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(palette.ui(15, weight: .medium)).foregroundStyle(palette.ink)
                            .multilineTextAlignment(.leading)
                        FlowLayout(spacing: 6, lineSpacing: 4) {
                            if let mission = world.goal(item.missionId) {
                                MissionTag(mission: mission)
                            } else {
                                HStack(spacing: 3) {
                                    Image(systemName: "moon").font(.system(size: 9, weight: .bold))
                                    Text(lang.t("someday.title")).font(palette.ui(11))
                                }
                                .foregroundStyle(palette.muted)
                            }
                            // When it is due, and a day it missed, stand out as labels: they
                            // are why it is up next.
                            if let deadline = item.deadline {
                                let (text, hot) = DeadlineText.words(deadline, today: world.today, lang: lang)
                                DateChip(text: text, hot: hot)
                            }
                            if let missed = item.missedOn {
                                DateChip(text: lang.t("waiting.missed", ["date": lang.shortDate(missed)]), hot: true)
                            } else if let waited = Missions.waited(since: item.addedOn, today: world.today) {
                                Text(lang.t("waiting.weeks", ["n": "\(max(1, waited / 7))"]))
                                    .font(palette.ui(11)).foregroundStyle(palette.muted)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(lang.t("upNext.today")) { model.plan(item, on: world.today) }
                .font(palette.ui(13, weight: .semibold))
                .foregroundStyle(palette.accent)
                .padding(.vertical, 5)
                .padding(.horizontal, 11)
                .background(palette.bg, in: Capsule())
                .overlay(Capsule().stroke(palette.accent, lineWidth: 1.5))
                .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
        .hairline()
    }
}

/// When will you do it? Today, tomorrow, next week, a day you pick, or no day.
struct PlanSheet: View {
    let item: Waiting
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var picked = Date()

    var body: some View {
        let today = world.today
        let tomorrow = Dates.addDays(today, 1)
        // Next Monday, or a week today when today is Sunday's eve of it.
        let weekday = Dates.weekday(today)
        let nextWeek = Dates.addDays(today, weekday == 0 ? 1 : 8 - weekday)
        VStack(alignment: .leading, spacing: 0) {
            Text(lang.t("plan.title")).font(palette.ui(13)).foregroundStyle(palette.muted)
            Text(item.name).font(palette.display(22)).foregroundStyle(palette.ink).padding(.top, 2)
            if let deadline = item.deadline {
                let left = Missions.days(from: today, to: deadline)
                Text(lang.t("plan.due", ["date": lang.shortDate(deadline),
                                         "left": left >= 0 ? lang.t("mission.daysLeft", ["n": "\(left)"]) : lang.t("mission.paceLate")]))
                    .font(palette.ui(13, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.top, 4)
            }
            VStack(spacing: 0) {
                option(lang.t("plan.today"), detail: lang.shortDate(today), date: today, on: true)
                option(lang.t("plan.tomorrow"), detail: lang.shortDate(tomorrow), date: tomorrow)
                option(lang.t("plan.nextWeek"), detail: lang.shortDate(nextWeek), date: nextWeek)
                Button { picking.toggle() } label: {
                    row(lang.t("plan.pick"), detail: item.deadline.map { _ in lang.t("plan.lateHint") } ?? "›", on: false)
                }
                .buttonStyle(.plain)
                if picking {
                    DatePicker("", selection: $picked, in: LocalDay.date(today)..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(palette.accent)
                    Button(lang.t("plan.planFor", ["date": lang.shortDate(LocalDay.key(picked))])) {
                        model.plan(item, on: LocalDay.key(picked))
                        dismiss()
                    }
                    .buttonStyle(FilledButtonStyle(size: 15))
                    .padding(.vertical, 8)
                }
                if item.storedOn != nil {
                    Button { model.unplan(item.id); dismiss() } label: {
                        row(lang.t("plan.noDay"), detail: lang.t("plan.keepIn", ["name": listName]), on: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .presentationDetents([.medium, .large])
        .presentationBackground(palette.surface)
    }

    private var listName: String { world.goal(item.missionId)?.name ?? lang.t("someday.title") }

    private func option(_ label: String, detail: String, date: DateKey, on: Bool = false) -> some View {
        Button {
            model.plan(item, on: date)
            dismiss()
        } label: {
            row(label, detail: detail, on: on, late: item.deadline.map { date > $0 } ?? false)
        }
        .buttonStyle(.plain)
    }

    private func row(_ label: String, detail: String, on: Bool, late: Bool = false) -> some View {
        HStack {
            Text(label).font(palette.ui(16, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? palette.accent : palette.ink)
            Spacer()
            Text(late ? lang.t("plan.late") : detail).font(palette.ui(14))
                .foregroundStyle(late ? palette.accent : (on ? palette.accent : palette.muted))
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .hairline()
    }
}
