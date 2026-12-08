// Missions, Someday and deadlines: the rules of docs/missions/MISSIONS-PLAN.md.
//
// A mission is something you finish: Move flat, Japan trip. It is a goal of kind "project",
// the same record an achievable goal always was, so nothing is renamed or moved to make
// one; it gains an optional category (`parentId`) and an optional deadline. Goals of any
// other kind are categories: Fitness, Home.
//
// A task can have no day. It waits in its mission, or in Someday when it has none, until
// it is planned for a day or ticked. Waiting, it is never on a day's list, so it never
// stands between you and the all-done chest. Ticked straight from the list, it is done
// today and counts for the daily quest and the streak, but not for the chest either way.
//
// A task that came from a list, or that is part of a mission, goes back to the list when
// its day passes undone, marked "missed" — unless it is keep-until-complete, which carries
// on to the next day as it always has, at the top of Today ("From earlier"), counting for
// the chest only on its own day.
//
// A deadline is when something must be done by; a day is when it is planned for. A task's
// deadline, for its marks and its place in Up next, is the earlier of its own and its
// mission's.
//
// The Android app has the same rules (core/.../Missions.kt), with the same names and numbers.

/// A task with no day: waiting in a mission (`goalId` is the mission's id) or in Someday
/// (`goalId` is a category, or none).
public struct UndatedTask: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var goalId: String?
    public var deadline: DateKey?
    /// The day it first went on the list, which "waiting 3 wk" counts from.
    public var addedOn: DateKey?
    /// The day it was planned for and not done, when it came back from one.
    public var missedOn: DateKey?

    public init(id: String, name: String, goalId: String? = nil, deadline: DateKey? = nil,
                addedOn: DateKey? = nil, missedOn: DateKey? = nil) {
        self.id = id; self.name = name; self.goalId = goalId; self.deadline = deadline
        self.addedOn = addedOn; self.missedOn = missedOn
    }

    enum CodingKeys: String, CodingKey { case id, name, goalId, deadline, addedOn, missedOn }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.string(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a task needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        goalId = c.nonEmptyString(.goalId)
        deadline = c.nonEmptyString(.deadline)
        addedOn = c.nonEmptyString(.addedOn)
        missedOn = c.nonEmptyString(.missedOn)
    }

    /// The task as it goes onto `date`'s list when planned for it.
    public func planned(on date: DateKey) -> OneOffTask {
        OneOffTask(id: id, name: name, goalId: goalId, deadline: deadline, addedOn: addedOn ?? date)
    }

    /// The task as it goes onto today when ticked straight from the list.
    public func doneFromList(today: DateKey) -> OneOffTask {
        var t = planned(on: today)
        t.fromList = true
        return t
    }
}

extension OneOffTask {
    /// The task as it goes back to the list when planned for no day.
    public func unplanned(today: DateKey) -> UndatedTask {
        UndatedTask(id: id, name: name, goalId: goalId, deadline: deadline, addedOn: addedOn ?? today)
    }
}

extension Goal {
    /// A mission: something you finish. Stored as kind "project", the kind an achievable
    /// goal always had.
    public var isMission: Bool { isProject }
}

/// Something waiting on a list with no day: an undated task, or a task whose day passed
/// undone and which went back to its list.
public struct Waiting: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Its category, or its mission.
    public var goalId: String?
    /// Its mission, when it is part of one.
    public var missionId: String?
    /// The earlier of its own deadline and its mission's.
    public var deadline: DateKey?
    public var addedOn: DateKey?
    public var missedOn: DateKey?
    /// The day it is still stored on, for a task that went back to the list from one; nil
    /// for an undated task.
    public var storedOn: DateKey?

    public init(id: String, name: String, goalId: String? = nil, missionId: String? = nil, deadline: DateKey? = nil,
                addedOn: DateKey? = nil, missedOn: DateKey? = nil, storedOn: DateKey? = nil) {
        self.id = id; self.name = name; self.goalId = goalId; self.missionId = missionId; self.deadline = deadline
        self.addedOn = addedOn; self.missedOn = missedOn; self.storedOn = storedOn
    }
}

