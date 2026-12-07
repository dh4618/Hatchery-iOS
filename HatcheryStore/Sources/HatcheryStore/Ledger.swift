import Foundation
import SwiftData
import HatcheryCore

/// Saves and fetches. Every change goes through here, and every decision about what to
/// change is HatcheryCore's: this says *how* a goal or a tick is kept, never whether.
///
/// Each method saves before it returns, so a change is on disk — and on its way to
/// iCloud — the moment it is made. There is no batching to lose a tap to.
@MainActor
public final class Ledger {
    public let context: ModelContext
    /// When things happen, which decides which of two disagreeing ticks wins. A parameter
    /// so the tests can say exactly when.
    private let now: () -> Date

    public init(_ context: ModelContext, now: @escaping () -> Date = Date.init) {
        self.context = context
        self.now = now
    }

    /// Everything, assembled.
    public func snapshot() throws -> Snapshot { Snapshot(try records()) }

    /// Everything, as the records it is kept as.
    public func records() throws -> Records {
        Records(goals: try all(), repeats: try all(), presets: try all(), tasks: try all(),
                ticks: try all(), skips: try all(), games: try all(), undated: try all())
    }

    // ---- goals, repeats, presets: saved whole, by id, at the end of their list when new ----

    public func save(_ goal: Goal) throws {
        let id = goal.id
        let found = try fetch(#Predicate<GoalRecord> { $0.uid == id })
        if found.isEmpty {
            context.insert(GoalRecord(goal, position: try nextPosition(GoalRecord.self, \.position)))
        } else {
            for record in found { record.update(goal) }
        }
        try context.save()
    }

    public func deleteGoal(_ id: String) throws {
        for record in try fetch(#Predicate<GoalRecord> { $0.uid == id }) { context.delete(record) }
        try context.save()
    }

    public func save(_ repeating: RepeatingTask) throws {
        let id = repeating.id
        let found = try fetch(#Predicate<RepeatRecord> { $0.uid == id })
        if found.isEmpty {
            context.insert(RepeatRecord(repeating, position: try nextPosition(RepeatRecord.self, \.position)))
        } else {
            for record in found { record.update(repeating) }
        }
        try context.save()
    }

    /// The repeat goes; the days it was ticked on keep their ticks, so the stars stay.
    public func deleteRepeat(_ id: String) throws {
        for record in try fetch(#Predicate<RepeatRecord> { $0.uid == id }) { context.delete(record) }
        try context.save()
    }

    public func save(_ preset: Preset) throws {
        let id = preset.id
        let found = try fetch(#Predicate<PresetRecord> { $0.uid == id })
        if found.isEmpty {
            context.insert(PresetRecord(preset, position: try nextPosition(PresetRecord.self, \.position)))
        } else {
            for record in found { record.update(preset) }
        }
        try context.save()
    }

    public func deletePreset(_ id: String) throws {
        for record in try fetch(#Predicate<PresetRecord> { $0.uid == id }) { context.delete(record) }
        try context.save()
    }

    // ---- tasks with no day ----

    /// Saves a task with no day, at the end of its list when new.
    public func save(_ undated: UndatedTask) throws {
        let id = undated.id
        let found = try fetch(#Predicate<UndatedRecord> { $0.uid == id })
        if found.isEmpty {
            context.insert(UndatedRecord(undated, position: try nextPosition(UndatedRecord.self, \.position)))
        } else {
            for record in found { record.update(undated) }
        }
        try context.save()
    }

    public func deleteUndated(_ id: String) throws {
        for record in try fetch(#Predicate<UndatedRecord> { $0.uid == id }) { context.delete(record) }
        try context.save()
    }

    // ---- tasks on days ----

    /// Puts a task on `date`, or — for one already saved — changes it and moves it there.
    public func save(_ task: OneOffTask, on date: DateKey) throws {
        let id = task.id
        let found = try fetch(#Predicate<TaskRecord> { $0.uid == id })
        if found.isEmpty {
            let onThatDay = try fetch(#Predicate<TaskRecord> { $0.date == date })
            context.insert(TaskRecord(task, on: date, position: Snapshot.nextPosition(after: onThatDay.map(\.position))))
        } else {
            for record in found {
                record.update(task)
                record.date = date
            }
        }
        try context.save()
    }

    /// The task goes from the day it is stored on, and so does its tick there.
    public func deleteTask(_ id: String) throws {
        for record in try fetch(#Predicate<TaskRecord> { $0.uid == id }) {
            let date = record.date
            for tick in try fetch(#Predicate<TickRecord> { $0.date == date && $0.taskId == id }) { context.delete(tick) }
            context.delete(record)
        }
        try context.save()
    }

    /// Ticks or unticks. One record per task per day: a second copy, from another device,
    /// is folded into the first. A tick remembers `tickedOn`, the day it was made — today —
    /// which is the day its star counts toward under the daily limit.
    public func setDone(_ done: Bool, task taskId: String, on date: DateKey, tickedOn: DateKey? = nil) throws {
        let found = try fetch(#Predicate<TickRecord> { $0.date == date && $0.taskId == taskId })
        if let first = found.first {
            first.done = done
            first.at = now()
            first.tickedOn = done ? tickedOn : nil
            for extra in found.dropFirst() { context.delete(extra) }
        } else {
            context.insert(TickRecord(date: date, taskId: taskId, done: done, at: now(), tickedOn: tickedOn))
        }
        try context.save()
    }

    /// Skips a repeat on one day.
    public func skip(_ repeatId: String, on date: DateKey) throws {
        let found = try fetch(#Predicate<SkipRecord> { $0.date == date && $0.repeatId == repeatId })
        if found.isEmpty { context.insert(SkipRecord(date: date, repeatId: repeatId)) }
        for extra in found.dropFirst() { context.delete(extra) }
        try context.save()
    }

    // ---- the hatchery ----

    /// Saves the hatchery. `game` is built on the snapshot's, which already merged any
    /// copies, so the copies are replaced by this one.
    public func save(_ game: Game) throws {
        let found: [GameRecord] = try all()
        let payload = try JSONEncoder().encode(game)
        if let first = found.first {
            first.payload = payload
            first.at = now()
            for extra in found.dropFirst() { context.delete(extra) }
        } else {
            context.insert(GameRecord(game, at: now()))
        }
        try context.save()
    }

    // ---- a backup ----

    /// Replaces what a backup holds and leaves alone what it does not: a backup with no
    /// hatchery in it leaves the pets where they are. One save at the end, so a restore
    /// lands whole or not at all.
    public func restore(_ backup: Backup) throws {
        if let goals = backup.goals {
            try deleteAll(GoalRecord.self)
            for (i, goal) in goals.enumerated() { context.insert(GoalRecord(goal, position: Double(i))) }
        }
        if let recurring = backup.recurring {
            try deleteAll(RepeatRecord.self)
            for (i, r) in recurring.enumerated() { context.insert(RepeatRecord(r, position: Double(i))) }
        }
        if let presets = backup.presets {
            try deleteAll(PresetRecord.self)
            for (i, p) in presets.enumerated() { context.insert(PresetRecord(p, position: Double(i))) }
        }
        if let days = backup.days {
            try deleteAll(TaskRecord.self)
            try deleteAll(TickRecord.self)
            try deleteAll(SkipRecord.self)
            let at = now()
            for (date, day) in days {
                for (i, task) in day.oneOff.enumerated() { context.insert(TaskRecord(task, on: date, position: Double(i))) }
                for (taskId, done) in day.completed {
                    context.insert(TickRecord(date: date, taskId: taskId, done: done, at: at, tickedOn: day.tickedOn[taskId]))
                }
                for repeatId in day.removedRecurring { context.insert(SkipRecord(date: date, repeatId: repeatId)) }
            }
        }
        if let game = backup.game {
            try deleteAll(GameRecord.self)
            context.insert(GameRecord(game, at: now()))
        }
        // A backup from before missions has no list; restoring its days clears the list too,
        // so nothing waits that the backup never had.
        if backup.days != nil || backup.undated != nil {
            try deleteAll(UndatedRecord.self)
            for (i, t) in (backup.undated ?? []).enumerated() { context.insert(UndatedRecord(t, position: Double(i))) }
        }
        try context.save()
    }

    /// Clears the store — once what it held has gone into an account, so the phone does
    /// not keep a second, stale copy. One save, so it goes whole or not at all.
    public func deleteEverything() throws {
        try deleteAll(GoalRecord.self)
        try deleteAll(RepeatRecord.self)
        try deleteAll(PresetRecord.self)
        try deleteAll(TaskRecord.self)
        try deleteAll(TickRecord.self)
        try deleteAll(SkipRecord.self)
        try deleteAll(GameRecord.self)
        try deleteAll(UndatedRecord.self)
        try context.save()
    }

    // ---- fetching ----

    private func deleteAll<T: PersistentModel>(_ type: T.Type) throws {
        let records: [T] = try all()
        for record in records { context.delete(record) }
    }

    private func all<T: PersistentModel>() throws -> [T] {
        try context.fetch(FetchDescriptor<T>())
    }

    private func fetch<T: PersistentModel>(_ predicate: Predicate<T>) throws -> [T] {
        try context.fetch(FetchDescriptor<T>(predicate: predicate))
    }

    private func nextPosition<T: PersistentModel>(_ type: T.Type, _ position: KeyPath<T, Double>) throws -> Double {
        let records: [T] = try all()
        return Snapshot.nextPosition(after: records.map { $0[keyPath: position] })
    }
}
