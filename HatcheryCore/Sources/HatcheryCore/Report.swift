import Foundation

// A range of days as a per-goal report.
//
// What happened on each day arrives through the task log's `tasks(on:)`, the same answer
// the day page shows — so the report cannot disagree with it. A repeat you skipped that
// day is "not due", not a miss: it never reaches here, and the denominator shrinks.

public struct Report: Sendable {
    public struct Repeat: Hashable, Sendable {
        public var id: String
        public var name: String
        public var time: String?
        /// One per day it was due, in date order: done or not.
        public var dots: [Bool]
        /// The day of each dot.
        public var dates: [DateKey] = []
        public var done: Int
        public var due: Int
    }

    /// On-demand work is counted, not scored: completions only, folded by name.
    public struct OneOff: Hashable, Sendable {
        public var key: String
        public var name: String
        public var count: Int
        /// The days it was done, in date order.
        public var dates: [DateKey] = []
    }

    public struct Section: Hashable, Sendable {
        /// nil for "Others".
        public var goal: Goal?
        public var repeats: [Repeat]
        public var oneOffs: [OneOff]
        public var done: Int
        public var due: Int
    }

    /// In goal order; goals with nothing in the period are left out.
    public var sections: [Section]
    /// Tasks with no goal we can find, if there were any.
    public var others: Section?

    /// Every section, "Others" last.
    public var all: [Section] { sections + (others.map { [$0] } ?? []) }
    /// Everything ticked: each time a repeat was done, and every one-off.
    public var ticked: Int { all.reduce(0) { n, s in n + s.done + s.oneOffs.reduce(0) { $0 + $1.count } } }
    /// Every repeat, scored together.
    public var done: Int { all.reduce(0) { $0 + $1.done } }
    public var due: Int { all.reduce(0) { $0 + $1.due } }

    private struct Bucket {
        var repeats: [Repeat] = []
        var repeatIndex: [String: Int] = [:]
        var oneOffs: [OneOff] = []
        var oneOffIndex: [String: Int] = [:]
    }

    /// - Parameters:
    ///   - dates: ascending, already trimmed to today by the caller.
    ///   - presets: so a template unused in the period still lists, at zero.
    public init(dates: [DateKey], log: TaskLog, goals: [Goal], presets: [Preset]) {
        let known = Set(goals.map(\.id))
        var buckets: [String: Bucket] = [:]
        // "Others" means no goal we can find, so a task whose goal was deleted lands
        // somewhere reachable rather than in a nameless section of its own.
        let keyFor = { (goalId: String?) in goalId.flatMap { known.contains($0) ? $0 : nil } ?? Goals.noGoalId }
        let fold = { (name: String) in Schedule.fold(name) }

        for ds in dates {
            for task in log.tasks(on: ds) {
                let done = log.isDone(ds, task.id)
                let key = keyFor(task.goalId)
                var b = buckets[key] ?? Bucket()
                if task.isRecurring {
                    if let i = b.repeatIndex[task.id] {
                        b.repeats[i].dots.append(done)
                        b.repeats[i].dates.append(ds)
                        b.repeats[i].due += 1
                        if done { b.repeats[i].done += 1 }
                    } else {
                        b.repeatIndex[task.id] = b.repeats.count
                        b.repeats.append(Repeat(id: task.id, name: task.name, time: task.time, dots: [done], dates: [ds], done: done ? 1 : 0, due: 1))
                    }
                    buckets[key] = b
                    continue
                }
                // An instance put on a day and not done is not a failure for something
                // with no schedule; only completions land here.
                guard done else { continue }
                let name = fold(task.name)
                guard !name.isEmpty else { continue }
                if let i = b.oneOffIndex[name] {
                    b.oneOffs[i].name = task.name
                    b.oneOffs[i].count += 1
                    b.oneOffs[i].dates.append(ds)
                } else {
                    b.oneOffIndex[name] = b.oneOffs.count
                    b.oneOffs.append(OneOff(key: name, name: task.name, count: 1, dates: [ds]))
                }
                buckets[key] = b
            }
        }

        // A template is not a failure for going unused, and dropping it would lose the
        // fact that it exists. Its own spelling is the canonical one.
        for p in presets {
            let name = fold(p.name)
            guard !name.isEmpty else { continue }
            let key = keyFor(p.goalId)
            var b = buckets[key] ?? Bucket()
            if let i = b.oneOffIndex[name] {
                b.oneOffs[i].name = p.name
            } else {
                b.oneOffIndex[name] = b.oneOffs.count
                b.oneOffs.append(OneOff(key: name, name: p.name, count: 0))
            }
            buckets[key] = b
        }

        func section(_ key: String, _ goal: Goal?) -> Section? {
            guard let b = buckets[key] else { return nil }
            let repeats = b.repeats.stableSorted { Report.precedes($0.name, $1.name) }
            // Most done first: the point of the list is which ones you actually got to.
            let oneOffs = b.oneOffs.stableSorted { a, x in
                a.count != x.count ? a.count > x.count : Report.precedes(a.name, x.name)
            }
            if repeats.isEmpty && oneOffs.isEmpty { return nil }
            return Section(goal: goal, repeats: repeats, oneOffs: oneOffs,
                           done: repeats.reduce(0) { $0 + $1.done }, due: repeats.reduce(0) { $0 + $1.due })
        }
        sections = goals.compactMap { section($0.id, $0) }
        others = section(Goals.noGoalId, nil)
    }

    /// Names in the order a person reads a list: the locale's collation, so case and
    /// accents do not split it — what the web app's localeCompare does in the browser.
    static func precedes(_ a: String, _ b: String) -> Bool {
        a.localizedCompare(b) == .orderedAscending
    }

    /// Whole percent, and never NaN: no due days reports 0, which the caller shows as a
    /// dash rather than "0%".
    public static func percent(done: Int, due: Int) -> Int {
        due > 0 ? Int((Double(done) / Double(due) * 100).rounded(.toNearestOrAwayFromZero)) : 0
    }
}
