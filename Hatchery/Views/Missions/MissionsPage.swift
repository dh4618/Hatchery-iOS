import SwiftUI
import HatcheryStore

/// Where a mission's page, a category's page, Others and Someday are, inside the Plans tab.
enum MissionRoute: Hashable {
    case someday
    case mission(String)
    case category(String)
    case others
}

/// The Plans tab: its list (PlansList, in PlansPage.swift), with a mission, a category, Others
/// or Someday opening over it.
struct MissionsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        @Bindable var model = model
        TabScaffold {
            NavigationStack(path: $model.missionPath) {
                ScrollView {
                    PlansList()
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                }
                .background(palette.bg)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: MissionRoute.self) { route in
                    switch route {
                    case .someday: SomedayPage()
                    case .mission(let id): MissionPage(missionId: id)
                    case .category(let id): CategoryPage(goalId: id)
                    case .others: CategoryPage(goalId: Goals.noGoalId)
                    }
                }
            }
        }
    }

}

/// A mission on the Plans tab and a category's page: done of all, a bar, and what to notice.
struct MissionCard: View {
    let mission: Goal
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let progress = world.progress(mission.id)
        let color = palette.goal(world.colorSlot(world.category(of: mission.id)))
        let items = world.waiting(in: mission.id)
        let planned = world.plannedTasks(mission.id).count
        let missed = items.filter { $0.missedOn != nil }.count
        let quiet = !mission.isAchieved && Missions.isQuiet(mission.id, log: world.log, undated: world.undated)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "flag.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.bg)
                    .frame(width: 28, height: 28).background(color, in: Circle())
                Text(mission.name).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink).lineLimit(2)
                Spacer()
                if progress.total > 0 {
                    Text("\(progress.done)/\(progress.total)").font(.system(size: 13, design: .monospaced)).foregroundStyle(palette.muted)
                }
            }
            // With nothing in it yet, a count and a bar would claim progress there is none of.
            if progress.total > 0 {
                ProgressBar(fraction: Double(progress.done) / Double(progress.total), color: color)
            } else {
                Text(lang.t("mission.noTasks")).font(palette.ui(13)).foregroundStyle(palette.muted)
            }
            FlowLayout(spacing: 6, lineSpacing: 6) {
                if let achieved = mission.achievedDate {
                    Badge(text: lang.t("goal.achievedOn", ["date": lang.shortDate(achieved)]), hot: false)
                } else if let deadline = mission.deadline {
                    let left = Missions.days(from: world.today, to: deadline)
                    Badge(text: left < 0 ? lang.t("mission.paceLate") : lang.t("mission.daysLeft", ["n": "\(left)"]),
                          hot: left <= Missions.markDays)
                }
                if let due = Missions.soonestDue(mission.id, log: world.log, undated: world.undated, goals: world.goals) {
                    Badge(text: Self.dueText(due.count, due.deadline, today: world.today, lang: lang), hot: true)
                }
                if planned > 0 { Badge(text: lang.t("mission.planned", ["n": "\(planned)"]), hot: false) }
                if missed > 0 { Badge(text: lang.t("mission.missed", ["n": "\(missed)"]), hot: true) }
                if quiet {
                    let since = world.lastTicked[mission.id].map { Missions.days(from: $0, to: world.today) } ?? Missions.quietAfter
                    Badge(text: lang.t("mission.quiet", ["n": "\(since)"]), hot: true)
                }
            }
            // Nothing in it yet: its first task, a tap from the list. Above the card's own
            // tap, which opens the mission.
            if !mission.isAchieved && progress.total == 0 && items.isEmpty && planned == 0 {
                HStack(spacing: 4) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                    Text(lang.t("plans.addTask")).font(palette.ui(14, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(palette.accent)
                .padding(.top, 10)
                .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
                .contentShape(Rectangle())
                .highPriorityGesture(TapGesture().onEnded { model.openAddTask(goalId: mission.id, noDay: true) })
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
    }
}

extension MissionCard {
    /// "2 due in 4 days", "1 due today", "1 overdue".
    static func dueText(_ n: Int, _ deadline: DateKey, today: DateKey, lang: Lang) -> String {
        let d = Missions.days(from: today, to: deadline)
        if d < 0 { return lang.t("mission.dueSoonOverdue", ["n": "\(n)"]) }
        if d == 0 { return lang.t("mission.dueSoonToday", ["n": "\(n)"]) }
        if d == 1 { return lang.t("mission.dueSoonTomorrow", ["n": "\(n)"]) }
        return lang.t("mission.dueSoonIn", ["n": "\(n)", "d": "\(d)"])
    }
}

/// A small rounded label: "15 days left", "2 planned".
struct Badge: View {
    let text: String
    var hot = false
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text)
            .font(palette.ui(11, weight: hot ? .semibold : .medium))
            .foregroundStyle(hot ? palette.accent : palette.muted)
            .padding(.vertical, 2)
            .padding(.horizontal, 7)
            .background(hot ? palette.accentSoft : palette.surface, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// A thin bar of how much is done.
struct ProgressBar: View {
    let fraction: Double
    let color: Color
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.line)
                Capsule().fill(color).frame(width: proxy.size.width * max(0, min(1, fraction)))
            }
        }
        .frame(height: 6)
    }
}

