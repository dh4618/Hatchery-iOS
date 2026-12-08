// The add/edit task form, as data: what it starts with, and what saving it produces.
//
// The screen keeps a TaskForm and edits its fields; saving asks `outcome` what that
// means — a repeat, a preset, or a task on a day with perhaps a preset alongside — and
// the app saves whatever comes back. Nothing about it needs a screen, so the rules are
// tested here.

public struct TaskForm: Hashable, Sendable {
    public enum Mode: Hashable, Sendable { case add, edit }

    public var mode: Mode
    /// Editing a template — a repeat or a preset, opened from a goal's page — rather than
    /// a day's task. Only a one-off can be a preset, so here it means "this is a preset".
    public var presetMode: Bool
    /// The repeats switch is hidden.
    public var lockRepeats: Bool
    /// The day a one-off task is for.
    public var date: DateKey

    public var id: String?
    public var name: String
    public var repeats: Bool
    public var hasTime: Bool
    /// "HH:mm".
    public var time: String
    public var goalId: String?
    /// "weekly" or "monthly".
    public var freq: String
    public var days: [Int]
    public var monthDays: [Int]
    /// Blank means today.
    public var startDate: DateKey
    /// Blank means no end.
    public var endDate: DateKey
    public var saveAsPreset: Bool
    public var carryOver: Bool
    /// A one-off with no day: it waits in its mission, or in Someday (Missions.swift).
    /// Keep-until-complete means nothing then — it already waits until done.
    public var noDay: Bool = false
    /// When it must be done by; blank for none. One-offs only.
    public var deadline: DateKey = ""
    /// Kept as they were when editing: the day it first went on a list, and whether it was
    /// ticked straight from one.
    public var addedOn: DateKey?
    public var fromList: Bool = false

    /// A new task. Switching to monthly while looking at the 1st already means the 1st.
    public static func adding(goalId: String? = nil, repeats: Bool = false, presetMode: Bool = false,
                              lockRepeats: Bool = false, date: DateKey, today: DateKey, noDay: Bool = false) -> TaskForm {
        TaskForm(mode: .add, presetMode: presetMode, lockRepeats: lockRepeats, date: date,
                 id: nil, name: "", repeats: repeats, hasTime: false, time: "09:00", goalId: goalId,
                 freq: "weekly", days: Schedule.allDays, monthDays: [Dates.dayOfMonth(date)],
                 startDate: today, endDate: "", saveAsPreset: false, carryOver: false, noDay: noDay)
    }

    /// An existing task, repeat or preset, as the form shows it.
    public static func editing(_ task: TaskInstance, presetMode: Bool = false, date: DateKey) -> TaskForm {
        let r = task.repeating
        return TaskForm(mode: .edit, presetMode: presetMode, lockRepeats: false, date: date,
                        id: task.id, name: task.name, repeats: r != nil, hasTime: task.time != nil,
                        time: task.time ?? "09:00", goalId: task.goalId,
                        freq: (r?.isMonthly ?? false) ? "monthly" : "weekly",
                        days: r?.days ?? Schedule.allDays, monthDays: r?.monthDaysOrFirst ?? [1],
                        startDate: r?.createdDate ?? "", endDate: r?.endDate ?? "",
                        saveAsPreset: false, carryOver: task.carryOver, noDay: false,
                        deadline: task.deadline ?? "", addedOn: task.addedOn, fromList: task.fromList)
    }

    /// A task with no day, as the form shows it.
    public static func editing(_ u: UndatedTask, today: DateKey) -> TaskForm {
        var form = adding(goalId: u.goalId, date: today, today: today, noDay: true)
        form.mode = .edit
        form.id = u.id
        form.name = u.name
        form.deadline = u.deadline ?? ""
        form.addedOn = u.addedOn
        return form
    }

    public static func editing(_ r: RepeatingTask, date: DateKey) -> TaskForm {
        editing(TaskInstance(r), presetMode: true, date: date)
    }

    public static func editing(_ p: Preset, date: DateKey) -> TaskForm {
        var form = editing(TaskInstance(OneOffTask(id: p.id, name: p.name, time: p.time, goalId: p.goalId, carryOver: p.carryOver)),
                           presetMode: true, date: date)
        form.carryOver = p.carryOver
        return form
    }

    /// What saving produces.
    public enum Outcome: Hashable, Sendable {
        case repeating(RepeatingTask)
        case preset(Preset)
        /// A task on a day, and the preset saved alongside it if that was asked for.
        case task(OneOffTask, on: DateKey, alsoPreset: Preset?)
        /// A task with no day, waiting in its mission or Someday.
        case undated(UndatedTask)
    }

    /// Whether the save button does anything: a name, and a repeat that does not end
    /// before it starts.
    public var canSave: Bool { outcome(today: "0000-00-00", newId: { "" }) != nil }

    /// What saving means, or nil when it is not fit to save. `newId` mints ids for
    /// anything new.
    public func outcome(today: DateKey, newId: () -> String) -> Outcome? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let when = hasTime ? time : nil

        if repeats {
            let weekdays = days.isEmpty ? Schedule.allDays : days
            let start = startDate.isEmpty ? today : startDate
            let end = endDate.isEmpty ? nil : endDate
            if let end, end < start { return nil }
            let monthly = freq == "monthly"
            // An empty grid falls back to the start date's own day, rather than refusing
            // to save and leaving a button that does nothing.
            let dates = monthly ? (monthDays.isEmpty ? [Dates.dayOfMonth(start)] : monthDays).sorted() : []
            return .repeating(RepeatingTask(id: mode == .add ? newId() : (id ?? newId()), name: trimmed, time: when,
                                            goalId: goalId, freq: monthly ? "monthly" : "weekly", days: weekdays,
                                            monthDays: dates, createdDate: start, endDate: end))
        }
        if presetMode {
            return .preset(Preset(id: mode == .add ? newId() : (id ?? newId()), name: trimmed, time: when,
                                  goalId: goalId, carryOver: carryOver))
        }
        let taskId = mode == .add ? newId() : (id ?? newId())
        let due = deadline.isEmpty ? nil : deadline
        if noDay {
            return .undated(UndatedTask(id: taskId, name: trimmed, goalId: goalId, deadline: due, addedOn: addedOn ?? today))
        }
        let task = OneOffTask(id: taskId, name: trimmed, time: when, goalId: goalId, carryOver: carryOver,
                              deadline: due, addedOn: addedOn, fromList: fromList)
        let preset = saveAsPreset ? Preset(id: newId(), name: trimmed, time: when, goalId: goalId, carryOver: carryOver) : nil
        return .task(task, on: date, alsoPreset: preset)
    }

    /// The weekday chips and the date grid both keep at least one selection: a repeat
    /// that matches nothing would just be an invisible task.
    public mutating func toggle(weekday: Int) { Self.toggle(&days, weekday) }
    public mutating func toggle(monthDay: Int) { Self.toggle(&monthDays, monthDay) }

    static func toggle(_ list: inout [Int], _ value: Int) {
        if let i = list.firstIndex(of: value) {
            if list.count > 1 { list.remove(at: i) }
        } else {
            list.append(value)
        }
    }

    /// Fills the form from a preset — the quick-add row.
    public mutating func use(_ preset: Preset) {
        name = preset.name
        hasTime = preset.time != nil
        time = preset.time ?? time
        carryOver = preset.carryOver
    }
}

extension TaskInstance {
    /// A task instance for a stored one-off, as a goal's history row edits it.
    public init(oneOff task: OneOffTask) { self.init(task) }
}
