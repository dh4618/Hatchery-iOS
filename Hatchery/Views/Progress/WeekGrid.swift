import SwiftUI
import HatcheryStore

/// What a day was for a task. Today's not yet done is not a miss: there is time.
private enum DayMark { case done, missed, open, notDue, blank }

private let cellSize: CGFloat = 20
private let cellGap: CGFloat = 4
private let scoreWidth: CGFloat = 52

/// Every task of the week, a square for each day. Filled against hollow, not two colours: the
/// difference has to survive being read at a glance.
struct WeekGrid: View {
    let recap: Recap
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let week = Dates.range(recap.period.start, recap.period.end)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                HStack(spacing: cellGap) {
                    ForEach(Array(week.enumerated()), id: \.offset) { i, date in
                        let today = date == world.today
                        Text(lang.weekdayLetters[i])
                            .font(palette.ui(11, weight: today ? .bold : .medium))
                            .foregroundStyle(today ? palette.accent : palette.muted)
                            .frame(width: cellSize)
                    }
                }
                Color.clear.frame(width: scoreWidth, height: 1)
            }
            .padding(.top, 18)
            .accessibilityHidden(true)
            ForEach(Array(recap.report.all.enumerated()), id: \.offset) { index, section in
                ReportGroup(first: index == 0) { group(section, week: week) }
            }
            if recap.report.due > 0 { WeekKey(open: recap.period.isCurrent) }
        }
    }

    @ViewBuilder
    private func group(_ section: Report.Section, week: [DateKey]) -> some View {
        let color = world.reportColor(section.goal, palette)
        HStack(spacing: 8) {
            Rectangle().fill(color).frame(width: 10, height: 10)
            Text(section.goal?.name ?? lang.t("common.others"))
                .font(palette.display(16))
                .foregroundStyle(palette.ink)
            Spacer(minLength: 6)
            if section.due > 0 {
                Text(lang.t("report.consistency", ["done": "\(section.done)", "due": "\(section.due)",
                                                   "pct": "\(Report.percent(done: section.done, due: section.due))"]))
                    .font(palette.mono(12))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            } else if let goal = section.goal, goal.isMission, goal.isAchieved {
                HStack(spacing: 6) {
                    PixelView(sprite: Sprites.chestOpen, size: 16, tint: palette.accentHex)
                    Text(lang.t("report.missionDone")).font(palette.ui(12, weight: .medium)).foregroundStyle(palette.accent)
                }
            }
        }
        .padding(.bottom, 4)
        ForEach(section.repeats, id: \.id) { row in
            line(row.name, marks: week.map { mark(row, $0) }, color: color, muted: false,
                 aria: lang.t("report.dotsAria", ["done": "\(row.done)", "due": "\(row.due)"])) {
                Text("\(Report.percent(done: row.done, due: row.due))%").font(palette.ui(13, weight: .semibold)).foregroundStyle(palette.ink)
                Text(lang.t("report.outOf", ["done": "\(row.done)", "due": "\(row.due)"])).font(palette.ui(11)).foregroundStyle(palette.muted)
            }
        }
        ForEach(section.oneOffs, id: \.key) { row in
            let none = row.count == 0
            // A dash rather than "0×": a template not reached for is an absence, not a
            // score of nothing.
            let count = none ? "—" : lang.t("report.times", n: row.count)
            line(row.name, marks: week.map { row.dates.contains($0) ? .done : .blank }, color: color, muted: none, aria: count) {
                Text(count).font(palette.ui(13, weight: none ? .regular : .semibold)).foregroundStyle(none ? palette.muted : palette.ink)
            }
        }
    }

    private func mark(_ row: Report.Repeat, _ date: DateKey) -> DayMark {
        if date > recap.period.last { return .blank }
        guard let i = row.dates.firstIndex(of: date) else { return .notDue }
        if row.dots[i] { return .done }
        return date == world.today ? .open : .missed
    }

    private func line(_ name: String, marks: [DayMark], color: Color, muted: Bool, aria: String,
                      @ViewBuilder score: () -> some View) -> some View {
        HStack(spacing: 0) {
            Text(name)
                .font(palette.ui(14))
                .foregroundStyle(muted ? palette.muted : palette.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
            HStack(spacing: cellGap) {
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in DayCell(mark: mark, color: color, size: cellSize) }
            }
            VStack(alignment: .trailing, spacing: 0) { score() }
                .lineLimit(1)
                .frame(width: scoreWidth, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .frame(minHeight: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(aria)")
    }
}

private struct DayCell: View {
    let mark: DayMark
    let color: Color
    let size: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        let edge: CGFloat = size > 16 ? 2 : 1.5
        Group {
            switch mark {
            case .done: Bevelled(color: color, edge: edge)
            case .missed: Rectangle().strokeBorder(color.opacity(0.55), lineWidth: edge)
            case .open:
                // Each side the same: a dash at both corners and gaps between.
                let dash = (size - edge) / 5
                Rectangle().strokeBorder(color.opacity(0.85), style: StrokeStyle(lineWidth: edge, dash: [dash, dash], dashPhase: dash / 2))
            case .notDue: Rectangle().fill(palette.muted.opacity(0.3)).frame(width: 4, height: 4)
            case .blank: Color.clear
            }
        }
        .frame(width: size, height: size)
    }
}

private struct WeekKey: View {
    /// Whether today is in this week, and so can still be open.
    let open: Bool
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        ReportGroup(first: false) {
            FlowLayout(spacing: 16, lineSpacing: 6) {
                entry(.done, "report.keyDone")
                entry(.missed, "report.keyMissed")
                if open { entry(.open, "report.keyOpen") }
                entry(.notDue, "report.keyNotDue")
            }
        }
    }

    private func entry(_ mark: DayMark, _ key: String) -> some View {
        HStack(spacing: 6) {
            DayCell(mark: mark, color: palette.muted, size: 12)
            Text(lang.t(key)).font(palette.ui(12)).foregroundStyle(palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}
