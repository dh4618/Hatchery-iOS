import SwiftUI
import HatcheryStore

/// The month grid behind the day's headline: tap a date to go to it. Six rows of seven
/// always, so the sheet does not change height as you page through the months.
struct CalendarSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    /// The first of the month on show.
    @State private var month: DateKey = ""

    var body: some View {
        let first = month.isEmpty ? Self.firstOfMonth(model.selectedDate) : month
        let gridStart = Dates.startOfWeek(first)
        let firstMonth = Dates.parse(first).month
        VStack(spacing: 0) {
            HStack {
                Text(lang.monthYear(first))
                    .font(palette.display(17))
                    .foregroundStyle(palette.ink)
                Spacer()
                IconButton(symbol: "chevron.left", size: 17) { month = Self.shiftMonth(first, by: -1) }
                IconButton(symbol: "chevron.right", size: 17) { month = Self.shiftMonth(first, by: 1) }
                Button(lang.t("common.today")) { pick(world.today) }
                    .font(palette.ui(13, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.leading, 6)
            }
            .padding(.bottom, 16)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(0..<7, id: \.self) { i in
                    Text(lang.weekdayLetters[i])
                        .font(palette.ui(11, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .padding(.vertical, 4)
                }
                ForEach(0..<42, id: \.self) { i in
                    let key = Dates.addDays(gridStart, i)
                    cell(key, outside: Dates.parse(key).month != firstMonth)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationBackground(palette.surface)
    }

    private func cell(_ key: DateKey, outside: Bool) -> some View {
        let selected = key == model.selectedDate
        let isToday = key == world.today
        return Button {
            pick(key)
        } label: {
            Text("\(Dates.dayOfMonth(key))")
                .font(palette.mono(14, weight: selected || isToday ? .bold : .medium))
                .foregroundStyle(selected ? palette.bg : outside ? palette.muted.opacity(0.45) : palette.ink)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(selected ? palette.ink : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    if isToday && !selected {
                        RoundedRectangle(cornerRadius: 12).stroke(palette.accent, lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ key: DateKey) {
        model.selectedDate = key
        model.showCalendar = false
    }

    static func firstOfMonth(_ key: DateKey) -> DateKey {
        let p = Dates.parse(key)
        return Dates.key(year: p.year, month: p.month, day: 1)
    }

    static func shiftMonth(_ first: DateKey, by n: Int) -> DateKey {
        let p = Dates.parse(first)
        let index = p.year * 12 + (p.month - 1) + n
        return Dates.key(year: index / 12, month: index % 12 + 1, day: 1)
    }
}
