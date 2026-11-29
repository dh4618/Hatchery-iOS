// Saying when a repeat happens, in either language.
//
// Takes the translate function and the weekday abbreviations, so the summary reads
// naturally in both languages — including the list separator, which is 、 rather than a
// comma in Chinese.

public typealias Translate = (_ key: String, _ vars: [String: String]) -> String

public enum Summaries {
    /// "Every day", "Weekdays", "Weekends", or the days Monday-first.
    /// `weekdayAbbr` is Monday-first, as `Schedule.weekdayOrder`.
    public static func days(_ days: [Int]?, t: Translate, weekdayAbbr: [String]) -> String {
        let set = Set((days?.isEmpty == false) ? days! : Schedule.allDays)
        if set.count == 7 { return t("days.everyDay", [:]) }
        if set == [1, 2, 3, 4, 5] { return t("days.weekdays", [:]) }
        if set == [0, 6] { return t("days.weekends", [:]) }
        return Schedule.weekdayOrder
            .filter(set.contains)
            .map { weekdayAbbr[Schedule.weekdayOrder.firstIndex(of: $0)!] }
            .joined(separator: t("common.listSep", [:]))
    }

    public static func repeating(_ r: RepeatingTask, t: Translate, weekdayAbbr: [String], english: Bool) -> String {
        guard r.isMonthly else { return days(r.days, t: t, weekdayAbbr: weekdayAbbr) }
        // 31 is always the last day of the month, since shorter months clamp onto it, so
        // it reads better named than as a date most months don't have.
        let list = r.monthDaysOrFirst.sorted()
            .map { $0 == 31 ? t("days.monthEnd", [:]) : t("days.dayOfMonth", ["day": english ? ordinal($0) : String($0)]) }
            .joined(separator: t("common.listSep", [:]))
        return t("days.monthlyOn", ["days": list])
    }

    /// "1st", "2nd", "3rd", "4th", "11th", "21st" — English ordinals. Languages that do not
    /// inflect them get the bare number, and their pattern adds whatever marker they need.
    public static func ordinal(_ n: Int) -> String {
        let tens = n % 100
        if (11...13).contains(tens) { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }
}
