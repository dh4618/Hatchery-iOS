import SwiftUI
import HatcheryStore

/// One goal, opened from Settings: its kind, whether it can be achieved, what repeats
/// under it, its templates, and the history of everything done for it. The id may be
/// Goals.noGoalId, for "Others" — the tasks with no goal we can find.
struct GoalDetailView: View {
    let goalId: String
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var openGroups: Set<String> = []
    @State private var renaming = false
    @State private var renameText = ""
    @FocusState private var focused: Bool

    private var isNoGoal: Bool { goalId == Goals.noGoalId }
    private var goal: Goal? { isNoGoal ? nil : world.goal(goalId) }

    /// "Others" means no goal we can find — the rule the day page groups by — so a task
    /// whose goal was deleted is reachable here instead of belonging nowhere.
    private func belongs(_ id: String?) -> Bool {
        isNoGoal ? world.goal(id) == nil : id == goalId
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.bottom, 18)
                if let goal {
                    Segmented(options: [(value: "ongoing", label: lang.t("goal.kindOngoing")), (value: "project", label: lang.t("goal.kindProject"))],
                              selection: Binding(get: { goal.isProject ? "project" : "ongoing" }, set: { model.setKind(goal.id, $0) }))
                    Text(lang.t("goal.kindHint"))
                        .font(palette.ui(11.5))
                        .foregroundStyle(palette.muted)
                        .padding(.top, 7)
                    // An offer that appears, not a button you can press at any time:
                    // achieving is gated on there being nothing outstanding.
                    if world.log.canAchieve(goal) {
                        Button { model.achieve(goal.id) } label: {
                            HStack(spacing: 9) {
                                Image(systemName: "sparkles").foregroundStyle(palette.accent)
                                Text(lang.t("goal.stepsDone")).font(palette.ui(13, weight: .medium)).foregroundStyle(palette.ink)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 14)
                            .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 16)
                    }
                    if let achieved = goal.achievedDate {
                        HStack(spacing: 9) {
                            Image(systemName: "trophy").foregroundStyle(palette.accent)
                            Text(lang.t("goal.achievedOn", ["date": lang.shortDate(achieved)]))
                                .font(palette.ui(12))
                                .foregroundStyle(palette.muted)
                            Spacer()
                            Button { model.reopen(goal.id) } label: {
                                Label(lang.t("goal.reopen"), systemImage: "arrow.counterclockwise")
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.top, 16)
                    }
                }
                repeats
                presets
                history
                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(palette.surface)
        // The page names the goal itself, with its badge, and renames it on a tap; a title
        // in the bar as well would say it twice.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.surface, for: .navigationBar)
    }

