// The daily quest, as the web app's game.js has it.
//
// Stars come from the daily quest. Ticking tasks reaches its milestones — one task, three,
// five — and each pays its stars once a day, when you collect it. A tick counts on the day it
// was ticked, not the day its task is on, so a day pays at most `Quest.max`, however many
// tasks are ticked.
//
// A collected reward is kept. Unticking afterwards doesn't take it back, and ticking again
// doesn't pay it twice: what was collected is written down per day (`Game.claims`), and the
// stars are worked out from that list, so two devices collecting the same reward pay once.
//
// The all-done bonus: finish every task on today's page — at least `Quest.bonusMinimum` of
// them, so one small task can't earn it — and a chest pays `Quest.bonusStars` more. Once
// collected it is kept, even if more tasks are added to the day after. Today's or nothing —
// not collected by midnight, it's gone. Whether today is all done
// is the caller's to say, since which tasks a day has is the schedule's business.

public struct Milestone: Hashable, Sendable {
    /// How many tasks reach it.
    public var at: Int
    /// What it pays.
    public var stars: Int

    public init(at: Int, stars: Int) { self.at = at; self.stars = stars }
}

public enum Quest {
    public static let milestones = [Milestone(at: 1, stars: 1), Milestone(at: 3, stars: 2), Milestone(at: 5, stars: 2)]
    /// The most a day's milestones pay.
    public static let max = milestones.reduce(0) { $0 + $1.stars }
    /// What the all-done bonus pays.
    public static let bonusStars = 1
    /// How many tasks a day needs for its all-done bonus: the second milestone's count.
    public static let bonusMinimum = 3

    /// Whether a day with `tasks` tasks, `done` of them ticked, has earned its bonus.
    public static func earnsBonus(tasks: Int, done: Int) -> Bool {
        tasks >= bonusMinimum && done >= tasks
    }

    /// One milestone of one day: reached, and collected.
    public struct Step: Hashable, Sendable {
        public var milestone: Milestone
        public var reached: Bool
        public var claimed: Bool
        public var at: Int { milestone.at }
        public var stars: Int { milestone.stars }
    }

    /// One day's quest: how many tasks were ticked that day, and where each milestone stands.
    public struct Day: Hashable, Sendable {
        public var date: DateKey
        public var ticked: Int
        public var steps: [Step]
        /// The stars that day has paid.
        public var collected: Int { steps.filter(\.claimed).reduce(0) { $0 + $1.stars } }
        public var max: Int { Quest.max }
    }

    public static func day(_ days: [DateKey: HatcheryCore.Day], game: Game, date: DateKey) -> Day {
        let ticked = DailyStars.counts(days).byDay[date] ?? 0
        let claimed = game.claims[date] ?? []
        return Day(date: date, ticked: ticked, steps: milestones.map {
            Step(milestone: $0, reached: ticked >= $0.at, claimed: claimed.contains($0.at))
        })
    }

    /// A reward reached and not yet collected.
    public struct Reward: Hashable, Sendable {
        public var date: DateKey
        public var at: Int
        public var stars: Int

        public init(date: DateKey, at: Int, stars: Int) { self.date = date; self.at = at; self.stars = stars }
    }

    /// Rewards waiting, oldest first: today's, and any left on an earlier day since the quest
    /// began — ticked on another device, or the app closed before Collect. None before the
    /// quest has begun, and none for a day still to come.
    public static func pending(_ days: [DateKey: HatcheryCore.Day], game: Game, today: DateKey) -> [Reward] {
        guard let from = game.questFrom else { return [] }
        return DailyStars.counts(days).byDay.keys.sorted().filter { $0 >= from && $0 <= today }.flatMap { date in
            day(days, game: game, date: date).steps.filter { $0.reached && !$0.claimed }
                .map { Reward(date: date, at: $0.at, stars: $0.stars) }
        }
    }
}

/// Today's all-done bonus.
public enum BonusState: String, Hashable, Sendable {
    /// Not every task today is done.
    case locked
    /// Every task is done, and the chest is waiting.
    case ready
    /// Collected today.
    case claimed
}

extension Game {
    /// Every star the quest has paid: its milestones, the bonuses, and the mission chests.
    public var questStars: Int {
        let milestones = claims.values.reduce(0) { n, ats in
            n + Quest.milestones.filter { ats.contains($0.at) }.reduce(0) { $0 + $1.stars }
        }
        return milestones + bonus.count * Quest.bonusStars + missionChests.values.reduce(0, +)
    }

    /// Collect one reward: nil unless it is waiting.
    public func claimingReward(_ days: [DateKey: Day], today: DateKey, date: DateKey, at: Int) -> Game? {
        guard Quest.pending(days, game: self, today: today).contains(where: { $0.date == date && $0.at == at }) else { return nil }
        let had = claims[date] ?? []
        var next = self
        next.claims[date] = Quest.milestones.map(\.at).filter { $0 == at || had.contains($0) }
        return next
    }

    public func bonusState(today: DateKey, allDone: Bool) -> BonusState {
        if bonus.contains(today) { return .claimed }
        return allDone && questFrom != nil ? .ready : .locked
    }

    public func claimingBonus(today: DateKey, allDone: Bool) -> Game? {
        guard bonusState(today: today, allDone: allDone) == .ready else { return nil }
        var next = self
        next.bonus = (bonus + [today]).sorted()
        return next
    }

    /// Starting the hatchery and the quest. A new save gets both at once: the quest from
    /// today, and the baseline at what the old rules count with it, so stars start at zero. A
    /// save from before the quest gets `questFrom` alone — today's ticks then count toward
    /// today's quest instead, and are paid again by collecting it. Nil when there is nothing
    /// to start.
    public func startingQuest(_ days: [DateKey: Day], today: DateKey) -> Game? {
        if questFrom != nil && baseline != nil { return nil }
        var next = self
        next.questFrom = questFrom ?? today
        if next.baseline == nil { next.baseline = DailyStars.counted(days, game: next, today: today) }
        return next
    }
}

extension Game {
    /// Every reward collected on any of `all`, per day, in milestone order.
    static func unionOfClaims(_ all: [[DateKey: [Int]]]) -> [DateKey: [Int]] {
        var out: [DateKey: [Int]] = [:]
        for claims in all {
            for (date, ats) in claims {
                let had = out[date] ?? []
                out[date] = Quest.milestones.map(\.at).filter { had.contains($0) || ats.contains($0) }
            }
        }
        return out
    }
}
