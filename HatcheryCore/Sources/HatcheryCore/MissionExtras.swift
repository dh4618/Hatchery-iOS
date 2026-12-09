// The don't-forget extras of the Missions plan (docs/missions/MISSIONS-PLAN.md, section 6):
// the chest for finishing a mission (design G), and the deadline and Sunday reminders
// (designs C and F). Plan today (D) is Missions.planToday; the pet's note (E) is Up next's
// first task.

/// A mission achieved and its chest not yet collected.
public struct MissionChest: Hashable, Sendable {
    public var missionId: String
    public var name: String
    /// Its tasks done.
    public var tasks: Int
    /// What the chest pays (Missions.chestStars).
    public var stars: Int
    /// The day its first task was added or planned, if any is known.
    public var started: DateKey?

    public init(missionId: String, name: String, tasks: Int, stars: Int, started: DateKey?) {
        self.missionId = missionId; self.name = name; self.tasks = tasks; self.stars = stars; self.started = started
    }
}

extension Missions {
    /// The chests waiting: missions achieved since the account moved to missions, with a
    /// task done, whose chest nobody has collected. Goals achieved before then were paid
    /// under the old rules and pay nothing more. Reopening a mission before collecting puts
    /// its chest away; collected, it stays collected, however often it is reopened.
    public static func chestsWaiting(goals: [Goal], log: TaskLog, undated: [UndatedTask], game: Game) -> [MissionChest] {
        guard let from = game.missionsFrom else { return [] }
        return goals.compactMap { g in
            guard g.isMission, let achieved = g.achievedDate, achieved >= from, game.missionChests[g.id] == nil else { return nil }
            let done = progress(g.id, log: log, undated: undated).done
            guard done > 0 else { return nil }
            var started: DateKey?
            func note(_ d: DateKey?) { if let d { started = min(started ?? d, d) } }
            for date in log.dates {
                for t in log.days[date]!.oneOff where t.goalId == g.id { note(t.addedOn ?? date) }
            }
            for u in undated where u.goalId == g.id { note(u.addedOn) }
            return MissionChest(missionId: g.id, name: g.name, tasks: done, stars: chestStars(tasks: done), started: started)
        }
    }
}

extension Missions {
    /// The badge on a mission's card for its tasks' own deadlines: how many fall due on the
    /// soonest one, if that is within `markDays` (or passed) and before the mission's own
    /// deadline, which the card already shows. Nil otherwise.
    public static func soonestDue(_ missionId: String, log: TaskLog, undated: [UndatedTask], goals: [Goal])
        -> (count: Int, deadline: DateKey)? {
        let own = goals.first { $0.id == missionId }?.deadline
        var dues: [DateKey] = []
        for date in log.dates {
            for t in log.days[date]!.oneOff where t.goalId == missionId && log.doneOn[t.id] == nil {
                if let d = deadline(own: t.deadline, goalId: t.goalId, goals: goals) { dues.append(d) }
            }
        }
        for u in undated where u.goalId == missionId {
            if let d = deadline(own: u.deadline, goalId: u.goalId, goals: goals) { dues.append(d) }
        }
        guard let soonest = dues.min(), days(from: log.today, to: soonest) <= markDays,
              own.map({ soonest < $0 }) ?? true else { return nil }
        return (dues.filter { $0 == soonest }.count, soonest)
    }
}

extension Game {
    /// Collects a mission's chest: nil if it was collected already.
    public func claimingMissionChest(_ chest: MissionChest) -> Game? {
        guard missionChests[chest.missionId] == nil, chest.stars > 0 else { return nil }
        var next = self
        next.missionChests[chest.missionId] = Swift.min(chest.stars, Missions.chestMax)
        return next
    }
}

extension Reminders {
    /// The hour, by the phone's clock, the deadline reminder goes off.
    public static let deadlineHour = 9
    /// How many days before a mission's deadline it is mentioned.
    public static let missionWarnDays = 3
    /// The hour on Sunday the planning nudge goes off.
    public static let sundayHour = 18
    /// How far ahead to look for a deadline worth a reminder.
    public static let deadlineHorizon = 60

    /// A mission whose deadline is `missionWarnDays` away, with tasks left.
    public struct DueMission: Hashable, Sendable {
        public var name: String
        public var deadline: DateKey
        public var left: Int
        public init(name: String, deadline: DateKey, left: Int) { self.name = name; self.deadline = deadline; self.left = left }
    }

    /// One morning's reminder: the tasks due that day, and the missions due in three.
    public struct Deadline: Hashable, Sendable {
        public var day: DateKey
        public var tasks: [String]
        public var missions: [DueMission]
        public init(day: DateKey, tasks: [String], missions: [DueMission]) { self.day = day; self.tasks = tasks; self.missions = missions }
    }

    /// The next morning with something to say, at `deadlineHour`: today's if that hour is
    /// still to come. A task counts on its deadline (the earlier of its own and its
    /// mission's) if it isn't done; a mission three days before its deadline, if it isn't
    /// achieved and has tasks left. One reminder a day at most, listing everything. Asked
    /// again on every change, so ticking a task takes it out.
    public static func nextDeadline(log: TaskLog, undated: [UndatedTask], goals: [Goal], hour: Int) -> Deadline? {
        let today = log.today
        var due: [DateKey: [String]] = [:]
        for date in log.dates {
            for t in log.days[date]!.oneOff where log.doneOn[t.id] == nil {
                if let d = Missions.deadline(own: t.deadline, goalId: t.goalId, goals: goals) { due[d, default: []].append(t.name) }
            }
        }
        for u in undated {
            if let d = Missions.deadline(own: u.deadline, goalId: u.goalId, goals: goals) { due[d, default: []].append(u.name) }
        }
        var warned: [DateKey: [DueMission]] = [:]
        for g in goals where g.isMission && !g.isAchieved {
            guard let deadline = g.deadline else { continue }
            let p = Missions.progress(g.id, log: log, undated: undated)
            guard p.total > p.done else { continue }
            warned[Dates.addDays(deadline, -missionWarnDays), default: []]
                .append(DueMission(name: g.name, deadline: deadline, left: p.total - p.done))
        }
        let first = hour < deadlineHour ? 0 : 1
        for n in first ... deadlineHorizon {
            let day = Dates.addDays(today, n)
            let tasks = due[day] ?? [], missions = warned[day] ?? []
            if !tasks.isEmpty || !missions.isEmpty { return Deadline(day: day, tasks: tasks, missions: missions) }
        }
        return nil
    }

    /// The next Sunday evening, at `sundayHour`: today's if it is Sunday and the hour is
    /// still to come.
    public static func nextSunday(today: DateKey, hour: Int) -> DateKey {
        let w = Dates.weekday(today)
        if w == 0 { return hour < sundayHour ? today : Dates.addDays(today, 7) }
        return Dates.addDays(today, 7 - w)
    }
}
