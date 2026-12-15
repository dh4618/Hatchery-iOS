import Foundation

// Everything saved, as the records a store holds, and how one store's records join
// another's — what happens the first time a phone that has been used signed out signs in
// to an account.

/// What a store holds: small records, each with what it needs to be put back in order.
/// `Snapshot` turns them into goals, days and the hatchery.
public struct Records: Sendable {
    public var goals: [Positioned<Goal>]
    public var repeats: [Positioned<RepeatingTask>]
    public var presets: [Positioned<Preset>]
    public var tasks: [StoredTask]
    public var ticks: [Tick]
    public var skips: [Skip]
    public var games: [SavedGame]
    /// Tasks with no day, in missions and in Someday (Missions.swift).
    public var undated: [Positioned<UndatedTask>]

    public init(goals: [Positioned<Goal>] = [], repeats: [Positioned<RepeatingTask>] = [],
                presets: [Positioned<Preset>] = [], tasks: [StoredTask] = [], ticks: [Tick] = [],
                skips: [Skip] = [], games: [SavedGame] = [], undated: [Positioned<UndatedTask>] = []) {
        self.goals = goals; self.repeats = repeats; self.presets = presets; self.tasks = tasks
        self.ticks = ticks; self.skips = skips; self.games = games; self.undated = undated
    }

    public var isEmpty: Bool {
        goals.isEmpty && repeats.isEmpty && presets.isEmpty && tasks.isEmpty && ticks.isEmpty
            && skips.isEmpty && games.isEmpty && undated.isEmpty
    }

    /// What `local` adds to `account` when they become one, as records to write to the
    /// account. Nothing already in the account is changed:
    ///
    /// - goals, repeats, presets and tasks the account does not have are added after its
    ///   own, in the order they were in;
    /// - a tick or a skip is added if the account has none for that task on that day — if
    ///   it has, the account's word stands;
    /// - the two hatcheries are combined (see `Game.combining`) into one copy, saved as
    ///   `device`'s.
    ///
    /// Ids decide what is "the same": records made on different devices never share one,
    /// so two goals both called "Home" are kept as two, for the person to tidy.
    public static func joining(_ local: Records, into account: Records, device: String, now: Date) -> Records {
        var add = Records()

        func appended<T>(_ mine: [Positioned<T>], after theirs: [Positioned<T>], id: KeyPath<T, String>) -> [Positioned<T>] {
            let known = Set(theirs.map { $0.value[keyPath: id] })
            var next = Snapshot.nextPosition(after: theirs.map(\.position))
            var out: [Positioned<T>] = []
            for item in mine.sorted(by: { $0.position < $1.position }) where !known.contains(item.value[keyPath: id]) {
                out.append(Positioned(item.value, at: next))
                next += 1
            }
            return out
        }
        add.goals = appended(local.goals, after: account.goals, id: \.id)
        add.repeats = appended(local.repeats, after: account.repeats, id: \.id)
        add.presets = appended(local.presets, after: account.presets, id: \.id)
        add.undated = appended(local.undated, after: account.undated, id: \.id)

        let knownTasks = Set(account.tasks.map(\.task.id))
        var lastOnDay: [DateKey: Double] = [:]
        for t in account.tasks { lastOnDay[t.date] = max(lastOnDay[t.date] ?? -1, t.position) }
        for t in local.tasks.sorted(by: { ($0.date, $0.position) < ($1.date, $1.position) }) where !knownTasks.contains(t.task.id) {
            let position = (lastOnDay[t.date] ?? -1) + 1
            lastOnDay[t.date] = position
            add.tasks.append(StoredTask(t.task, on: t.date, at: position))
        }

        let knownTicks = Set(account.ticks.map { Documents.tickId(date: $0.date, taskId: $0.taskId) })
        var seenTicks = Set<String>()
        // Latest first, so a key that appears twice locally keeps its latest word.
        for tick in local.ticks.sorted(by: { $0.at > $1.at }) {
            let key = Documents.tickId(date: tick.date, taskId: tick.taskId)
            guard !knownTicks.contains(key), seenTicks.insert(key).inserted else { continue }
            add.ticks.append(tick)
        }
        add.ticks.sort { ($0.date, $0.taskId) < ($1.date, $1.taskId) }

        let knownSkips = Set(account.skips.map { Documents.skipId(date: $0.date, repeatId: $0.repeatId) })
        var seenSkips = Set<String>()
        for skip in local.skips {
            let key = Documents.skipId(date: skip.date, repeatId: skip.repeatId)
            guard !knownSkips.contains(key), seenSkips.insert(key).inserted else { continue }
            add.skips.append(skip)
        }

        if !local.games.isEmpty {
            let combined = Game.merging(account.games).combining(Game.merging(local.games))
            add.games = [SavedGame(combined, at: now, device: device)]
        }
        return add
    }
}

