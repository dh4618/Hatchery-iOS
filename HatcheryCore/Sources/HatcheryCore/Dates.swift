// Date keys and the arithmetic on them, with no knowledge of tasks or storage.
//
// A day is a key, "YYYY-MM-DD": the local calendar date you are living in, not an
// instant. Keys compare correctly as plain strings, which every rule relies on — "is
// this before its start date" is `<` on two keys — so they stay strings, as they are in
// storage, rather than becoming `Date`s that drag a time zone into every comparison.
//
// The arithmetic is civil-calendar maths on whole days (Howard Hinnant's algorithms),
// not Foundation's Calendar. It has no time zone and no daylight saving to get wrong, it
// gives the same answer on every platform, and it is what the web app's `Date` maths
// amounts to for whole days.

public typealias DateKey = String

public enum Dates {
    /// The weekday numbering the stored data uses: 0 is Sunday, as JavaScript's getDay().
    public static let sunday = 0

    /// Days since 1970-01-01 for a civil date.
    public static func dayNumber(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = month > 2 ? month - 3 : month + 9
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The civil date for a count of days since 1970-01-01.
    public static func civil(_ dayNumber: Int) -> (year: Int, month: Int, day: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    public static func parse(_ key: DateKey) -> (year: Int, month: Int, day: Int) {
        let parts = key.split(separator: "-").map { Int($0) ?? 0 }
        return (parts.count > 0 ? parts[0] : 0, parts.count > 1 ? parts[1] : 1, parts.count > 2 ? parts[2] : 1)
    }

    public static func key(year: Int, month: Int, day: Int) -> DateKey {
        "\(year)-\(pad(month))-\(pad(day))"
    }

    public static func dayNumber(_ key: DateKey) -> Int {
        let p = parse(key)
        return dayNumber(year: p.year, month: p.month, day: p.day)
    }

    public static func key(dayNumber n: Int) -> DateKey {
        let c = civil(n)
        return key(year: c.year, month: c.month, day: c.day)
    }

    public static func addDays(_ key: DateKey, _ n: Int) -> DateKey {
        self.key(dayNumber: dayNumber(key) + n)
    }

    /// 0 is Sunday, 6 is Saturday. 1970-01-01 was a Thursday.
    public static func weekday(_ key: DateKey) -> Int {
        let w = (dayNumber(key) + 4) % 7
        return w < 0 ? w + 7 : w
    }

    public static func dayOfMonth(_ key: DateKey) -> Int { parse(key).day }

    public static func daysInMonth(_ key: DateKey) -> Int {
        let p = parse(key)
        let next = p.month == 12 ? (p.year + 1, 1) : (p.year, p.month + 1)
        return dayNumber(year: next.0, month: next.1, day: 1) - dayNumber(year: p.year, month: p.month, day: 1)
    }

    /// The Monday on or before `key`, matching the week strip.
    public static func startOfWeek(_ key: DateKey) -> DateKey {
        let w = weekday(key)
        return addDays(key, w == 0 ? -6 : 1 - w)
    }

    /// Where the week strip's arrows go from `key`, `by` weeks on or back: on, to that week's
    /// Monday; back, to its Sunday, the day nearest the one you left. Today if that week holds
    /// today, so the way back to today is one tap.
    public static func weekJump(_ key: DateKey, by weeks: Int, today: DateKey) -> DateKey {
        let monday = addDays(startOfWeek(key), weeks * 7)
        if startOfWeek(today) == monday { return today }
        return weeks < 0 ? addDays(monday, 6) : monday
    }

    /// Every key from `start` to `end` inclusive, ascending; empty if the range runs
    /// backwards, which is what a period starting after today does.
    public static func range(_ start: DateKey, _ end: DateKey) -> [DateKey] {
        guard !start.isEmpty, !end.isEmpty, start <= end else { return [] }
        return (dayNumber(start)...dayNumber(end)).map { key(dayNumber: $0) }
    }

    private static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}