/// How a deadline reads.
public enum DeadlineMark: Hashable, Sendable {
    /// More than `Missions.markDays` away: "due Fri 11 Dec", plainly.
    case later(DateKey)
    /// Within `Missions.markDays`: "due in 3 days", in colour.
    case soon(days: Int)
    case today
    /// Passed: "overdue since Wed".
    case overdue(DateKey)
}

/// What a mission's deadline asks of the tasks left.
public enum Pace: Hashable, Sendable {
    /// "about 1 every 2 days"
    case everyDays(Int)
    /// "about 3 a day"
    case perDay(Int)
    /// The deadline has passed.
    case late
}

public enum Missions {
    /// Deadline marks turn colour this many days before.
    public static let markDays = 7
    /// "waiting 3 wk" shows once a task has waited longer than this.
    public static let waitingAfter = 7
    /// A mission with nothing ticked or planned for this long is "quiet".
    public static let quietAfter = 7
    /// A keep-until-complete task carried this many days gets a gentle nudge.
    public static let nudgeAfter = 7
    /// Plan today pre-ticks tasks due within this many days, and anything overdue.
    public static let soonDays = 4
    /// How many tasks Up next shows.
    public static let upNextCount = 3
    /// The mission chest: a star per this many tasks, at least one, at most `chestMax`.
    public static let tasksPerChestStar = 3
    public static let chestMax = 5

    public static func ids(_ goals: [Goal]) -> Set<String> { Set(goals.filter(\.isMission).map(\.id)) }

    /// The earlier of a task's own deadline and its mission's.
    public static func deadline(own: DateKey?, goalId: String?, goals: [Goal]) -> DateKey? {
        let mission = goals.first { $0.id == goalId && $0.isMission }?.deadline
        switch (own, mission) {
        case let (a?, b?): return min(a, b)
        default: return own ?? mission
        }
    }

    /// Whether a task on a day goes back to its list when the day passes undone: one that
    /// came from a list, or is part of a mission — and is not keep-until-complete, which
    /// carries on instead.
    public static func returnsWhenMissed(_ t: OneOffTask, missions: Set<String>) -> Bool {
        !t.carryOver && (t.addedOn != nil || t.goalId.map(missions.contains) == true)
    }

    /// Everything waiting, in Someday and in every mission not yet achieved: the undated
    /// tasks, and the tasks whose day passed undone. In no particular order; `upNext` orders
    /// them.
    public static func waiting(undated: [UndatedTask], log: TaskLog, goals: [Goal]) -> [Waiting] {
        let missions = ids(goals)
        let achieved = Set(goals.filter { $0.isMission && $0.isAchieved }.map(\.id))
        func mission(_ goalId: String?) -> String? { goalId.flatMap { missions.contains($0) ? $0 : nil } }
        var out: [Waiting] = []
        for t in undated where !(t.goalId.map(achieved.contains) ?? false) {
            out.append(Waiting(id: t.id, name: t.name, goalId: t.goalId, missionId: mission(t.goalId),
                               deadline: deadline(own: t.deadline, goalId: t.goalId, goals: goals),
                               addedOn: t.addedOn, missedOn: t.missedOn, storedOn: nil))
        }
        for date in log.dates where date < log.today {
            for t in log.days[date]!.oneOff where returnsWhenMissed(t, missions: missions) && log.doneOn[t.id] == nil {
                if t.goalId.map(achieved.contains) ?? false { continue }
                out.append(Waiting(id: t.id, name: t.name, goalId: t.goalId, missionId: mission(t.goalId),
                                   deadline: deadline(own: t.deadline, goalId: t.goalId, goals: goals),
                                   addedOn: t.addedOn ?? date, missedOn: date, storedOn: date))
            }
        }
        return out
    }

    /// The last day anything in each mission was ticked, by mission id.
    public static func lastTicked(_ log: TaskLog, goals: [Goal]) -> [String: DateKey] {
        let missions = ids(goals)
        var last: [String: DateKey] = [:]
        for date in log.dates {
            for t in log.days[date]!.oneOff {
                guard let goal = t.goalId, missions.contains(goal), let done = log.doneOn[t.id] else { continue }
                last[goal] = max(last[goal] ?? done, done)
            }
        }
        return last
    }