    private var head: some View {
        HStack(spacing: 10) {
            if let goal {
                GoalBadge(goal: goal) { model.cycleColor(goal.id) }
            } else {
                Circle().fill(palette.muted).frame(width: 26, height: 26)
            }
            if renaming, let goal {
                TextField("", text: $renameText)
                    .focused($focused)
                    .font(palette.display(17))
                    .submitLabel(.done)
                    .onSubmit { commitRename(goal.id) }
                    .onChange(of: focused) { _, now in if !now { commitRename(goal.id) } }
            } else {
                Text(goal?.name ?? lang.t("common.others"))
                    .font(palette.display(17))
                    .foregroundStyle(palette.ink)
                    .onTapGesture {
                        guard let goal else { return }
                        renameText = goal.name
                        renaming = true
                        focused = true
                    }
            }
            if goal?.isAchieved == true {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy))
                    Text(lang.t("goal.achieved").uppercased())
                }
                .font(palette.ui(10, weight: .bold))
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(palette.accentSoft, in: Capsule())
            }
            Spacer(minLength: 0)
        }
    }

    private func commitRename(_ id: String) {
        guard renaming else { return }
        model.rename(id, to: renameText)
        renaming = false
    }

    private var repeats: some View {
        let list = world.recurring.filter { belongs($0.goalId) && ($0.endDate == nil || $0.endDate! >= world.today) }
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: lang.t("manage.repeatedSection")).padding(.top, 18).padding(.bottom, 8)
            if list.isEmpty { EmptyNote(text: lang.t("common.noneYet"), padding: 8) }
            ForEach(list, id: \.id) { r in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(r.name).font(palette.ui(14, weight: .medium)).foregroundStyle(palette.ink)
                        Spacer()
                        IconButton(symbol: "pencil", size: 14, label: lang.t("common.edit")) { model.openEdit(r) }
                        IconButton(symbol: "trash", size: 14, label: lang.t("common.delete")) { model.deleteRepeat(r.id) }
                    }
                    FlowLayout(spacing: 8) {
                        Text(Summaries.repeating(r, t: lang.translate, weekdayAbbr: lang.weekdayAbbr, english: lang.isEnglish))
                        if let time = r.time { TimeBadge(time: time) }
                        if let start = r.createdDate, start > world.today {
                            Text(lang.t("manage.fromDate", ["date": lang.shortDate(start)]))
                        }
                        if let end = r.endDate { Text(lang.t("manage.untilDate", ["date": lang.shortDate(end)])) }
                    }
                    .font(palette.ui(12))
                    .foregroundStyle(palette.muted)
                }
                .padding(.vertical, 8)
                .hairline()
            }
        }
    }

    /// Templates stay listed however often they are used: the thing you reach for most
    /// should not be the one thing you cannot see.
    private var presets: some View {
        let list = world.presets.filter { belongs($0.goalId) }
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: lang.t("manage.readyToAdd")).padding(.top, 18).padding(.bottom, 8)
            if list.isEmpty { EmptyNote(text: lang.t("common.noneYet"), padding: 8) }
            ForEach(list, id: \.id) { p in
                let onToday = world.presetIsOnToday(p)
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text(p.name).font(palette.ui(14, weight: .medium)).foregroundStyle(palette.ink)
                        if let time = p.time { TimeBadge(time: time) }
                    }
                    Spacer(minLength: 4)
                    Button { model.addToToday(p) } label: {
                        Label(onToday ? lang.t("manage.onToday") : lang.t("manage.addToToday"),
                              systemImage: onToday ? "checkmark" : "plus")
                    }
                    .buttonStyle(QuietButtonStyle(accentText: !onToday))
                    .disabled(onToday)
                    IconButton(symbol: "pencil", size: 14, label: lang.t("common.edit")) { model.openEdit(p) }
                    IconButton(symbol: "trash", size: 14, label: lang.t("common.delete")) { model.deletePreset(p.id) }
                }
                .padding(.vertical, 6)
                .hairline()
            }
        }
    }

    private struct HistoryGroup: Identifiable {
        let id: String
        let name: String
        var rows: [HistoryRow]
    }

    /// Every time a task ran, folded into one row per activity. The history is newest
    /// first, so the most recent group is on top and each group's rows are in order.
    private var groups: [HistoryGroup] {
        var groups: [HistoryGroup] = []
        var index: [String: Int] = [:]
        for row in world.log.history(where: { belongs($0.goalId) }) {
            let key = row.task.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let i = index[key] {
                groups[i].rows.append(row)
            } else {
                index[key] = groups.count
                groups.append(HistoryGroup(id: key, name: row.task.name, rows: [row]))
            }
        }
        return groups
    }

    /// A log of days a thing happened, not a to-do list: no strike-through, because
    /// "Laundry", crossed out, reads as finished for good when it is due again next week.
    private var history: some View {
        let groups = self.groups
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: lang.t("manage.history")).padding(.top, 18).padding(.bottom, 4)
            if groups.isEmpty { EmptyNote(text: lang.t("common.noneYet"), padding: 8) }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 0) {
                    if group.rows.count == 1 {
                        instance(group.rows[0], single: true)
                    } else {
                        let open = openGroups.contains(group.id)
                        let notDone = group.rows.filter { !$0.completed }.count
                        Button {
                            if open { openGroups.remove(group.id) } else { openGroups.insert(group.id) }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .rotationEffect(.degrees(open ? 0 : -90))
                                    .foregroundStyle(palette.muted)
                                Text(group.name).font(palette.ui(14, weight: .medium)).foregroundStyle(palette.ink)
                                Spacer(minLength: 6)
                                Text(lang.t("manage.historySummary", ["n": "\(group.rows.count)", "date": lang.shortDate(group.rows[0].date)])
                                     + (notDone > 0 ? " · " + lang.t("manage.notDoneCount", n: notDone) : ""))
                                    .font(palette.ui(11))
                                    .foregroundStyle(palette.muted)
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if open {
                            ForEach(Array(group.rows.enumerated()), id: \.offset) { _, row in instance(row, single: false) }
                        }
                    }
                }
                .hairline()
            }
        }
    }

    private func instance(_ row: HistoryRow, single: Bool) -> some View {
        let isPreset = world.matchingPreset(row.task) != nil
        return HStack(spacing: 8) {
            Button { model.toggle(row.task.id, on: row.date) } label: { CheckCircle(done: row.completed, size: 18) }
                .buttonStyle(.plain)
            if single { Text(row.task.name).font(palette.ui(14, weight: .medium)).foregroundStyle(palette.ink) }
            Text(lang.shortDate(row.date)).font(palette.ui(12)).foregroundStyle(palette.muted)
            if let time = row.task.time { TimeBadge(time: time) }
            if !row.completed {
                Text(lang.t("manage.notDone"))
                    .font(palette.ui(11))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(palette.mutedSoft, in: RoundedRectangle(cornerRadius: 4))
            }
            Spacer(minLength: 0)
            Menu {
                // Edit and delete act on where the task is stored, which for a carried task
                // is not the day it was shown on.
                Button(lang.t("common.edit")) { model.openEdit(TaskInstance(oneOff: row.task), date: row.sourceDate) }
                Button(lang.t(isPreset ? "manage.unmakePreset" : "manage.makePreset")) { model.togglePreset(for: row.task) }
                Button(lang.t("common.delete"), role: .destructive) { model.deleteTask(row.task.id) }
            } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.muted)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, single ? 0 : 22)
    }

    @ViewBuilder
    private var footer: some View {
        if goal?.isAchieved == true {
            Hint(text: lang.t("goal.lockedHint")).padding(.top, 14)
        } else {
            // Under "Others" this adds a preset with no goal; under a goal, a task on today.
            Button {
                model.openAddTask(goalId: goal?.id, presetMode: isNoGoal, date: world.today)
            } label: {
                Label(lang.t("manage.addTask"), systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 2)
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.top, 14)
        }
    }
}
