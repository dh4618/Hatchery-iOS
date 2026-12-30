// What a week or a month came to, as the pet on the Progress tab reports it: the good news
// first. The scores and the misses are under it, in the report (Report.swift), and the two
// are counted from the same tasks, so they cannot disagree.
//
// Everything here is something that happened. Falling behind an earlier week is not
// mentioned; being ahead of one is.
//
// The Android app has the same rules (core/.../Recap.kt), with the same names and numbers.

/// The week or month the Progress tab shows.
public struct Period: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable { case week, month }
    public var kind: Kind
    public var start: DateKey
    public var end: DateKey
    /// The last day counted: `end`, or today while the period is under way. Days after today
    /// haven't happened, so they are not misses.
    public var last: DateKey
    public var isCurrent: Bool

    /// - Parameter offset: 0 is the period containing today, -1 the one before it.
    public init(_ kind: Kind, offset: Int, today: DateKey) {
        self.kind = kind
        start = Period.start(kind, offset: offset, today: today)
        end = Dates.addDays(Period.start(kind, offset: offset + 1, today: today), -1)
        isCurrent = start <= today && today <= end
        last = min(end, today)
    }

    public var dates: [DateKey] { Dates.range(start, last) }

    /// What this one is compared with: the one before it, whole — or, while this one is under
    /// way, only as far as this one has got, so a Tuesday is not held against a full week.
    public var before: [DateKey] {
        let first = kind == .week ? Dates.addDays(start, -7) : Period.start(.month, offset: -1, today: start)
        let whole = Dates.range(first, Dates.addDays(start, -1))
        return isCurrent ? Array(whole.prefix(dates.count)) : whole
    }

    private static func start(_ kind: Kind, offset: Int, today: DateKey) -> DateKey {
        if kind == .week { return Dates.startOfWeek(Dates.addDays(today, offset * 7)) }
        let p = Dates.parse(today)
        let index = p.year * 12 + (p.month - 1) + offset
        return Dates.key(year: index / 12, month: index % 12 + 1, day: 1)
    }
}

public struct Recap: Sendable {
    /// A mission, as far as it had got by the end of the period.
    public struct Mission: Hashable, Sendable {
        public var goal: Goal
        public var done: Int
        public var total: Int
        /// The day it was achieved, if that was in the period or before its end.
        public var finished: DateKey?
    }

    /// The longest run of days with something ticked, reached in the period.
    public struct Record: Hashable, Sendable {
        public var days: Int
        /// The best run before it.
        public var was: Int
    }

    /// A day of the period: what was done on it, out of that and the repeats missed. A one-off
    /// has no schedule to miss, so it only ever adds.
    public struct DayFill: Hashable, Sendable {
        public var date: DateKey
        public var done: Int
        public var total: Int
        public var isFull: Bool { total > 0 && done == total }
    }

    public struct Busiest: Hashable, Sendable {
        public var date: DateKey
        public var count: Int
    }

    /// A best run is news from this many days.
    public static let recordFrom = 3
    /// A busiest day is worth naming from this many tasks.
    public static let busiestFrom = 3
    /// Repeats done at least this much are worth saying in words.
    public static let saysPercentFrom = 50

    public let period: Period
    public let report: Report
    /// Everything ticked in the period.
    public let ticked: Int
    /// How many more than the period before; nil when not more, or when there was nothing then.
    public let more: Int?
    /// The period's days so far, in order.
    public let days: [DayFill]
    /// The one day with the most done; nil when days tie for it.
    public let busiest: Busiest?
    /// Missions achieved in the period, in the order they were.
    public let finished: [Mission]
    public let record: Record?
    /// Stars collected from the daily quest, its all-done bonus and mission chests. Days from
    /// before the quest began have none.
    public let stars: Int
    /// The missions worked on in the period; while it is under way, every open one.
    public let missions: [Mission]
    /// Whether to offer today's list: a slow week, still under way, with something left today.
    /// Not a month: one day hardly moves it, and it would be offered for weeks.
    public let offersToday: Bool

