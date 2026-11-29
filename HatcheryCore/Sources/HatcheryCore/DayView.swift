// The day page as data: which tasks show under the goal filter, the sections they fall
// into and in what order, and the counts on the goal pills.

public enum GoalFilter: Hashable, Sendable {
    case goal(String)
    /// "Others": tasks with no goal id at all.
    case noGoal
}

public struct DayView: Sendable {
    public enum SectionKind: Hashable, Sendable {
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

    public init(tasks all: [TaskInstance], completed: [String: Bool], goals: [Goal], filter: GoalFilter?) {
        let isDone = { (t: TaskInstance) in completed[t.id] == true }
        // The filter's "others" is tasks with no goal at all; the section of that name is
        // wider — no goal *we can find* — so a task whose goal was deleted still shows.
        switch filter {
        case nil: tasks = all
        case .noGoal: tasks = all.filter { $0.goalId == nil }
        case .goal(let id): tasks = all.filter { $0.goalId == id }
        }

        // Everything with a time first in time order, then a group per goal in the pills'
        // order, then anything without a goal. Done tasks sink to the bottom of their own
        // section rather than leaving it, and tasks that tie keep the order they were
        // added in.
        let doneLast = { (a: TaskInstance, b: TaskInstance) in !isDone(a) && isDone(b) }
        var sections: [Section] = []
        let timed = tasks.filter { $0.time != nil }.stableSorted { a, b in
            if isDone(a) != isDone(b) { return !isDone(a) }
            return a.time! < b.time!
        }
        if !timed.isEmpty { sections.append(Section(kind: .timed, tasks: timed)) }
        let untimed = tasks.filter { $0.time == nil }
        for goal in goals {
            let items = untimed.filter { $0.goalId == goal.id }.stableSorted(by: doneLast)
            if !items.isEmpty { sections.append(Section(kind: .goal(goal), tasks: items)) }
        }
        let known = Set(goals.map(\.id))
        let others = untimed.filter { $0.goalId.map { !known.contains($0) } ?? true }.stableSorted(by: doneLast)
        if !others.isEmpty { sections.append(Section(kind: .others, tasks: others)) }
        self.sections = sections

        done = tasks.filter(isDone).count
        var perGoal: [String: Count] = [:]
        for t in all {
            let key = t.goalId ?? Goals.noGoalId
            perGoal[key, default: Count()].total += 1
            if isDone(t) { perGoal[key, default: Count()].done += 1 }
        }
        self.perGoal = perGoal
    }

    /// Every task shown and every one of them done — the header's mascot cheers.
    public var isFinished: Bool { !tasks.isEmpty && done == tasks.count }
}
