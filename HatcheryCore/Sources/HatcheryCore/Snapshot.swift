import Foundation

// Everything the app knows, assembled from what is saved.
//
// Saved records are small and many — a goal, a task, a tick, a skipped repeat — because
// that is what syncs well: two devices editing different things never touch the same
// record. This file turns them back into the shapes the rules work on, and it is where
// the two things a sync can produce are resolved.
//
//   Order. Lists keep a position, and two devices adding at once can give two items the
//   same one. Ties break on id, so every device puts them in the same order.
//
//   Duplicates. Sync has no unique keys, so a record identified by what it is about —
//   the tick for one task on one day, the one hatchery — can exist twice when two devices
//   each create it before they have heard from each other. Every device resolves them
//   the same way, so they agree without talking.
//
// Pure, with no storage in it, so it is tested here and the storage layer stays thin.

/// A record with a place in a list.
public struct Positioned<Value: Sendable>: Sendable {
    public var value: Value
    public var position: Double
    public init(_ value: Value, at position: Double) { self.value = value; self.position = position }
}

/// A task stored on a day.
public struct StoredTask: Sendable {
    public var task: OneOffTask
    public var date: DateKey
    public var position: Double
    public init(_ task: OneOffTask, on date: DateKey, at position: Double) {
        self.task = task; self.date = date; self.position = position
    }
}

/// Whether a task was ticked on a day, and when that was last said. `on` is the day the
/// tick was made — today, when it was ticked — which is the day its star counts toward
/// under the daily limit; none for an untick, or a tick saved before the limit.
public struct Tick: Sendable {
    public var date: DateKey
    public var taskId: String
    public var done: Bool
    public var at: Date
    public var on: DateKey?
    public init(date: DateKey, taskId: String, done: Bool, at: Date, on: DateKey? = nil) {
        self.date = date; self.taskId = taskId; self.done = done; self.at = at; self.on = on
    }
}

/// A repeat skipped on one day.
public struct Skip: Sendable {
    public var date: DateKey
    public var repeatId: String
    public init(date: DateKey, repeatId: String) { self.date = date; self.repeatId = repeatId }
}

/// The hatchery as saved, and when — and, in the cloud, which device saved this copy.
public struct SavedGame: Sendable {
    public var game: Game
    public var at: Date
    public var device: String?
    public init(_ game: Game, at: Date, device: String? = nil) { self.game = game; self.at = at; self.device = device }
}

public struct Snapshot: Sendable {
    public var goals: [Goal]
    public var recurring: [RepeatingTask]
    public var presets: [Preset]
    public var days: [DateKey: Day]
    public var game: Game
    /// Tasks with no day, in missions and in Someday, in their lists' order.
    public var undated: [UndatedTask]

    public static let empty = Snapshot(goals: [], recurring: [], presets: [], tasks: [], ticks: [], skips: [], games: [])

    public init(goals: [Positioned<Goal>], recurring: [Positioned<RepeatingTask>], presets: [Positioned<Preset>],
                tasks: [StoredTask], ticks: [Tick], skips: [Skip], games: [SavedGame],
                undated: [Positioned<UndatedTask>] = []) {
        self.goals = Snapshot.ordered(goals, id: \.id)
        // A task planned for a day is on the day; if a sync left a copy on the list too, the
        // day's wins.
        let onDays = Set(tasks.map(\.task.id))
        self.undated = Snapshot.ordered(undated, id: \.id).filter { !onDays.contains($0.id) }
        self.recurring = Snapshot.ordered(recurring, id: \.id)
        self.presets = Snapshot.ordered(presets, id: \.id)

        var days: [DateKey: Day] = [:]
        let tasksInOrder = tasks
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.position != $1.position ? $0.position < $1.position : $0.task.id < $1.task.id }
        var seenTasks = Set<String>()
        for t in tasksInOrder where seenTasks.insert(t.task.id).inserted {
            days[t.date, default: Day()].oneOff.append(t.task)
        }
        // The latest word on each tick wins; if two devices said it at the same instant,
        // done wins, so a tick is never lost to a tie.
        var latest: [String: Tick] = [:]
        for tick in ticks {
            let key = "\(tick.date)\u{1F}\(tick.taskId)"
            if let seen = latest[key], seen.at > tick.at || (seen.at == tick.at && seen.done) { continue }
            latest[key] = tick
        }
        for tick in latest.values {
            days[tick.date, default: Day()].completed[tick.taskId] = tick.done
            if tick.done, let on = tick.on, !on.isEmpty { days[tick.date]!.tickedOn[tick.taskId] = on }
        }
        for skip in skips where !(days[skip.date]?.removedRecurring.contains(skip.repeatId) ?? false) {
            days[skip.date, default: Day()].removedRecurring.append(skip.repeatId)
        }
        for date in days.keys { days[date]!.removedRecurring.sort() }
        self.days = days

