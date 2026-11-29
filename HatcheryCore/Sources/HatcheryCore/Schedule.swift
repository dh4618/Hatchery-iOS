import Foundation

// When a repeating task happens. The rule with the most ways to go quietly wrong — "the
// 31st" in a thirty-day month — so it lives here, where it is tested, rather than in a
// view.

public enum Schedule {
    public static let allDays = [0, 1, 2, 3, 4, 5, 6]
    /// Monday-first, as the week strip and the weekday chips show it. 0 is Sunday.
    public static let weekdayOrder = [1, 2, 3, 4, 5, 6, 0]
    public static let monthDays = Array(1...31)

    /// Two tasks are "the same activity" if their names match once trimmed and
    /// case-folded. Deliberately not comparing time.
    public static func sameTaskName(_ a: String?, _ b: String?) -> Bool {
        fold(a) == fold(b)
    }

    static func fold(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

extension RepeatingTask {
    public var isMonthly: Bool { freq == "monthly" }

    /// The dates of the month it falls on; the 1st if none are stored.
    public var monthDaysOrFirst: [Int] { (monthDays?.isEmpty == false) ? monthDays! : [1] }

    /// Whether it falls on a date, by its own schedule alone: inside its start and end
    /// dates, and on one of its weekdays or dates of the month. Whether it was skipped
    /// that one day is recorded on the day, and is the caller's to check.
    ///
    /// A monthly date the month does not have falls back to the month's last day, so "the
    /// 31st" still happens in February instead of being silently skipped that month.
    public func repeats(on date: DateKey) -> Bool {
        if let start = createdDate, start > date { return false }
        if let end = endDate, date > end { return false }
        if isMonthly {
            let dom = Dates.dayOfMonth(date)
            let last = Dates.daysInMonth(date)
            return monthDaysOrFirst.contains { $0 == dom || ($0 > last && dom == last) }
        }
        let active = (days?.isEmpty == false) ? days! : Schedule.allDays
        return active.contains(Dates.weekday(date))
    }
}