    /// Waiting tasks in Up next's order, closest deadline first:
    ///
    /// 1. tasks with a deadline (their own, or their mission's), soonest first — overdue
    ///    ones are the soonest, so they lead;
    /// 2. then tasks with no deadline: missed ones first, earliest missed first, then the
    ///    longest waiting;
    /// 3. ties go to the mission ticked least recently, so no mission is forgotten.
    public static func ordered(_ items: [Waiting], lastTicked: [String: DateKey]) -> [Waiting] {
        func tick(_ w: Waiting) -> DateKey { w.missionId.flatMap { lastTicked[$0] } ?? "" }
        return items.sorted { a, b in
            switch (a.deadline, b.deadline) {
            case let (x?, y?) where x != y: return x < y
            case (.some, nil): return true
            case (nil, .some): return false
            default: break
            }
            if (a.missedOn != nil) != (b.missedOn != nil) { return a.missedOn != nil }
            if let x = a.missedOn, let y = b.missedOn, x != y { return x < y }
            let ax = a.addedOn ?? "~", bx = b.addedOn ?? "~"
            if ax != bx { return ax < bx }
            if tick(a) != tick(b) { return tick(a) < tick(b) }
            return a.id < b.id
        }
    }

    /// The first few of `ordered`, for the Day tab.
    public static func upNext(_ items: [Waiting], lastTicked: [String: DateKey], count: Int = upNextCount) -> [Waiting] {
        Array(ordered(items, lastTicked: lastTicked).prefix(count))
    }

    public static func days(from a: DateKey, to b: DateKey) -> Int { Dates.dayNumber(b) - Dates.dayNumber(a) }

    public static func mark(_ deadline: DateKey, today: DateKey) -> DeadlineMark {
        let left = days(from: today, to: deadline)
        if left < 0 { return .overdue(deadline) }
        if left == 0 { return .today }
        if left <= markDays { return .soon(days: left) }
        return .later(deadline)
    }

    /// How long a task has waited, once that is longer than `waitingAfter`; nil before.
    public static func waited(since addedOn: DateKey?, today: DateKey) -> Int? {
        guard let addedOn else { return nil }
        let n = days(from: addedOn, to: today)
        return n > waitingAfter ? n : nil
    }

    /// What finishing `left` tasks by `deadline` takes, counting today and the deadline's
    /// own day. Nil with nothing left.
    public static func pace(left: Int, deadline: DateKey, today: DateKey) -> Pace? {
        guard left > 0 else { return nil }
        let span = days(from: today, to: deadline) + 1
        if span <= 0 { return .late }
        if left > span { return .perDay((left + span - 1) / span) }
        return .everyDays(span / left)
    }

    /// A mission is quiet when nothing in it has been ticked, planned or added for
    /// `quietAfter` days, and nothing is planned from today on. A mission with nothing in it
    /// yet is not quiet.
    public static func isQuiet(_ missionId: String, log: TaskLog, undated: [UndatedTask]) -> Bool {
        var latest: DateKey?
        func note(_ d: DateKey?) { if let d { latest = max(latest ?? d, d) } }
        for date in log.dates {
            for t in log.days[date]!.oneOff where t.goalId == missionId {
                if date >= log.today && log.doneOn[t.id] == nil { return false }
                note(log.doneOn[t.id]); note(t.addedOn); note(min(date, log.today))
            }
        }
        for t in undated where t.goalId == missionId { note(t.addedOn) }
        guard let latest else { return false }
        return days(from: latest, to: log.today) >= quietAfter
    }

    /// A mission's tasks done, out of all of them: those on days, and those waiting.
    public static func progress(_ missionId: String, log: TaskLog, undated: [UndatedTask]) -> (done: Int, total: Int) {
        var done = 0, total = 0
        for date in log.dates {
            for t in log.days[date]!.oneOff where t.goalId == missionId {
                total += 1
                if log.doneOn[t.id] != nil { done += 1 }
            }
        }
        total += undated.filter { $0.goalId == missionId }.count
        return (done, total)
    }