    /// How much of the period's repeats were done; nil with none due.
    public var percent: Int? { report.due > 0 ? Report.percent(done: report.done, due: report.due) : nil }

    public init(period: Period, log: TaskLog, goals: [Goal], presets: [Preset], undated: [UndatedTask], game: Game) {
        self.period = period
        let report = Report(dates: period.dates, log: log, goals: goals, presets: presets)
        self.report = report
        ticked = report.ticked
        let earlier = Report(dates: period.before, log: log, goals: goals, presets: []).ticked
        more = earlier > 0 && report.ticked > earlier ? report.ticked - earlier : nil

        var perDay: [DateKey: Int] = [:]
        var missed: [DateKey: Int] = [:]
        for s in report.all {
            for r in s.repeats {
                for (date, hit) in zip(r.dates, r.dots) {
                    if hit { perDay[date, default: 0] += 1 } else { missed[date, default: 0] += 1 }
                }
            }
            for o in s.oneOffs { for date in o.dates { perDay[date, default: 0] += 1 } }
        }
        let most = perDay.values.max() ?? 0
        let busy = perDay.filter { $0.value == most }.keys
        busiest = most >= Recap.busiestFrom && busy.count == 1 ? Busiest(date: busy.first!, count: most) : nil
        days = period.dates.map { DayFill(date: $0, done: perDay[$0] ?? 0, total: (perDay[$0] ?? 0) + (missed[$0] ?? 0)) }

        let within = { (d: DateKey) in d >= period.start && d <= period.last }
        let all = goals.filter(\.isMission).compactMap { g -> (mission: Mission, touched: Bool)? in
            var done = 0, total = undated.filter { $0.goalId == g.id }.count, touched = false
            for date in log.dates {
                for t in log.days[date]!.oneOff where t.goalId == g.id {
                    total += 1
                    guard let on = log.doneOn[t.id], on <= period.last else { continue }
                    done += 1
                    if within(on) { touched = true }
                }
            }
            let finished = g.achievedDate.flatMap { $0 <= period.last ? $0 : nil }
            let open = period.isCurrent && finished == nil
            let mission = Mission(goal: g, done: done, total: total, finished: finished)
            return (mission, touched || open || finished.map(within) == true)
        }
        missions = all.filter { $0.touched && $0.mission.total > 0 }.map(\.mission)
        finished = all.map(\.mission).filter { $0.finished.map(within) == true }.stableSorted { $0.finished! < $1.finished! }

        record = Recap.record(log.days, period: period)

        let paid = { (at: Int) in Quest.milestones.first { $0.at == at }?.stars ?? 0 }
        stars = game.claims.filter { within($0.key) }.values.joined().reduce(0) { $0 + paid($1) }
            + game.bonus.filter(within).count * Quest.bonusStars
            + goals.reduce(0) { n, g in g.achievedDate.map(within) == true ? n + (game.missionChests[g.id] ?? 0) : n }

        let slow = report.ticked == 0
            || (report.due > 0 && Report.percent(done: report.done, due: report.due) < Recap.saysPercentFrom)
        offersToday = period.kind == .week && period.isCurrent && slow && log.tasks(on: log.today).contains { !log.isDone(log.today, $0.id) }
    }

    /// The best run ever, if the period is when it passed the best before it. A first run beats
    /// nothing, so it is no record; nor is one later weeks merely carry on.
    static func record(_ days: [DateKey: Day], period: Period) -> Record? {
        let active = days.filter { $0.key <= period.last && $0.value.completed.values.contains(true) }.keys.sorted()
        var best = 0
        var found: Record?
        var i = 0
        while i < active.count {
            var n = 1
            while i + n < active.count, active[i + n] == Dates.addDays(active[i], n) { n += 1 }
            if best > 0, n > best, n >= recordFrom, Dates.addDays(active[i], best) >= period.start {
                found = Record(days: n, was: best)
            }
            best = max(best, n)
            i += n
        }
        return found
    }
}
