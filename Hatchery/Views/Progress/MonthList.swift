import SwiftUI
import HatcheryStore

/// Each category and, under it, how much of each of its repeats was done, then how often each
/// one-off was. Missions follow, each as far as it got.
struct MonthList: View {
    let recap: Recap
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let sections = recap.report.all.filter { $0.goal?.isMission != true }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                ReportGroup(first: index == 0) {
                    SectionHeading(section: section)
                    ForEach(section.repeats, id: \.id) { share($0.name, $0.done, $0.due) }
                    ForEach(section.oneOffs, id: \.key) { row in
                        line(row.name, value: row.count == 0 ? "—" : lang.t("report.times", n: row.count), muted: row.count == 0)
                    }
                }
            }
            if !recap.missions.isEmpty {
                ReportGroup(first: sections.isEmpty) {
                    GroupHeading(name: lang.t("category.missions"), color: palette.accent, done: 0, due: 0, note: "") {
                        Image(systemName: "flag").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accent)
                    }
                    ForEach(recap.missions, id: \.goal.id) { share($0.goal.name, $0.done, $0.total) }
                }
            }
        }
        .padding(.top, 16)
    }

    private func share(_ name: String, _ done: Int, _ due: Int) -> some View {
        line(name, value: "\(Report.percent(done: done, due: due))%", outOf: lang.t("report.outOf", ["done": "\(done)", "due": "\(due)"]))
    }

    private func line(_ name: String, value: String, outOf: String = "", muted: Bool = false) -> some View {
        HStack(spacing: 0) {
            Text(name)
                .font(palette.ui(14))
                .foregroundStyle(muted ? palette.muted : palette.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
            if !outOf.isEmpty { Text(outOf).font(palette.ui(12)).foregroundStyle(palette.muted) }
            Text(value)
                .font(palette.ui(13, weight: muted ? .regular : .semibold))
                .foregroundStyle(muted ? palette.muted : palette.ink)
                .frame(width: 50, alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.vertical, 3)
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
    }
}
