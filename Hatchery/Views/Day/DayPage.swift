import SwiftUI
import HatcheryStore

/// The Day tab: the goal filters, the date and the week strip, then the day's progress,
/// the streak and the tasks.
///
/// Which day is open and which goal it is filtered to live in the app model, so they are
/// as you left them when you come back from another tab.
struct DayPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let date = model.selectedDate
        let view = world.dayView(date, filter: model.goalFilter, holding: model.holding)
        TabScaffold(cheer: view.isFinished) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Filtering starts to mean something with two categories to choose between.
                    if world.categories.filter({ !$0.isAchieved }).count >= 2 || model.goalFilter != nil {
                        GoalPills(view: view)
                    }
                    DateRow(date: date)
                    WeekStrip(date: date)
                    // The chest is today's only: the bonus is for finishing today, gone at midnight.
                    ProgressSummary(done: view.done, total: view.tasks.count, scope: filterName,
                                    bonus: date == world.today ? world.bonus : nil)
                        .padding(.top, 14)
                    if date == world.today && world.streak.current > 0 {
                        StreakLine(streak: world.streak).padding(.top, 10)
                    }
                    DayBody(view: view, date: date)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
            .scrollDismissesKeyboard(.immediately)
            .overlay(alignment: .bottomTrailing) { AddButton() }
        }
    }

    private var filterName: String? {
        switch model.goalFilter {
        case nil: nil
        case .noGoal: lang.t("common.others")
        case .goal(let id): world.goal(id)?.name
        }
    }
}

/// Only goals with something on this day, so a pile of long-term projects doesn't crowd
/// the row. The one filtered to stays even at zero, or there'd be no way to switch it off.
private struct GoalPills: View {
    let view: DayView
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(world.categories.filter { view.perGoal[$0.id] != nil || model.goalFilter == .goal($0.id) }, id: \.id) { goal in
                    pill(.goal(goal.id), name: goal.name, icon: goal.icon, color: palette.goal(world.colorSlot(goal)),
                         count: view.perGoal[goal.id])
                }
                pill(.noGoal, name: lang.t("common.others"), icon: nil, color: palette.muted, count: view.perGoal[Goals.noGoalId])
            }
            .padding(.vertical, 4)
        }
        .padding(.horizontal, -20)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .padding(.bottom, 10)
    }

    private func pill(_ filter: GoalFilter, name: String, icon: String?, color: Color, count: DayView.Count?) -> some View {
        let on = model.goalFilter == filter
        return Button {
            model.goalFilter = on ? nil : filter
        } label: {
            HStack(spacing: 6) {
                GoalMark(icon: icon, color: on ? palette.bg : color)
                Text(name)
                if let count {
                    Text("\(count.done)/\(count.total)").font(palette.mono(10)).opacity(0.75)
                }
            }
        }
        .buttonStyle(PillButtonStyle(on: on))
    }
}