extension Snapshot {
    public init(_ r: Records) {
        self.init(goals: r.goals, recurring: r.repeats, presets: r.presets, tasks: r.tasks,
                  ticks: r.ticks, skips: r.skips, games: r.games, undated: r.undated)
    }
}

extension Game {
    /// Two separate histories becoming one — a phone's hatchery joining the one already in
    /// an account. Not `merging`, which reconciles copies of *one* history: here each
    /// side's stars were earned on its own ticks, which now count together, so what each
    /// spent counts together too. `self` is the account's, and its choices — the one on
    /// show, the pinned icon, what is in each slot — stand where it made them.
    ///
    /// The baseline is folded into what was spent, so the result starts from zero: a copy
    /// saved from it then outweighs any older copy of the account's in `merging`, which
    /// takes the most spent and the earliest baseline.
    public func combining(_ other: Game) -> Game {
        var next = self
        next.spent = spent + other.spent + (baseline ?? 0) + (other.baseline ?? 0)
        next.baseline = 0
        // What each side owed it still owes, and what each was let off counts together too.
        next.debts = debts.merging(other.debts, uniquingKeysWith: +)
        next.forgiven = forgiven + other.forgiven
        // The quest's rewards are kept per day, so the same reward collected on both sides is
        // one entry once they are joined. Each side earned it on its own ticks, so the star
        // the union drops is let off instead, and neither side's balance shrinks.
        next.questFrom = [questFrom, other.questFrom].compactMap { $0 }.min()
        next.claims = Game.unionOfClaims([claims, other.claims])
        next.bonus = Array(Set(bonus + other.bonus)).sorted()
        next.gifts = Game.union([gifts, other.gifts])
        next.missionsFrom = [missionsFrom, other.missionsFrom].compactMap { $0 }.min()
        next.missionChests = missionChests.merging(other.missionChests) { Swift.max($0, $1) }
        var joined = next
        joined.forgiven = 0
        next.forgiven += questStars + other.questStars - joined.questStars

        var order: [String] = []
        var entries: [String: Entry] = [:]
        var creature = Set<String>()
        for (entry, isCreature) in creatures.map({ ($0, true) }) + eggs.map({ ($0, false) })
            + other.creatures.map({ ($0, true) }) + other.eggs.map({ ($0, false) }) {
            if isCreature { creature.insert(entry.id) }
            if var known = entries[entry.id] {
                known.progress = max(known.progress, entry.progress)
                known.species = known.species ?? entry.species
                entries[entry.id] = known
            } else {
                order.append(entry.id)
                entries[entry.id] = entry
            }
        }
        next.creatures = order.filter { creature.contains($0) }.map { entries[$0]! }
        next.eggs = order.filter { !creature.contains($0) }.map { entries[$0]! }

        var owned = owned
        for id in other.owned where !owned.contains(id) { owned.append(id) }
        next.owned = owned
        next.activeId = activeId ?? other.activeId
        next.icon = icon ?? other.icon
        next.room = other.room.merging(room) { _, mine in mine }
        next.homes = other.homes.merging(homes) { _, mine in mine }
        next.activeFrom = nil
        return next.settled()
    }
}
