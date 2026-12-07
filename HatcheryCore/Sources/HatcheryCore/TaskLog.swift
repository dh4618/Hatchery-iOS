// What the task log says: which tasks fall on a date, where a keep-until-complete task
// lives, and what is still outstanding under a goal. A port of the web app's tasks.js.
//
// One deliberate difference. The web app walks the stored days in the order they were
// first written, which is JSON key order; here they are walked in date order. That only
// shows in how ties come out — two tasks carried onto the same day from different days,
// say — and date order is the one a person would expect anyway.

/// A task as a day shows it: a repeat that falls on the day, a task stored on it, or a
/// keep-until-complete task carried onto it from the day it was stored on.
public struct TaskInstance: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var time: String?
    public var goalId: String?
    /// The repeat this is an occurrence of, if it is one.
    public var repeating: RepeatingTask?
    public var carryOver: Bool
    /// The day a carried task is stored on, when that is not the day showing it.
    public var carriedFrom: DateKey?
    /// When it must be done by, if anything (its own; a mission's is added by `Missions`).
    public var deadline: DateKey?
    /// Ticked straight from a list rather than planned for the day.
    public var fromList: Bool
    /// The day it first went on a list with no day, for a task that came from one.
    public var addedOn: DateKey?

    public var isRecurring: Bool { repeating != nil }

    /// Whether it is one of the day's own tasks for the all-done chest. A keep-until-complete
    /// task carried from an earlier day is not: it counted on its own day, and missing it
    /// once shouldn't cost every chest after. Nor is a task ticked straight from a list,
    /// which was never planned for the day. Neither blocks the chest nor helps reach its
    /// minimum.
    public var countsForChest: Bool { carriedFrom == nil && !fromList }

    init(_ r: RepeatingTask) {
        id = r.id; name = r.name; time = r.time; goalId = r.goalId
        repeating = r; carryOver = false; carriedFrom = nil; deadline = nil; fromList = false; addedOn = nil
    }

    init(_ t: OneOffTask, carriedFrom: DateKey? = nil) {
        id = t.id; name = t.name; time = t.time; goalId = t.goalId
        repeating = nil; carryOver = t.carryOver; self.carriedFrom = carriedFrom
        deadline = t.deadline; fromList = t.fromList; addedOn = t.addedOn
    }
}

/// A row of a goal's history: a one-off task, read on the day it was shown and ticked.
public struct HistoryRow: Hashable, Sendable {
    public var task: OneOffTask
    /// The day it was shown and ticked on — for a carried task, its home day.
    public var date: DateKey
    /// The day it is stored on, which is what editing and deleting act on.
    public var sourceDate: DateKey
    public var completed: Bool
}

public struct TaskLog: Sendable {
    public let days: [DateKey: Day]
    public let recurring: [RepeatingTask]
    public let today: DateKey
    /// Which day each task was first ticked on.
    public let doneOn: [String: DateKey]
    /// The stored days, in date order.
    public let dates: [DateKey]

    public init(days: [DateKey: Day], recurring: [RepeatingTask], today: DateKey) {
        self.days = days
        self.recurring = recurring
        self.today = today
        dates = days.keys.sorted()
        var first: [String: DateKey] = [:]
        for ds in dates {
            for (id, done) in days[ds]!.completed where done && first[id] == nil {
                first[id] = ds
            }
        }
        doneOn = first
    }

    public func day(_ date: DateKey) -> Day { days[date] ?? Day() }

    public func isDone(_ date: DateKey, _ taskId: String) -> Bool { day(date).isDone(taskId) }

    /// A keep-until-complete task lives on exactly one day: the day it was completed, or —
    /// while it is still unfinished — the later of today and the day it was planned for.
    /// Taking the later of the two is what lets you plan ahead: a task put on next Tuesday
    /// is not dragged onto today, since there is nothing to carry until its day arrives.
    public func homeDay(_ taskId: String, planned: DateKey? = nil) -> DateKey {
        if let done = doneOn[taskId] { return done }
        if let planned, planned > today { return planned }
        return today
    }

    public func tasks(on date: DateKey) -> [TaskInstance] {
        let stored = day(date)
        // Its own schedule says whether it falls on this date; whether it was skipped
        // that day is recorded on the day.
        let repeating = recurring
            .filter { !stored.removedRecurring.contains($0.id) && $0.repeats(on: date) }
            .map(TaskInstance.init)
        // Stored on this day, minus any keep-until-complete ones that have moved on.
        let oneOff = stored.oneOff
            .filter { !$0.carryOver || homeDay($0.id, planned: date) == date }
            .map { TaskInstance($0) }
        // Keep-until-complete tasks stored on other days whose home day is this one.
        var carried: [TaskInstance] = []
        for ds in dates where ds != date {
            for task in days[ds]!.oneOff where task.carryOver && homeDay(task.id, planned: ds) == date {
                carried.append(TaskInstance(task, carriedFrom: ds))
            }
        }
        return repeating + oneOff + carried
    }

    /// Nothing outstanding under this goal: no repeating task still running, and every
    /// one-off ticked. A goal with no tasks at all counts as complete — which is what lets
    /// you record something you simply went and did.
    public func stepsComplete(goalId: String) -> Bool {
        let running = recurring.contains { $0.goalId == goalId && ($0.endDate == nil || $0.endDate! >= today) }
        if running { return false }
        for ds in dates {
            for task in days[ds]!.oneOff where task.goalId == goalId {
                // A carried task is ticked on its home day, not the day it is stored on.
                let home = task.carryOver ? homeDay(task.id) : ds
                if !day(home).isDone(task.id) { return false }
            }
        }
        return true
    }

    /// Every one-off task that `belongs`, wherever it is stored, newest first.
    public func history(where belongs: (OneOffTask) -> Bool) -> [HistoryRow] {
        var rows: [HistoryRow] = []
        for ds in dates {
            for task in days[ds]!.oneOff where belongs(task) {
                let home = task.carryOver ? homeDay(task.id) : ds
                rows.append(HistoryRow(task: task, date: home, sourceDate: ds, completed: day(home).isDone(task.id)))
            }
        }
        return rows.stableSorted { $0.date > $1.date }
    }

    /// Ticks counted by value, not by key: unticking writes false rather than deleting
    /// the entry, so counting keys would pay you for work you undid.
    public var completedTotal: Int {
        days.values.reduce(0) { n, d in n + d.completed.values.filter { $0 }.count }
    }
}