        game = Game.merging(games)
    }

    /// The task log the rules work on.
    public func log(today: DateKey) -> TaskLog { TaskLog(days: days, recurring: recurring, today: today) }

    /// By position, then id; the first of any repeated id.
    static func ordered<T>(_ items: [Positioned<T>], id: KeyPath<T, String>) -> [T] {
        var seen = Set<String>()
        return items
            .sorted { $0.position != $1.position ? $0.position < $1.position : $0.value[keyPath: id] < $1.value[keyPath: id] }
            .map(\.value)
            .filter { seen.insert($0[keyPath: id]).inserted }
    }

    /// Where a new item goes: after everything already in the list.
    public static func nextPosition(after positions: [Double]) -> Double { (positions.max() ?? -1) + 1 }
}

extension Game {
    /// One hatchery from however many copies were saved — normally one; more only when two
    /// devices each started one before syncing. Every device merges them the same way, and
    /// nothing anyone earned or raised is lost:
    ///
    /// - every egg and creature in any copy is kept, at the furthest it got;
    /// - the stars spent are the most any copy spent, so nothing bought is refunded;
    /// - the baseline is the earliest, so nothing earned is forgotten;
    /// - what the daily limit is owed, day by day, and what it stood in for, are the most
    ///   any copy says — two devices noticing the same untick owe for it once;
    /// - everything bought in any copy is owned;
    /// - which pet is on show, what is in each slot and the pinned icon follow the copy
    ///   saved last, since those are choices rather than progress.
    public static func merging(_ copies: [SavedGame]) -> Game {
        guard !copies.isEmpty else { return Game(baseline: 0) }
        // Latest first; for copies saved at the same instant, the one that has spent more
        // first, then the rest of what it holds, so the order never depends on fetch order.
        let byRecency = copies.sorted { a, b in
            if a.at != b.at { return a.at > b.at }
            if a.game.spent != b.game.spent { return a.game.spent > b.game.spent }
            return Game.tieBreak(a.game) > Game.tieBreak(b.game)
        }
        if byRecency.count == 1 { return byRecency[0].game }
        let latest = byRecency[0].game

        var order: [String] = []
        var merged: [String: Entry] = [:]
        var creature = Set<String>()
        for copy in byRecency.map(\.game) {
            for (entry, isCreature) in copy.creatures.map({ ($0, true) }) + copy.eggs.map({ ($0, false) }) {
                if isCreature { creature.insert(entry.id) }
                if var known = merged[entry.id] {
                    known.progress = max(known.progress, entry.progress)
                    known.species = known.species ?? entry.species
                    merged[entry.id] = known
                } else {
                    order.append(entry.id)
                    merged[entry.id] = entry
                }
            }
        }
        var next = latest
        next.creatures = order.filter { creature.contains($0) }.map { merged[$0]! }
        next.eggs = order.filter { !creature.contains($0) }.map { merged[$0]! }
        next.spent = copies.map(\.game.spent).max()!
        next.baseline = copies.compactMap(\.game.baseline).min()
        next.debts = copies.reduce(into: [DateKey: Int]()) { all, copy in
            all.merge(copy.game.debts) { Swift.max($0, $1) }
        }
        next.forgiven = copies.map(\.game.forgiven).max()!
        // The quest: from its earliest start, every reward and bonus any copy collected.
        next.questFrom = copies.compactMap(\.game.questFrom).min()
        next.claims = Game.unionOfClaims(copies.map(\.game.claims))
        next.bonus = Array(Set(copies.flatMap(\.game.bonus))).sorted()
        next.gifts = Game.union(copies.map(\.game.gifts))
        next.missionsFrom = copies.compactMap(\.game.missionsFrom).min()
        next.missionChests = copies.reduce(into: [String: Int]()) { all, copy in
            all.merge(copy.game.missionChests) { Swift.max($0, $1) }
        }
        var owned: [String] = []
        for id in byRecency.flatMap(\.game.owned) where !owned.contains(id) { owned.append(id) }
        next.owned = owned
        // Where each pet lives is a choice, so the newest copy that says, per pet.
        next.homes = byRecency.reversed().reduce(into: [String: String]()) { all, copy in
            all.merge(copy.game.homes) { _, newer in newer }
        }
        next.activeFrom = nil
        return next.settled()
    }

    /// A total order on games saved at the same instant, from their contents.
    static func tieBreak(_ g: Game) -> String {
        let entries = (g.creatures + g.eggs).map { "\($0.id):\($0.progress)" }.sorted().joined(separator: ",")
        return "\(g.owned.sorted())|\(entries)|\(g.activeId ?? "")"
    }
}

extension Dates {
    /// The key for the calendar day `date` falls on, where the person is.
    public static func key(for date: Date, calendar: Calendar = .current) -> DateKey {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return key(year: c.year!, month: c.month!, day: c.day!)
    }
}