    /// Whether a keep-until-complete task carried from `from` gets its nudge on `date`:
    /// "Still here after a week. Move it to a mission or Someday?"
    public static func needsNudge(carriedFrom from: DateKey, on date: DateKey) -> Bool {
        days(from: from, to: date) >= nudgeAfter
    }

    /// Plan today: whether it shows (something missed, due soon or overdue, or waiting
    /// long), everything in Up next's order, and which are ticked to start with (overdue,
    /// or due within `soonDays`).
    public static func planToday(_ items: [Waiting], lastTicked: [String: DateKey], today: DateKey)
        -> (show: Bool, items: [Waiting], preticked: Set<String>) {
        let preticked = Set(items.filter { $0.deadline.map { days(from: today, to: $0) <= soonDays } ?? false }.map(\.id))
        let show = !preticked.isEmpty || items.contains { $0.missedOn != nil || waited(since: $0.addedOn, today: today) != nil }
        return (show, ordered(items, lastTicked: lastTicked), preticked)
    }

    /// What a mission's chest pays for `tasks` tasks done: a star per `tasksPerChestStar`,
    /// at least one, at most `chestMax`.
    public static func chestStars(tasks: Int) -> Int {
        guard tasks > 0 else { return 0 }
        return min(chestMax, max(1, tasks / tasksPerChestStar))
    }

    // ---- moving people's data over, once ----

    /// A task to take off a day.
    public struct Removed: Hashable, Sendable {
        public var date: DateKey
        public var taskId: String
    }

    /// What the conversion changes. Applying it and converting again changes nothing.
    public struct Conversion: Sendable {
        /// Keep-until-complete tasks of missions, not done, off their days...
        public var removedTasks: [Removed] = []
        /// ...and onto their missions' lists, with presets of missions too.
        public var undated: [UndatedTask] = []
        /// Presets of missions, which became tasks on their lists.
        public var removedPresets: [String] = []
        /// Repeats of missions, moved to Others: a mission has no repeats.
        public var repeats: [RepeatingTask] = []

        public var isEmpty: Bool { removedTasks.isEmpty && undated.isEmpty && removedPresets.isEmpty && repeats.isEmpty }
    }

    /// Achievable goals are missions already. What changes for them:
    ///
    /// - their keep-until-complete tasks not yet done become tasks with no day on their
    ///   lists — the "some time" kind that blocked the chest — waiting from the day they
    ///   were first added;
    /// - their "Ready to add" presets become tasks on their lists too;
    /// - their repeats move to Others.
    ///
    /// Keep-until-complete tasks of categories are left as they are. Ids are kept, so two
    /// phones converting the same account write the same records.
    public static func converting(days: [DateKey: Day], recurring: [RepeatingTask], presets: [Preset],
                                  goals: [Goal], today: DateKey) -> Conversion {
        let missions = ids(goals)
        let log = TaskLog(days: days, recurring: recurring, today: today)
        var out = Conversion()
        for date in log.dates {
            for t in days[date]!.oneOff where t.carryOver && t.goalId.map(missions.contains) == true && log.doneOn[t.id] == nil {
                out.removedTasks.append(Removed(date: date, taskId: t.id))
                out.undated.append(UndatedTask(id: t.id, name: t.name, goalId: t.goalId, deadline: t.deadline,
                                               addedOn: t.addedOn ?? date))
            }
        }
        for p in presets where p.goalId.map(missions.contains) == true {
            out.removedPresets.append(p.id)
            out.undated.append(UndatedTask(id: p.id, name: p.name, goalId: p.goalId, addedOn: today))
        }
        for r in recurring where r.goalId.map(missions.contains) == true {
            var moved = r
            moved.goalId = nil
            out.repeats.append(moved)
        }
        return out
    }
}

extension Quest {
    /// The tasks that count for the all-done chest: the day's own, not those carried from
    /// earlier days or ticked straight from a list (`TaskInstance.countsForChest`).
    public static func chestTasks(_ tasks: [TaskInstance]) -> [TaskInstance] { tasks.filter(\.countsForChest) }
}