/// One mission: its deadline and pace, what is planned, what is waiting, what is done.
struct MissionPage: View {
    let missionId: String
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var showDone = false

    var body: some View {
        ScrollView {
            if let mission = world.goal(missionId) {
                content(mission)
            }
        }
        .background(palette.bg)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let mission = world.goal(missionId) {
                        Button(lang.t("mission.edit")) { model.editingMission = MissionDraft(mission) }
                        if mission.isAchieved {
                            Button(lang.t("goal.reopen")) { model.reopen(missionId) }
                        } else {
                            Button(lang.t("mission.achieve")) { model.achieve(missionId) }
                        }
                        Button(lang.t("mission.delete"), role: .destructive) {
                            model.deleteMission(missionId) { dismiss() }
                        }
                    }
                } label: {
                    Text(lang.t("mission.edit")).foregroundStyle(palette.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ mission: Goal) -> some View {
        let progress = world.progress(mission.id)
        let category = world.category(of: mission.id)
        let color = palette.goal(world.colorSlot(category))
        let planned = world.plannedTasks(mission.id)
        let waiting = world.waiting(in: mission.id)
        let done = world.doneTasks(mission.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "flag.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(palette.bg)
                    .frame(width: 40, height: 40).background(color, in: Circle())
                Text(mission.name).font(palette.display(26, weight: .black)).foregroundStyle(palette.ink)
            }
            FlowLayout(spacing: 6, lineSpacing: 4) {
                if let category {
                    HStack(spacing: 4) {
                        GoalMark(icon: category.icon, color: color, size: 11, dot: 6)
                        Text(category.name).font(palette.ui(13)).foregroundStyle(color)
                    }
                }
                if let deadline = mission.deadline {
                    Text(lang.t("mission.deadline", ["date": lang.shortDate(deadline)])).font(palette.ui(13)).foregroundStyle(palette.muted)
                    if !mission.isAchieved {
                        let left = Missions.days(from: world.today, to: deadline)
                        Badge(text: left < 0 ? lang.t("mission.paceLate") : lang.t("mission.daysLeft", ["n": "\(left)"]),
                              hot: left <= Missions.markDays)
                    }
                }
            }
            .padding(.top, 8)

            HStack {
                Text(progress.total > 0
                     ? lang.t("mission.progress", ["done": "\(progress.done)", "total": "\(progress.total)"])
                     : lang.t("mission.noTasks"))
                Spacer()
                if let deadline = mission.deadline, !mission.isAchieved,
                   let pace = Missions.pace(left: progress.total - progress.done, deadline: deadline, today: world.today) {
                    Text(paceText(pace))
                }
            }
            .font(palette.ui(13))
            .foregroundStyle(palette.muted)
            .padding(.top, 14)
            if progress.total > 0 {
                ProgressBar(fraction: Double(progress.done) / Double(progress.total), color: color)
                    .padding(.top, 6)
            }
            if !mission.isAchieved && progress.total > 0 && progress.done == progress.total {
                MissionDoneOffer(missionId: mission.id).padding(.top, 14)
            }

            if !planned.isEmpty {
                SectionLabel(text: lang.t("mission.plannedSection")).padding(.top, 20).padding(.bottom, 4)
                ForEach(planned, id: \.task.id) { entry in
                    PlannedRow(task: entry.task, date: entry.date, missionId: mission.id)
                }
            }

            let blank = !mission.isAchieved && planned.isEmpty && waiting.isEmpty && done.isEmpty
            SectionLabel(text: lang.t("mission.todoSection")).padding(.top, 20).padding(.bottom, 4)
            if blank {
                // A new mission: its empty list is the way to its first task.
                Button { model.openAddTask(goalId: mission.id, noDay: true) } label: {
                    Label(lang.t("mission.firstTask"), systemImage: "plus")
                        .font(palette.ui(15, weight: .semibold))
                        .foregroundStyle(palette.onAccent)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 22)
                        .background(palette.accent, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.line, lineWidth: 1))
                .padding(.top, 4)
            } else if waiting.isEmpty {
                Hint(text: lang.t("mission.todoEmpty")).padding(.vertical, 8)
            }
            ForEach(waiting, id: \.id) { WaitingRow(item: $0, showMission: false) }

            if !done.isEmpty {
                Button { withAnimation { showDone.toggle() } } label: {
                    HStack {
                        SectionLabel(text: lang.t("mission.doneSection", ["n": "\(done.count)"]))
                        Spacer()
                        Text(showDone ? lang.t("mission.hide") : lang.t("mission.show")).font(palette.ui(13)).foregroundStyle(palette.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 20)
                .padding(.bottom, 4)
                if showDone {
                    ForEach(done, id: \.task.id) { entry in
                        HStack(spacing: 12) {
                            Button { model.toggle(entry.task.id, on: entry.date) } label: { CheckCircle(done: true) }.buttonStyle(.plain)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.task.name).font(palette.ui(15, weight: .medium)).strikethrough(true, color: palette.muted)
                                    .foregroundStyle(palette.muted)
                                Text(entry.date == world.today ? lang.t("common.today") : lang.shortDate(entry.date))
                                    .font(palette.ui(11)).foregroundStyle(palette.muted)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 4)
                        .hairline()
                    }
                }
            }

            if !mission.isAchieved && !blank {
                Button { model.openAddTask(goalId: mission.id, noDay: true) } label: {
                    Label(lang.t("mission.addTask"), systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.top, 20)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 40)
    }

    private func paceText(_ pace: Pace) -> String {
        switch pace {
        case .everyDays(1): lang.t("mission.paceEveryDay")
        case .everyDays(let n): lang.t("mission.paceEvery", ["n": "\(n)"])
        case .perDay(let n): lang.t("mission.pacePerDay", ["n": "\(n)"])
        case .late: lang.t("mission.paceLate")
        }
    }
}

/// A mission's task planned for a day, today or later.
struct PlannedRow: View {
    let task: OneOffTask
    let date: DateKey
    let missionId: String
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 12) {
            Button { model.toggle(task.id, on: date) } label: {
                HStack(spacing: 12) {
                    CheckCircle(done: false)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.name).font(palette.ui(15, weight: .medium)).foregroundStyle(palette.ink)
                        FlowLayout(spacing: 6, lineSpacing: 4) {
                            Badge(text: date == world.today ? lang.t("common.today") : lang.shortDate(date), hot: date == world.today)
                            if let deadline = world.deadline(task.deadline, goalId: missionId) { DeadlineText(deadline: deadline) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                model.planning = Waiting(id: task.id, name: task.name, goalId: task.goalId, missionId: missionId,
                                         deadline: world.deadline(task.deadline, goalId: missionId),
                                         addedOn: task.addedOn, missedOn: nil, storedOn: date)
            } label: {
                Image(systemName: "calendar").font(.system(size: 17)).foregroundStyle(palette.muted)
                    .frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .hairline()
    }
}

/// Someday: loose tasks with no mission and no day.
struct SomedayPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "moon").font(.system(size: 17, weight: .semibold)).foregroundStyle(palette.muted)
                        .frame(width: 40, height: 40).background(palette.surface, in: Circle())
                    Text(lang.t("someday.title")).font(palette.display(26, weight: .black)).foregroundStyle(palette.ink)
                }
                Hint(text: lang.t("someday.hint")).padding(.top, 8).padding(.bottom, 10)
                let items = world.waiting(in: nil)
                if items.isEmpty { EmptyNote(text: lang.t("someday.empty")).padding(.top, 12) }
                ForEach(items, id: \.id) { WaitingRow(item: $0) }
                Button { model.openAddTask(goalId: nil, noDay: true) } label: {
                    Label(lang.t("mission.addTask"), systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.top, 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(palette.bg)
    }
}

/// A mission being made or changed.
struct MissionDraft: Identifiable {
    let id = UUID()
    var missionId: String?
    var name = ""
    var parentId: String?
    var deadline: DateKey?

    init(parentId: String? = nil) { self.parentId = parentId }
    init(_ mission: Goal) {
        missionId = mission.id; name = mission.name; parentId = mission.parentId; deadline = mission.deadline
    }
}

/// New mission, or changing one: its name, category and deadline.
struct MissionFormSheet: View {
    @State var draft: MissionDraft
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var addingCategory = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("missions.name"))
                        TextField(lang.t("missions.namePlaceholder"), text: $draft.name).focused($nameFocused).inputBox()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("mission.category"))
                        FlowLayout(spacing: 8) {
                            Button(lang.t("common.others")) { draft.parentId = nil }.buttonStyle(PillButtonStyle(on: draft.parentId == nil))
                            ForEach(world.categories.filter { !$0.isAchieved || draft.parentId == $0.id }, id: \.id) { category in
                                Button {
                                    draft.parentId = category.id
                                } label: {
                                    HStack(spacing: 6) {
                                        GoalMark(icon: category.icon, color: draft.parentId == category.id ? palette.bg : palette.goal(world.colorSlot(category)),
                                                 size: 12, dot: 6)
                                        Text(category.name)
                                    }
                                }
                                .buttonStyle(PillButtonStyle(on: draft.parentId == category.id))
                            }
                            NewCategoryPill(open: $addingCategory)
                        }
                        if addingCategory {
                            NewCategoryField { id in
                                addingCategory = false
                                draft.parentId = id
                            }
                            .padding(.top, 8)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("mission.deadlineLabel"))
                        DateSegments(noneLabel: lang.t("mission.none"), pickLabel: lang.t("task.setDeadline"),
                                     date: Binding(get: { draft.deadline ?? "" }, set: { draft.deadline = $0.isEmpty ? nil : $0 }),
                                     fallback: { [today = world.today] in Dates.addDays(today, 14) })
                    }
                }
                .padding(20)
            }
            .background(palette.surface)
            .navigationTitle(draft.missionId == nil ? lang.t("missions.new") : lang.t("mission.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(lang.t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang.t("common.save")) {
                        if model.saveMission(draft) { dismiss() }
                    }
                    .fontWeight(.semibold)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .toolbarBackground(palette.surface, for: .navigationBar)
        }
        .presentationBackground(palette.surface)
        .onAppear { if draft.missionId == nil { nameFocused = true } }
    }
}
