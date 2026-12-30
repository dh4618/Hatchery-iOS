import SwiftUI
import HatcheryStore

/// How a week or a month went. The day page answers "how is today going"; this answers "have I
/// actually been doing this". A pet says the good news first (ReportCard); under it, a week
/// shows every task day by day (WeekGrid), and a month, where that would be too much to read,
/// how much of each category was done (MonthBars).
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
                    ReportCard(recap: recap)
                    if recap.report.all.isEmpty && recap.missions.isEmpty {
                        EmptyNote(text: lang.t("report.empty"), padding: 24)
                    } else if kind == .week {
                        WeekGrid(recap: recap)
                    } else {
                        MonthBars(recap: recap)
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

/// Filled like a pixel block: lit along the top and shaded along the bottom.
struct Bevelled: View {
    let color: Color
    var edge: CGFloat = 2

    var body: some View {
        color
            .overlay(alignment: .top) { Color.white.opacity(0.22).frame(height: edge) }
            .overlay(alignment: .bottom) { Color.black.opacity(0.16).frame(height: edge) }
    }
}
