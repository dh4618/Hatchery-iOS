// Hidden achievements, as the web app's game.js has them.
//
// Some pets never come out of a store egg: each comes from a hidden achievement instead — the
// art names which (`from`, `Sprites.from`) — and arrives as an egg of its own the first time
// that achievement is met. Nothing lists them; the collection shows such a pet greyed out, with
// a hint. History counts: a best streak, a project and a long run of an every-day task from
// before any of this still earn their egg.

public struct Achievement: Hashable, Sendable {
    public enum Kind: String, Sendable { case streak, project, daily }
    /// A name, fixed: the art's `from` and every save's `gifts` refer to it, so `streak-5`
    /// keeps its id if its streak becomes seven days.
    public var id: String
    public var kind: Kind
    /// The number it takes. Tuning, like the egg price, and expected to change.
    public var at: Int
}

public enum Achievements {
    public static let streakEggs = [5, 10]
    /// A project goal achieved with at least this many of its tasks ticked.
    public static let projectTasks = 5
    /// Days running that an every-day repeating task is done.
    public static let dailyRun = 30

    public static let all = [
        Achievement(id: "streak-5", kind: .streak, at: streakEggs[0]),
        Achievement(id: "streak-10", kind: .streak, at: streakEggs[1]),
        Achievement(id: "project", kind: .project, at: projectTasks),
        Achievement(id: "daily-30", kind: .daily, at: dailyRun),
    ]

    /// What the achievements are judged on, all of it read from what is already saved.
    public struct Facts: Hashable, Sendable {
        /// The best run of days with something ticked, ever.
        public var streak: Int
        /// The most ticked tasks under one project goal that has been achieved.
        public var project: Int
        /// The longest run of days an every-day repeating task was done, ever.
        public var daily: Int
        /// How many tasks there are, of any kind: the first brings the starter egg
        /// (Game.starter).
        public var tasks: Int

        public init(streak: Int, project: Int, daily: Int, tasks: Int = 0) {
            self.streak = streak; self.project = project; self.daily = daily; self.tasks = tasks
        }
    }

    public static func facts(days: [DateKey: Day], recurring: [RepeatingTask], goals: [Goal], today: DateKey,
                             undated: Int = 0) -> Facts {
        let streak = Streak(days: days, today: today).longest

        // Which goal each task belongs to: repeating tasks by their goalId, one-off tasks by
        // theirs. A project counts every tick of its tasks.
        var goalOf: [String: String] = [:]
        for r in recurring { if let g = r.goalId, !g.isEmpty { goalOf[r.id] = g } else { goalOf[r.id] = nil } }
        for key in days.keys.sorted() {
            for t in days[key]!.oneOff { if let g = t.goalId, !g.isEmpty { goalOf[t.id] = g } else { goalOf[t.id] = nil } }
        }
        let projects = Set(goals.filter { $0.kind == "project" && !($0.achievedDate ?? "").isEmpty }.map(\.id))
        var perGoal: [String: Int] = [:]
        for day in days.values {
            for (id, done) in day.completed where done {
                if let goal = goalOf[id], projects.contains(goal) { perGoal[goal, default: 0] += 1 }
            }
        }
        let project = perGoal.values.max() ?? 0

        // Every-day repeats: weekly on all seven days, walked from when each began to when it
        // ended, or today. A day it was skipped, or not done, ends the run.
        var daily = 0
        for r in recurring {
            guard !r.isMonthly, let created = r.createdDate, !created.isEmpty else { continue }
            let weekdays = (r.days?.isEmpty == false) ? r.days! : [0, 1, 2, 3, 4, 5, 6]
            guard (0...6).allSatisfy(weekdays.contains) else { continue }
            let last = (r.endDate.map { !$0.isEmpty && $0 < today } ?? false) ? r.endDate! : today
            var run = 0
            var date = created
            while date <= last {
                run = days[date]?.completed[r.id] == true ? run + 1 : 0
                daily = Swift.max(daily, run)
                date = Dates.addDays(date, 1)
            }
        }
        let tasks = recurring.count + undated + days.values.reduce(0) { $0 + $1.oneOff.count }
        return Facts(streak: streak, project: project, daily: daily, tasks: tasks)
    }

    /// The achievements met, in order.
    public static func earned(_ facts: Facts) -> [String] {
        all.filter { a in
            switch a.kind {
            case .streak: facts.streak >= a.at
            case .project: facts.project >= a.at
            case .daily: facts.daily >= a.at
            }
        }.map(\.id)
    }

    /// An earned egg not yet arrived: the achievement, and the pet it brings; nil for the
    /// starter's, still in its blind box.
    public struct Gift: Hashable, Sendable {
        public var id: String
        public var species: String?
        public init(id: String, species: String?) { self.id = id; self.species = species }
    }

    /// A pet not yet had, and the achievement it comes from, if any.
    public struct Unmet: Hashable, Sendable {
        public var species: String
        public var from: String?
        public init(species: String, from: String?) { self.species = species; self.from = from }
    }
}

extension Game {
    /// The eggs earned and not yet arrived: an achievement met, a pet drawn that comes from it,
    /// and its egg not yet given. In achievement order — after the starter egg: the first
    /// task's gift to a hatchery with no pets at all, so one started before it never gets one.
    public func giftsWaiting(_ facts: Achievements.Facts, from: [String: String] = Sprites.from) -> [Achievements.Gift] {
        let given = Set(gifts)
        let starter = facts.tasks > 0 && !given.contains(Game.starterGift) && eggs.isEmpty && creatures.isEmpty
            ? [Achievements.Gift(id: Game.starterGift, species: nil)] : []
        return starter + Achievements.earned(facts).filter { !given.contains($0) }.compactMap { id in
            Sprites.speciesIds.first { from[$0] == id }.map { Achievements.Gift(id: id, species: $0) }
        }
    }

    /// The starter egg, until the hatchery's first pet hatches: still in its blind box (no
    /// species yet), then an egg.
    public var starterEgg: Entry? {
        guard gifts.contains(Game.starterGift), creatures.isEmpty else { return nil }
        return eggs.first { $0.species != nil } ?? eggs.first
    }

    /// Taking an earned egg in: an opened egg of its pet, from scratch — the starter's still in
    /// its blind box — and the achievement written down so it never pays again. Nil when it isn't waiting — and when the shelf is
    /// full, which is how it waits on the doorstep until a hatch makes room.
    public func acceptingGift(_ id: String, eggId: String, facts: Achievements.Facts,
                              from: [String: String] = Sprites.from) -> Game? {
        guard let gift = giftsWaiting(facts, from: from).first(where: { $0.id == id }),
              eggs.count < Game.maxEggs else { return nil }
        var next = self
        next.eggs.append(Entry(id: eggId, species: gift.species, progress: 0))
        next.gifts.append(id)
        return next
    }

    /// The pets not yet had — no egg of one, no creature — for the collection to show greyed
    /// out, each with the achievement it comes from, if any. An archived pet is not among
    /// them: there is no meeting one any more.
    public func undiscovered(from: [String: String] = Sprites.from, archived: [String] = Sprites.archived) -> [Achievements.Unmet] {
        let had = Set((eggs + creatures).compactMap(\.species))
        return Sprites.speciesIds.filter { !had.contains($0) && !archived.contains($0) }
            .map { Achievements.Unmet(species: $0, from: from[$0]) }
    }

    /// Lists joined, each entry once, in the order first seen.
    static func union(_ lists: [[String]]) -> [String] {
        var seen = Set<String>()
        return lists.flatMap { $0 }.filter { seen.insert($0).inserted }
    }
}
