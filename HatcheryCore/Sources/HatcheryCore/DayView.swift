// The day page as data: which tasks show under the goal filter, the sections they fall
// into and in what order, and the counts on the goal pills.
//
// The pills and sections are categories. A mission's task falls under the mission's
// category (Missions.swift), or Others when it has none; the row says which mission.

public enum GoalFilter: Hashable, Sendable {
    case goal(String)
    /// "Others": tasks with no goal id at all.
    case noGoal
}

public struct DayView: Sendable {
    public enum SectionKind: Hashable, Sendable {
        /// Keep-until-complete tasks carried from earlier days, first of all.
        case earlier
        case timed
        case goal(Goal)
        case others
    }

    public struct Section: Hashable, Sendable {
        public var kind: SectionKind
        public var tasks: [TaskInstance]
    }

    public struct Count: Hashable, Sendable {
        public var done = 0
        public var total = 0
    }

    /// The tasks the filter lets through.
    public var tasks: [TaskInstance]
    public var sections: [Section]
    /// How many of `tasks` are done — so the progress bar follows the filter.
    public var done: Int
    /// Per goal id, from the whole day so every pill keeps its own total while one of
    /// them is selected. Tasks with no goal id count under `Goals.noGoalId`.
    public var perGoal: [String: Count]

    /// `missions` lays the page out as the apps do since missions: carried tasks first in
    /// "From earlier", and sections and pills by category. Without it, the web prototype's
    /// layout, which the parity cases hold it to: every goal its own section and pill.
    ///
    /// `holding`: tasks just ticked or unticked, by id, with whether they were done before.
    /// They keep the place they had for a moment, so the row doesn't jump from under the
    /// finger; the counts go by what is done now.
    public init(tasks all: [TaskInstance], completed: [String: Bool], goals allGoals: [Goal], filter: GoalFilter?,
                missions: Bool = false, holding: [String: Bool] = [:]) {
        let isDone = { (t: TaskInstance) in completed[t.id] == true }
        let goals = missions ? allGoals.filter { !$0.isMission } : allGoals
        let parent = missions
            ? Dictionary(allGoals.filter(\.isMission).map { ($0.id, $0.parentId) }, uniquingKeysWith: { a, _ in a })
            : [:]
        // A task's category: its goal's, or for a mission's task, the mission's.
        let category = { (t: TaskInstance) -> String? in
            guard let id = t.goalId else { return nil }
            if let p = parent[id] { return p }
            return id
        }
        // The filter's "others" is tasks with no goal at all; the section of that name is
        // wider — no goal *we can find* — so a task whose goal was deleted still shows.
        switch filter {
        case nil: tasks = all
        case .noGoal: tasks = all.filter { category($0) == nil }
        case .goal(let id): tasks = all.filter { category($0) == id }
        }

        // Everything with a time first in time order, then a group per goal in the pills'
        // order, then anything without a goal. Done tasks sink to the bottom of their own
        // section rather than leaving it, and tasks that tie keep the order they were
        // added in.
        let sunk = { (t: TaskInstance) in holding[t.id] ?? isDone(t) }
        let doneLast = { (a: TaskInstance, b: TaskInstance) in !sunk(a) && sunk(b) }
        var sections: [Section] = []
        let earlier = missions ? tasks.filter { $0.carriedFrom != nil }.stableSorted(by: doneLast) : []
        if !earlier.isEmpty { sections.append(Section(kind: .earlier, tasks: earlier)) }
        let own = missions ? tasks.filter { $0.carriedFrom == nil } : tasks
        let timed = own.filter { $0.time != nil }.stableSorted { a, b in
            if sunk(a) != sunk(b) { return !sunk(a) }
            return a.time! < b.time!
        }
        if !timed.isEmpty { sections.append(Section(kind: .timed, tasks: timed)) }
        let untimed = own.filter { $0.time == nil }
        for goal in goals {
            let items = untimed.filter { category($0) == goal.id }.stableSorted(by: doneLast)
            if !items.isEmpty { sections.append(Section(kind: .goal(goal), tasks: items)) }
        }
        let known = Set(goals.map(\.id))
        let others = untimed.filter { category($0).map { !known.contains($0) } ?? true }.stableSorted(by: doneLast)
        if !others.isEmpty { sections.append(Section(kind: .others, tasks: others)) }
        self.sections = sections

        done = tasks.filter(isDone).count
        var perGoal: [String: Count] = [:]
        for t in all {
            let key = category(t) ?? Goals.noGoalId
            perGoal[key, default: Count()].total += 1
            if isDone(t) { perGoal[key, default: Count()].done += 1 }
        }
        self.perGoal = perGoal
    }

    /// Every task shown and every one of them done — the header's mascot cheers.
    public var isFinished: Bool { !tasks.isEmpty && done == tasks.count }
}
