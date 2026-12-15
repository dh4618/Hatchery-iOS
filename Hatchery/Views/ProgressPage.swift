import SwiftUI
import HatcheryStore

/// How a week or a month scored, per goal. The day page answers "how is today going";
/// this answers "have I actually been doing this".
///
/// Repeats and on-demand tasks are shown differently on purpose. A repeat has a schedule,
/// so it can be scored. Laundry has none: "3 times this month" is the whole truth about
/// it, and dividing that by an invented target would turn it into a failure.
struct ProgressPage: View {
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var mode = "week"
    /// 0 is the period containing today; negative steps back. There is no positive: a
    /// report on days that haven't happened would be all misses.
    @State private var offset = 0

    var body: some View {
        let period = self.period
        // Days after today haven't happened, so they are not misses.
        let last = min(period.end, world.today)
        let report = Report(dates: Dates.range(period.start, last), log: world.log, goals: world.goals, presets: world.presets)
        let sections = coloured(report)
        TabScaffold {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    StreakCard(streak: world.streak)
                    Segmented(options: [(value: "week", label: lang.t("report.week")), (value: "month", label: lang.t("report.month"))],
                              selection: Binding(get: { mode }, set: { mode = $0; offset = 0 }))
                    HStack(spacing: 8) {
                        IconButton(symbol: "chevron.left", size: 16, label: lang.t("report.prev")) { offset -= 1 }
                        HStack(spacing: 6) {
                            Text(label(period))
                            if period.end > world.today {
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
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                    if sections.isEmpty {
                        EmptyNote(text: lang.t("report.empty"), padding: 20)
                    }
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, entry in
                        ReportSection(section: entry.section, color: entry.color)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 2)
                .padding(.bottom, 30)
            }
        }
    }

    /// Goals in order, then "Others", each with the colour it is drawn in.
    private func coloured(_ report: Report) -> [(section: Report.Section, color: Color)] {
        var list: [(section: Report.Section, color: Color)] = []
        for section in report.sections { list.append((section, palette.goal(world.colorSlot(section.goal)))) }
        if let others = report.others { list.append((others, palette.muted)) }
        return list
    }

    private var period: (start: DateKey, end: DateKey) {
        if mode == "week" {
            let start = Dates.startOfWeek(Dates.addDays(world.today, offset * 7))
            return (start, Dates.addDays(start, 6))
        }
        let p = Dates.parse(world.today)
        let index = p.year * 12 + (p.month - 1) + offset
        let start = Dates.key(year: index / 12, month: index % 12 + 1, day: 1)
        return (start, Dates.addDays(start, Dates.daysInMonth(start) - 1))
    }

    private func label(_ period: (start: DateKey, end: DateKey)) -> String {
        if mode == "month" { return lang.monthYear(period.start) }
        if offset == 0 { return lang.t("report.thisWeek") }
        return "\(lang.shortDate(period.start)) – \(lang.shortDate(period.end))"
    }
}

/// Above the period switch because it belongs to no period: the streak is a running fact
/// about today.
private struct StreakCard: View {
    let streak: Streak
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let live = streak.current > 0
        HStack(spacing: 12) {
            Image(systemName: "flame.fill").font(.system(size: 19))
            VStack(alignment: .leading, spacing: 2) {
                Text(live ? lang.t("streak.days", n: streak.current) : lang.t("streak.none"))
                    .font(palette.display(16))
                Text(!live ? lang.t("streak.startToday")
                     : !streak.includesToday ? lang.t("streak.keepGoing")
                     : lang.bestRunText(streak.longest))
                    .font(palette.ui(12))
                    .foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            // The best run only earns its space once it is better than now.
            if live && !streak.includesToday && streak.longest > streak.current {
                Text(lang.bestRunText(streak.longest)).font(palette.mono(11)).foregroundStyle(palette.muted)
            }
        }
        .foregroundStyle(live ? palette.accent : palette.muted)
        .padding(14)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
        .padding(.bottom, 16)
    }
}

private struct ReportSection: View {
    let section: Report.Section
    let color: Color
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(section.goal?.name ?? lang.t("common.others"))
                    .font(palette.display(15))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 6)
                if section.due > 0 { score(section.done, section.due) }
            }
            if !section.repeats.isEmpty {
                kind(lang.t("manage.repeatedSection"))
                ForEach(section.repeats, id: \.id) { row in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(row.name).font(palette.ui(14)).foregroundStyle(palette.ink)
                            Spacer(minLength: 6)
                            score(row.done, row.due)
                        }
                        // Filled against a hollow ring, not two colours: the difference has
                        // to survive being read at a glance.
                        FlowLayout(spacing: 4) {
                            ForEach(Array(row.dots.enumerated()), id: \.offset) { _, hit in
                                Circle()
                                    .strokeBorder(color, lineWidth: 1.5)
                                    .background(Circle().fill(hit ? color : Color.clear))
                                    .frame(width: 8, height: 8)
                                    .opacity(hit ? 1 : 0.4)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(lang.t("report.dotsAria", ["done": "\(row.done)", "due": "\(row.due)"]))
                    }
                    .padding(.vertical, 7)
                }
            }
            if !section.oneOffs.isEmpty {
                kind(lang.t("report.onDemand"))
                ForEach(section.oneOffs, id: \.key) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(row.name).font(palette.ui(14))
                        Spacer(minLength: 6)
                        // A dash rather than "0×": a template not reached for is an absence,
                        // not a score of nothing.
                        Text(row.count > 0 ? lang.t("report.times", n: row.count) : "—").font(palette.mono(12))
                    }
                    .foregroundStyle(row.count == 0 ? palette.muted : palette.ink)
                    .padding(.vertical, 7)
                }
            }
        }
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
        .padding(.top, 20)
    }

    private func score(_ done: Int, _ due: Int) -> some View {
        Text(lang.t("report.consistency", ["done": "\(done)", "due": "\(due)", "pct": "\(Report.percent(done: done, due: due))"]))
            .font(palette.mono(12))
            .foregroundStyle(palette.muted)
            .lineLimit(1)
    }

    private func kind(_ text: String) -> some View {
        SectionLabel(text: text, size: 10).padding(.top, 14).padding(.bottom, 6)
    }
}

private extension Lang {
    /// "Best: 3 days", or "Best: 1 day".
    func bestRunText(_ n: Int) -> String { n == 1 ? t("streak.bestOne") : t("streak.best", n: n) }
}
