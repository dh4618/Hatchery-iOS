import Foundation
import SwiftData
import HatcheryCore

// The saved records.
//
// Small and many — a goal, a task, a tick — because that is what syncs well: two devices
// changing different things never touch the same record. Shaped for iCloud, which asks
// three things of a SwiftData model: every property has a default, nothing is unique, and
// relationships are optional. There are no relationships at all here, which keeps every
// record independent of the others.
//
// Each record turns into a HatcheryCore value and back. The ids are the values' own
// (`uid`, since `id` belongs to SwiftData).
//
// Changing these once the app syncs has a rule of its own: iCloud never deletes a field,
// so a change is an addition — a new property with a default — and never a rename.

@Model public final class GoalRecord {
    public var uid: String = ""
    public var position: Double = 0
    public var name: String = ""
    public var kind: String?
    public var achievedDate: String?
    public var colorSlot: Int?
    public var icon: String?
    /// A mission's category and deadline. Added with missions: nil in a store from before.
    public var parentId: String? = nil
    public var deadline: String? = nil
    /// Its colour, counted in eights. Added with eight colours: nil in a store from before.
    public var color: Int? = nil

    public init(_ goal: Goal, position: Double) {
        uid = goal.id
        self.position = position
        update(goal)
    }

    func update(_ goal: Goal) {
        name = goal.name; kind = goal.kind; achievedDate = goal.achievedDate; colorSlot = goal.colorSlot; icon = goal.icon
        parentId = goal.parentId; deadline = goal.deadline; color = goal.color
    }

    public var value: Goal {
        Goal(id: uid, name: name, kind: kind, achievedDate: achievedDate, colorSlot: colorSlot, icon: icon,
             parentId: parentId, deadline: deadline, color: color)
    }
}

@Model public final class RepeatRecord {
    public var uid: String = ""
    public var position: Double = 0
    public var name: String = ""
    public var time: String?
    public var goalId: String?
    public var freq: String?
    public var days: [Int]?
    public var monthDays: [Int]?
    public var createdDate: String?
    public var endDate: String?

    public init(_ r: RepeatingTask, position: Double) {
        uid = r.id
        self.position = position
        name = r.name; time = r.time; goalId = r.goalId; freq = r.freq; days = r.days; monthDays = r.monthDays
        createdDate = r.createdDate; endDate = r.endDate
    }

    func update(_ r: RepeatingTask) {
        name = r.name; time = r.time; goalId = r.goalId; freq = r.freq; days = r.days; monthDays = r.monthDays
        createdDate = r.createdDate; endDate = r.endDate
    }

    public var value: RepeatingTask {
        RepeatingTask(id: uid, name: name, time: time, goalId: goalId, freq: freq, days: days, monthDays: monthDays,
                      createdDate: createdDate, endDate: endDate)
    }
}

@Model public final class PresetRecord {
    public var uid: String = ""
    public var position: Double = 0
    public var name: String = ""
    public var time: String?
    public var goalId: String?
    public var carryOver: Bool = false

    public init(_ p: Preset, position: Double) {
        uid = p.id
        self.position = position
        name = p.name; time = p.time; goalId = p.goalId; carryOver = p.carryOver
    }

    func update(_ p: Preset) { name = p.name; time = p.time; goalId = p.goalId; carryOver = p.carryOver }

    public var value: Preset { Preset(id: uid, name: name, time: time, goalId: goalId, carryOver: carryOver) }
}

/// A task stored on a day. A keep-until-complete task stays stored on the day it was put
/// on; the task log works out where it shows.
@Model public final class TaskRecord {
    public var uid: String = ""
    public var date: String = ""
    public var position: Double = 0
    public var name: String = ""
    public var time: String?
    public var goalId: String?
    public var carryOver: Bool = false
    /// Added with missions: absent in a store from before.
    public var deadline: String? = nil
    public var addedOn: String? = nil
    public var fromList: Bool = false

    public init(_ t: OneOffTask, on date: DateKey, position: Double) {
        uid = t.id
        self.date = date
        self.position = position
        update(t)
    }

