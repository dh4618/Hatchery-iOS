import SwiftUI
import HatcheryStore

/// Each category's repeats as one big bar, a thin one for each task under it, and what was done
/// now and then as counts. Missions follow, each as far as it got.
struct MonthBars: View {
    let recap: Recap
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let sections = recap.report.all.filter { $0.goal?.isMission != true }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                ReportGroup(first: index == 0) { group(section) }
            }
            if !recap.missions.isEmpty {
                ReportGroup(first: sections.isEmpty) {
                    title(lang.t("category.missions")).padding(.bottom, 4)
                    ForEach(recap.missions, id: \.goal.id) { m in
                        thin(m.goal.name, m.done, m.total, world.reportColor(m.goal, palette))
                    }
                }
            }
        }
        .padding(.top, 14)
    }

    @ViewBuilder
    private func group(_ section: Report.Section) -> some View {
        let color = world.reportColor(section.goal, palette)
        let name = section.goal?.name ?? lang.t("common.others")
        if section.due > 0 {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    title(name)
                    Text(lang.t("report.outOfDone", ["done": "\(section.done)", "due": "\(section.due)"]))
                        .font(palette.ui(12))
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 8)
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text("\(Report.percent(done: section.done, due: section.due))").font(palette.ui(26, weight: .semibold))
                    Text("%").font(palette.ui(15, weight: .semibold))
                }
                .foregroundStyle(palette.ink)
            }
            .accessibilityElement(children: .combine)
            Bar(done: section.done, due: section.due, color: color, height: 16)
                .padding(.top, 8)
                .padding(.bottom, 6)
            if section.repeats.count == 1 {
                Text(lang.t("report.allFrom", ["name": section.repeats[0].name])).font(palette.ui(13)).foregroundStyle(palette.muted)
            } else {
                ForEach(section.repeats, id: \.id) { thin($0.name, $0.done, $0.due, color) }
            }
        } else {
            title(name)
        }
        if !section.oneOffs.isEmpty { counts(section.oneOffs) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(palette.display(17)).foregroundStyle(palette.ink)
    }

    private func thin(_ name: String, _ done: Int, _ due: Int, _ color: Color) -> some View {
        HStack(spacing: 0) {
            Text(name)
                .font(palette.ui(14))
                .foregroundStyle(palette.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
            Bar(done: done, due: due, color: color, height: 8).frame(maxWidth: .infinity)
            Text(lang.t("report.outOf", ["done": "\(done)", "due": "\(due)"]))
                .font(palette.ui(12))
                .foregroundStyle(palette.muted)
                .frame(width: 66, alignment: .trailing)
            Text("\(Report.percent(done: done, due: due))%")
                .font(palette.ui(13, weight: .semibold))
                .foregroundStyle(palette.ink)
                .frame(width: 48, alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.vertical, 3)
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
    }

    /// "Laundry 4×", as tags: they have no schedule to be a share of.
    private func counts(_ rows: [Report.OneOff]) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(rows, id: \.key) { row in
                let none = row.count == 0
                HStack(spacing: 4) {
                    Text(row.name)
                    Text(none ? "—" : lang.t("report.times", n: row.count)).fontWeight(.semibold)
                }
                .font(palette.ui(13))
                .foregroundStyle(none ? palette.muted : palette.ink)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(none ? Color.clear : palette.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay { if none { RoundedRectangle(cornerRadius: 8).stroke(palette.line, lineWidth: 1) } }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 8)
    }
}

private struct Bar: View {
    let done: Int
    let due: Int
    let color: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                color.opacity(0.16)
                if done > 0 && due > 0 {
                    Bevelled(color: color, edge: height > 10 ? 3 : 2).frame(width: g.size.width * CGFloat(done) / CGFloat(due))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
