// Stars before the daily quest, as the web app's game.js has them.
//
// Before the quest (Quest.swift), every tick earned a star of its own, at most
// `Game.dailyStars` a day, counted on the day it was ticked (`Day.tickedOn`); a tick saved
// before that was recorded has no day and no limit. Unticks after spending were owed back
// from coming days' limits (`debts`). Those stars are kept: ticks from before `questFrom`
// still count under these rules, and nothing from that day on does, because the quest pays
// for those.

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

    /// What ticks earned under the old rules, before the baseline: the ticks with no day,
    /// all of them, and each day's up to its limit, for days before the quest began. A day
    /// still to come earns nothing yet.
    public static func counted(_ days: [DateKey: Day], game: Game, today: DateKey) -> Int {
        let c = counts(days)
        return c.untimed + c.byDay.reduce(0) { n, entry in
            let questDay = game.questFrom.map { entry.key >= $0 } ?? false
            return entry.key <= today && !questDay ? n + min(entry.value, game.dailyLimit(on: entry.key)) : n
        }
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

    /// Unticking a task from before the quest, after its star was spent, leaves the ticks
    /// having earned less than was spent. The balance stays at zero and the shortfall is let
    /// off. (It used to come off coming days' limits as a debt; the quest has no limit to take
    /// it from, and its own rewards are never taken back.) Nil when nothing is owed, and
    /// before the hatchery has started.
    public func settlingDebt(total: Int) -> Game? {
        guard baseline != nil else { return nil }
        let owed = spent - forgiven - stars(total: total).earned
        guard owed > 0 else { return nil }
        var next = self
        next.forgiven += owed
        return next
    }
}
