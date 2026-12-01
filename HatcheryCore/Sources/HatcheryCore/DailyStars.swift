// The daily limit, as the web app's game.js has it.
//
// A day can earn at most `Game.dailyStars`. A tick earns its star on the day it was ticked —
// not the day its task is on — so catching up on last week, or ticking tomorrow's tasks
// today, still earns no more than the limit today. `Day.tickedOn` says which day that was.
// A tick saved before that was recorded has no day, and counts as it always did, with no
// limit: nobody's stars drop because the limit arrived.
//
// Unticking takes the star back. When there is no star to take — they have been spent —
// the debt comes off a coming day's limit instead (`Game.settlingDebt`), so a tick, a spend
// and an untick can't make a star out of nothing, and the balance never goes below zero.

public enum DailyStars {
    /// How many completed ticks were ticked on each day, and how many have no day.
    public struct Counts: Hashable, Sendable {
        public var untimed: Int
        public var byDay: [DateKey: Int]
    }

    public static func counts(_ days: [DateKey: Day]) -> Counts {
        var byDay: [DateKey: Int] = [:]
        var untimed = 0
        for day in days.values {
            for (id, done) in day.completed where done {
                if let on = day.tickedOn[id], !on.isEmpty { byDay[on, default: 0] += 1 } else { untimed += 1 }
            }
        }
        return Counts(untimed: untimed, byDay: byDay)
    }

    /// What the ticks have earned before the baseline: the ticks with no day, all of them,
    /// and each day's up to its limit. A day still to come earns nothing yet.
    public static func counted(_ days: [DateKey: Day], game: Game, today: DateKey) -> Int {
        let c = counts(days)
        return c.untimed + c.byDay.reduce(0) { n, entry in
            entry.key <= today ? n + min(entry.value, game.dailyLimit(on: entry.key)) : n
        }
    }

    /// Where today stands: stars earned against today's limit, how many were ticked (more
    /// than the limit earns nothing more), and what is taken back today and tomorrow.
    public struct Today: Hashable, Sendable {
        public var earned: Int
        public var ticked: Int
        public var limit: Int
        public var max: Int
        public var takenBack: Int
        public var tomorrowLimit: Int

        public init(earned: Int, ticked: Int, limit: Int, max: Int, takenBack: Int, tomorrowLimit: Int) {
            self.earned = earned; self.ticked = ticked; self.limit = limit; self.max = max
            self.takenBack = takenBack; self.tomorrowLimit = tomorrowLimit
        }

        /// Whether the next tick today earns a star.
        public var earnsMore: Bool { ticked < limit }
        public var isFull: Bool { limit > 0 && earned >= limit }
    }

    public static func today(_ days: [DateKey: Day], game: Game, today: DateKey) -> Today {
        let ticked = counts(days).byDay[today] ?? 0
        let limit = game.dailyLimit(on: today)
        return Today(earned: min(ticked, limit), ticked: ticked, limit: limit, max: Game.dailyStars,
                     takenBack: game.takenBack(on: today), tomorrowLimit: game.dailyLimit(on: Dates.addDays(today, 1)))
    }
}

extension Game {
    /// How many stars a day can earn, at most.
    public static let dailyStars = 5

    /// How many of `date`'s stars are taken back to pay a debt. A debt is dated the day it
    /// starts being paid; whatever one day can't take — more than a day's limit owed —
    /// carries on to the days after, one limit at a time.
    public func takenBack(on date: DateKey) -> Int {
        var pending = 0
        var at: DateKey?
        for d in debts.keys.sorted() where d <= date {
            if let at { pending = Swift.max(0, pending - Game.dailyStars * (Dates.dayNumber(d) - Dates.dayNumber(at))) }
            pending += debts[d]!
            at = d
        }
        guard let at else { return 0 }
        pending = Swift.max(0, pending - Game.dailyStars * (Dates.dayNumber(date) - Dates.dayNumber(at)))
        return Swift.min(Game.dailyStars, pending)
    }

    public func dailyLimit(on date: DateKey) -> Int { Game.dailyStars - takenBack(on: date) }

    /// When the ticks have earned less than was spent — a task unticked after its star was
    /// spent — the balance stays at zero and the shortfall comes off tomorrow's limit
    /// instead, carrying on past tomorrow if it is more than a day's worth. Nil when nothing
    /// is owed, and before the hatchery has started.
    public func settlingDebt(total: Int, today: DateKey) -> Game? {
        guard let baseline else { return nil }
        let owed = spent - forgiven - Swift.max(0, total - baseline)
        guard owed > 0 else { return nil }
        var next = self
        next.forgiven += owed
        next.debts[Dates.addDays(today, 1), default: 0] += owed
        return next
    }
}