private struct DateRow: View {
    let date: DateKey
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                model.showCalendar = true
            } label: {
                Text(lang.headline(date))
                    .font(palette.display(26))
                    .tracking(palette.displayTracking)
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            if date != world.today {
                Button {
                    model.selectedDate = world.today
                } label: {
                    Label(lang.t("common.today"), systemImage: "calendar")
                        .font(palette.ui(12, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .overlay(Capsule().stroke(palette.accent, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 14)
    }
}

private struct WeekStrip: View {
    let date: DateKey
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let monday = Dates.startOfWeek(date)
        HStack(spacing: 4) {
            arrow("chevron.left", by: -1)
            ForEach(0..<7, id: \.self) { i in
                day(Dates.addDays(monday, i), letter: lang.weekdayLetters[i])
            }
            arrow("chevron.right", by: 1)
        }
    }

    /// To the end of the week before or the start of the one after, or to today in today's week.
    private func arrow(_ symbol: String, by weeks: Int) -> some View {
        Button {
            model.selectedDate = Dates.weekJump(date, by: weeks, today: world.today)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 24, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func day(_ key: DateKey, letter: String) -> some View {
        let tasks = world.log.tasks(on: key)
        let done = tasks.filter { world.log.isDone(key, $0.id) }.count
        let selected = key == date
        let isToday = key == world.today
        return Button {
            model.selectedDate = key
        } label: {
            VStack(spacing: 4) {
                Text(letter)
                    .font(palette.ui(10, weight: .semibold))
                    .foregroundStyle(selected ? palette.bg : palette.muted)
                Text("\(Dates.dayOfMonth(key))")
                    .font(palette.mono(14, weight: isToday && !selected ? .bold : .medium))
                    .foregroundStyle(selected ? palette.bg : isToday ? palette.accent : palette.ink)
                ProgressDot(done: done, total: tasks.count, dimmed: selected)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .background(selected ? palette.ink : Color.clear, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The week's dot doubles as a tiny progress ring: muted when untouched, filled once the
/// day is done.
private struct ProgressDot: View {
    let done: Int
    let total: Int
    var dimmed = false
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            if total > 0 {
                Circle().fill(palette.muted)
                Circle()
                    .trim(from: 0, to: CGFloat(done) / CGFloat(total))
                    .stroke(palette.accent, lineWidth: 3.5)
                    .rotationEffect(.degrees(-90))
                    .padding(1.75)
            }
        }
        .frame(width: 7, height: 7)
        .clipShape(Circle())
        .opacity(total > 0 && done < total && dimmed ? 0.75 : 1)
    }
}

/// How the day is going: a word for it, the count, and a bar. Follows the goal filter,
/// so filtering to one goal narrows the count to that goal.
struct ProgressSummary: View {
    let done: Int
    let total: Int
    let scope: String?
    /// Today's all-done bonus, shown as a chest at the bar's end.
    var bonus: BonusState? = nil
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if total > 0 {
            let complete = done == total
            let label = lang.t(Self.labelKey(done: done, total: total))
            HStack(spacing: 10) {
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(scope.map { "\($0) · \(label)" } ?? label)
                            .font(palette.ui(12, weight: .semibold))
                            .foregroundStyle(complete ? palette.accent : palette.muted)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(done)/\(total)")
                            .font(palette.mono(12))
                            .foregroundStyle(palette.muted)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.line)
                            Capsule().fill(palette.accent)
                                .frame(width: proxy.size.width * CGFloat(done) / CGFloat(total))
                        }
                    }
                    .frame(height: 8)
                    .animation(.spring(response: 0.42, dampingFraction: 0.62), value: done)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(lang.t("progress.aria", ["done": "\(done)", "total": "\(total)"]))
                if let bonus { BonusChest(state: bonus) }
            }
        }
    }

    static func labelKey(done: Int, total: Int) -> String {
        if done == 0 { return "progress.notStarted" }
        if done == total { return "progress.allDone" }
        let ratio = Double(done) / Double(total)
        if ratio < 0.5 { return "progress.gettingGoing" }
        if ratio == 0.5 { return "progress.halfway" }
        return "progress.nearlyThere"
    }
}

/// Only on today: the streak is about today whichever day you're looking at.
private struct StreakLine: View {
    let streak: Streak
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 13))
                .opacity(streak.includesToday ? 1 : 0.6)
            Text(lang.t("streak.days", n: streak.current))
            if !streak.includesToday {
                Text("· " + lang.t("streak.keepGoing"))
                    .foregroundStyle(palette.muted)
                    .fontWeight(.regular)
            }
        }
        .font(palette.ui(12, weight: .medium))
        .foregroundStyle(palette.accent)
    }
}