    func update(_ t: OneOffTask) {
        name = t.name; time = t.time; goalId = t.goalId; carryOver = t.carryOver
        deadline = t.deadline; addedOn = t.addedOn; fromList = t.fromList
    }

    public var value: OneOffTask {
        OneOffTask(id: uid, name: name, time: time, goalId: goalId, carryOver: carryOver,
                   deadline: deadline, addedOn: addedOn, fromList: fromList)
    }
}

/// A task with no day, waiting in a mission or Someday.
@Model public final class UndatedRecord {
    public var uid: String = ""
    public var position: Double = 0
    public var name: String = ""
    public var goalId: String?
    public var deadline: String?
    public var addedOn: String?
    public var missedOn: String?

    public init(_ t: UndatedTask, position: Double) {
        uid = t.id
        self.position = position
        update(t)
    }

    func update(_ t: UndatedTask) {
        name = t.name; goalId = t.goalId; deadline = t.deadline; addedOn = t.addedOn; missedOn = t.missedOn
    }

    public var value: UndatedTask {
        UndatedTask(id: uid, name: name, goalId: goalId, deadline: deadline, addedOn: addedOn, missedOn: missedOn)
    }
}

/// Whether a task was ticked on a day. Unticking writes `done = false` rather than
/// deleting, so the latest word wins when two devices disagree.
@Model public final class TickRecord {
    public var date: String = ""
    public var taskId: String = ""
    public var done: Bool = false
    public var at: Date = Date.distantPast
    /// The day the tick was made, which its star counts toward under the daily limit; nil
    /// for an untick, and for a tick saved before the limit. Optional, so a store from
    /// before it opens as it was.
    public var tickedOn: String? = nil

    public init(date: DateKey, taskId: String, done: Bool, at: Date, tickedOn: DateKey? = nil) {
        self.date = date; self.taskId = taskId; self.done = done; self.at = at
        self.tickedOn = done ? tickedOn : nil
    }
}

/// A repeat skipped on one day.
@Model public final class SkipRecord {
    public var date: String = ""
    public var repeatId: String = ""

    public init(date: DateKey, repeatId: String) { self.date = date; self.repeatId = repeatId }
}

/// The hatchery, whole. One record rather than many: its parts change together — a feed
/// spends a star and grows a pet in the same act — and splitting them would let a sync
/// keep one half of that and not the other. Two copies are merged by Game.merging.
@Model public final class GameRecord {
    public var payload: Data?
    public var at: Date = Date.distantPast

    public init(_ game: Game, at: Date) {
        payload = try? JSONEncoder().encode(game)
        self.at = at
    }

    public var value: Game? { payload.flatMap { try? JSONDecoder().decode(Game.self, from: $0) } }
}

extension Records {
    /// The core's records, from the saved ones.
    public init(goals: [GoalRecord], repeats: [RepeatRecord], presets: [PresetRecord], tasks: [TaskRecord],
                ticks: [TickRecord], skips: [SkipRecord], games: [GameRecord], undated: [UndatedRecord] = []) {
        self.init(
            goals: goals.map { Positioned($0.value, at: $0.position) },
            repeats: repeats.map { Positioned($0.value, at: $0.position) },
            presets: presets.map { Positioned($0.value, at: $0.position) },
            tasks: tasks.map { StoredTask($0.value, on: $0.date, at: $0.position) },
            ticks: ticks.map { Tick(date: $0.date, taskId: $0.taskId, done: $0.done, at: $0.at, on: $0.tickedOn) },
            skips: skips.map { Skip(date: $0.date, repeatId: $0.repeatId) },
            games: games.compactMap { record in record.value.map { SavedGame($0, at: record.at) } },
            undated: undated.map { Positioned($0.value, at: $0.position) }
        )
    }
}

extension Snapshot {
    /// Everything, from the saved records.
    public init(goals: [GoalRecord], repeats: [RepeatRecord], presets: [PresetRecord], tasks: [TaskRecord],
                ticks: [TickRecord], skips: [SkipRecord], games: [GameRecord]) {
        self.init(Records(goals: goals, repeats: repeats, presets: presets, tasks: tasks, ticks: ticks, skips: skips, games: games))
    }
}
