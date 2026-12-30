import SwiftUI
import HatcheryStore

/// How a week or a month went. The day page answers "how is today going"; this answers "have I
/// actually been doing this". A pet and its ring say the good news first (ReportHero); under
/// it, a week shows every task day by day (WeekGrid), and a month, where that would be too much
/// to read, how much of each was done (MonthList).
///
/// Repeats and on-demand tasks are shown differently on purpose. A repeat has a schedule,
/// so it can be scored. Laundry has none: "3 times this month" is the whole truth about
/// it, and dividing that by an invented target would turn it into a failure.
struct ProgressPage: View {
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var kind: Period.Kind = Demo.progressMonth ? .month : .week
    /// 0 is the period containing today; negative steps back. There is no positive: a
    /// report on days that haven't happened would be all misses.
    @State private var offset = 0

    var body: some View {
        let recap = Recap(period: Period(kind, offset: offset, today: world.today), log: world.log, goals: world.goals,
                          presets: world.presets, undated: world.undated, game: world.game)
        TabScaffold {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Segmented(options: [(value: Period.Kind.week, label: lang.t("report.week")), (value: .month, label: lang.t("report.month"))],
                              selection: Binding(get: { kind }, set: { kind = $0; offset = 0 }))
                    HStack(spacing: 8) {
                        IconButton(symbol: "chevron.left", size: 16, label: lang.t("report.prev")) { offset -= 1 }
                        HStack(spacing: 6) {
                            Text(label(recap.period))
                            if recap.period.end > world.today {
                                Text(lang.t("report.soFar")).font(palette.ui(11)).foregroundStyle(palette.muted)
                            }
                        }
                        .font(palette.display(14, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        IconButton(symbol: "chevron.right", size: 16, label: lang.t("report.next")) { offset = min(0, offset + 1) }
                            .disabled(offset == 0)
                            .opacity(offset == 0 ? 0.35 : 1)
                    }
                    .padding(.vertical, 10)
                    ReportHero(recap: recap)
                    if recap.report.all.isEmpty && recap.missions.isEmpty {
                        EmptyNote(text: lang.t("report.empty"), padding: 24)
                    } else if kind == .week {
                        WeekGrid(recap: recap)
                    } else {
                        MonthList(recap: recap)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 2)
                .padding(.bottom, 30)
            }
        }
    }

    private func label(_ period: Period) -> String {
        if kind == .month { return lang.monthYear(period.start) }
        if offset == 0 { return lang.t("report.thisWeek") }
        return "\(lang.shortDate(period.start)) – \(lang.shortDate(period.end))"
    }
}

extension World {
    /// A goal's colour in the report: a mission wears its category's.
    func reportColor(_ goal: Goal?, _ palette: Palette) -> Color {
        palette.goal(colorSlot(goal?.isMission == true ? category(of: goal?.id) : goal))
    }
}

/// One group of the report, a hairline over every one but the first.
struct ReportGroup<Content: View>: View {
    let first: Bool
    @ViewBuilder let content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, first ? 4 : 14)
            .overlay(alignment: .top) {
                if !first { Rectangle().fill(palette.line).frame(height: 1) }
            }
            .padding(.top, first ? 0 : 14)
    }
}

/// A group's name beside its icon, in a ring filled as far as its repeats were done. One with no
/// repeats has nothing to be a share of: its icon stands on a plain tint.
struct GroupHeading<Mark: View>: View {
    let name: String
    let color: Color
    let done: Int
    let due: Int
    /// At the end instead of a share: a mission's "Done".
    let note: String
    @ViewBuilder let mark: Mark
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 11) {
            Group {
                if due > 0 {
                    Ring(done: done, total: due, color: color, width: 4.5) { mark }
                } else {
                    ZStack {
                        Circle().fill(color.opacity(0.12))
                        mark
                    }
                }
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink)
                if due > 0 {
                    Text(lang.t("report.ofRepeats", ["done": "\(done)", "due": "\(due)"])).font(palette.ui(12)).foregroundStyle(palette.muted)
                }
            }
            Spacer(minLength: 6)
            if due > 0 { Text("\(Report.percent(done: done, due: due))%").font(palette.ui(17, weight: .semibold)).foregroundStyle(palette.ink) }
            if !note.isEmpty { Text(note).font(palette.ui(13, weight: .semibold)).foregroundStyle(palette.accent) }
        }
        .padding(.bottom, 5)
        .accessibilityElement(children: .combine)
    }
}

/// The heading of a goal's group, or of the tasks with none.
struct SectionHeading: View {
    let section: Report.Section
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let goal = section.goal
        let mission = goal?.isMission == true
        let color = world.reportColor(goal, palette)
        GroupHeading(name: goal?.name ?? lang.t("common.others"), color: color, done: section.done, due: section.due,
                     note: mission && goal?.isAchieved == true ? lang.t("report.missionDone") : "") {
            if mission {
                Image(systemName: "flag").font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
            } else {
                GoalMark(icon: goal?.icon, color: color, size: 14)
            }
        }
    }
}