private struct DayBody: View {
    @Environment(AppModel.self) private var model
    let view: DayView
    let date: DateKey
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if date == world.today && world.game.starterEgg != nil { StarterCard().padding(.top, 14) }
        if view.tasks.isEmpty && world.awaitingFirstTask {
            // A new hatchery: the blind box it is about to get, faded, and what brings it.
            VStack(spacing: 4) {
                EggBoxView(height: 96).opacity(0.4).padding(.bottom, 14)
                Text(lang.t("starter.empty"))
                    .font(palette.ui(16, weight: .semibold))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 56)
            .padding(.bottom, 60)
        } else if view.tasks.isEmpty {
            VStack(spacing: 4) {
                PixelView(sprite: world.faceSprite, size: 76).padding(.bottom, 10)
                Text(lang.t("task.emptyHeadline"))
                    .font(palette.display(17))
                    .foregroundStyle(palette.ink)
                Text(lang.t("task.emptyBody", ["date": lang.headline(date)]))
                    .font(palette.ui(14))
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
            .padding(.bottom, 60)
        }
        ForEach(Array(view.sections.enumerated()), id: \.offset) { i, section in
            sectionHeader(section.kind)
                .padding(.top, i == 0 ? 14 : 18)
                .padding(.bottom, 8)
            ForEach(section.tasks) { task in
                TaskRow(task: task, date: date, hideGoal: { if case .goal = section.kind { return true } else { return false } }())
            }
        }
        // Up next: on today only, the few waiting tasks with the closest deadlines.
        if date == world.today && !world.upNext.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel(text: lang.t("upNext.title"))
                    Spacer()
                    Button(lang.t("upNext.all")) { model.tab = .missions }
                        .font(palette.ui(13, weight: .medium))
                        .foregroundStyle(palette.accent)
                }
                .padding(.bottom, 2)
                ForEach(world.upNext, id: \.id) { item in
                    UpNextRow(item: item)
                }
            }
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .padding(.top, 18)
        }
    }

    @ViewBuilder
    private func sectionHeader(_ kind: DayView.SectionKind) -> some View {
        switch kind {
        case .earlier:
            SectionLabel(text: lang.t("day.fromEarlier"), color: palette.accent)
        case .timed:
            SectionLabel(text: lang.t("task.timedSection"))
        case .goal(let goal):
            HStack(spacing: 6) {
                GoalMark(icon: goal.icon, color: palette.goal(world.colorSlot(goal)), size: 11, dot: 6)
                SectionLabel(text: goal.name)
            }
        case .others:
            HStack(spacing: 6) {
                Circle().fill(palette.muted).frame(width: 6, height: 6)
                SectionLabel(text: lang.t("common.others"))
            }
        }
    }
}

private struct AddButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        Button {
            model.openAddTask()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(palette.onAccent)
                .frame(width: 54, height: 54)
                .background(palette.accent, in: Circle())
                .shadow(color: palette.accent.opacity(0.4), radius: 9, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 20)
        // Up out of the Undo bar's way while it shows.
        .padding(.bottom, 14 + (model.undo != nil ? UndoBar.height : 0))
        .animation(.easeOut(duration: 0.2), value: model.undo != nil)
        .accessibilityLabel(lang.t("task.new"))
    }
}

/// The starter egg's signpost, on today while it waits: the way to its blind box on the Pet tab;
/// once that is open, what earns the star to hatch it; and once there is one, the way back, to
/// the hatch button. Gone once it hatches.
private struct StarterCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if let egg = world.game.starterEgg {
            let shut = egg.species == nil
            let ready = shut || world.balance >= Game.feedCost
            let step = shut ? "open" : ready ? "ready" : "earn"
            Button {
                guard ready else { return }
                model.select(egg.id)
                model.tab = .pet
            } label: {
                HStack(spacing: 12) {
                    if shut { EggBoxView(height: 36) } else { PixelView(sprite: Sprites.sprite(egg.species, .egg), size: 36) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(lang.t("starter.\(step)")).font(palette.ui(14, weight: .semibold)).foregroundStyle(palette.ink)
                        Text(lang.t("starter.\(step)Sub")).font(palette.ui(12)).foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 0)
                    if ready {
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accent)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(ready ? palette.accent : palette.line, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!ready)
        }
    }
}
