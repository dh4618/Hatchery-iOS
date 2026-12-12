// What is kept for tasks and goals. The field names and meanings are the prototype's,
// which is what lets the parity fixtures decode straight into these. Each type decodes
// field by field (see Lenient.swift): a field of the wrong type is treated as absent, and
// empty strings in `time`, `goalId` and the dates are read as absent too.

/// A task on one day. `carryOver` is "keep until complete": it moves forward until done.
/// `goalId` is its category, or the mission it is part of (Missions.swift).
public struct OneOffTask: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var time: String?
    public var goalId: String?
    public var carryOver: Bool
    /// When it must be done by, if anything. Not the day it is on, which is when it is
    /// planned for.
    public var deadline: DateKey?
    /// The day it first went on a list with no day (a mission or Someday), for a task that
    /// came from one; it goes back there if its day passes undone (Missions.swift).
    public var addedOn: DateKey?
    /// Ticked straight from a list rather than planned: done today, but not one of today's
    /// tasks, so it counts neither way towards the all-done chest.
    public var fromList: Bool

    public init(id: String, name: String, time: String? = nil, goalId: String? = nil, carryOver: Bool = false,
                deadline: DateKey? = nil, addedOn: DateKey? = nil, fromList: Bool = false) {
        self.id = id; self.name = name; self.time = time; self.goalId = goalId; self.carryOver = carryOver
        self.deadline = deadline; self.addedOn = addedOn; self.fromList = fromList
    }

    enum CodingKeys: String, CodingKey { case id, name, time, goalId, carryOver, deadline, addedOn, fromList }

    /// As it was written before missions, with the new fields only when they say something.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(time, forKey: .time)
        try c.encodeIfPresent(goalId, forKey: .goalId)
        try c.encode(carryOver, forKey: .carryOver)
        try c.encodeIfPresent(deadline, forKey: .deadline)
        try c.encodeIfPresent(addedOn, forKey: .addedOn)
        if fromList { try c.encode(true, forKey: .fromList) }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.string(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a task needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        time = c.nonEmptyString(.time)
        goalId = c.nonEmptyString(.goalId)
        carryOver = c.truthy(.carryOver)
        deadline = c.nonEmptyString(.deadline)
        addedOn = c.nonEmptyString(.addedOn)
        fromList = c.truthy(.fromList)
    }
}

/// A repeating task. An absent `freq` means weekly, so templates stored before monthly
/// existed need no migration.
public struct RepeatingTask: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var time: String?
    public var goalId: String?
    public var freq: String?
    /// Weekdays, 0 = Sunday. Absent or empty means every day.
    public var days: [Int]?
    /// Dates of the month. Absent or empty means the 1st.
    public var monthDays: [Int]?
    public var createdDate: DateKey?
    public var endDate: DateKey?

    public init(id: String, name: String, time: String? = nil, goalId: String? = nil, freq: String? = nil,
                days: [Int]? = nil, monthDays: [Int]? = nil, createdDate: DateKey? = nil, endDate: DateKey? = nil) {
        self.id = id; self.name = name; self.time = time; self.goalId = goalId; self.freq = freq
        self.days = days; self.monthDays = monthDays; self.createdDate = createdDate; self.endDate = endDate
    }

    enum CodingKeys: String, CodingKey { case id, name, time, goalId, freq, days, monthDays, createdDate, endDate }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.string(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a repeat needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        time = c.nonEmptyString(.time)
        goalId = c.nonEmptyString(.goalId)
        freq = c.string(.freq)
        days = c.lossy([Int].self, .days)
        monthDays = c.lossy([Int].self, .monthDays)
        createdDate = c.nonEmptyString(.createdDate)
        endDate = c.nonEmptyString(.endDate)
    }
}

/// A template for a task with no schedule, put on a day with one tap.
public struct Preset: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var time: String?
    public var goalId: String?
    public var carryOver: Bool

    public init(id: String, name: String, time: String? = nil, goalId: String? = nil, carryOver: Bool = false) {
        self.id = id; self.name = name; self.time = time; self.goalId = goalId; self.carryOver = carryOver
    }

    enum CodingKeys: String, CodingKey { case id, name, time, goalId, carryOver }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.string(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a preset needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        time = c.nonEmptyString(.time)
        goalId = c.nonEmptyString(.goalId)
        carryOver = c.truthy(.carryOver)
    }
}

/// One day of the log: the tasks put on it, what was ticked (by value — unticking
/// writes `false` rather than deleting the entry), and the repeats skipped that day.
public struct Day: Codable, Hashable, Sendable {
    public var oneOff: [OneOffTask]
    public var completed: [String: Bool]
    public var removedRecurring: [String]
    /// The day each tick was made on, by task: the day its star counts toward under the
    /// daily limit (DailyStars.swift). A tick saved before the limit has none.
    public var tickedOn: [String: DateKey]

    public init(oneOff: [OneOffTask] = [], completed: [String: Bool] = [:], removedRecurring: [String] = [],
                tickedOn: [String: DateKey] = [:]) {
        self.oneOff = oneOff; self.completed = completed; self.removedRecurring = removedRecurring
        self.tickedOn = tickedOn
    }

    enum CodingKeys: String, CodingKey { case oneOff, completed, removedRecurring, tickedOn }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oneOff = c.lossy([OneOffTask].self, .oneOff) ?? []
        let ticks = (try? c.decodeIfPresent([String: Truthy].self, forKey: .completed)) ?? nil
        completed = (ticks ?? [:]).mapValues(\.value)
        removedRecurring = c.lossy([String].self, .removedRecurring) ?? []
        let on = (try? c.decodeIfPresent([String: Lossy<String>].self, forKey: .tickedOn)) ?? nil
        tickedOn = (on ?? [:]).compactMapValues { $0.value.flatMap { $0.isEmpty ? nil : $0 } }
    }

    /// As it was written before the limit, with `tickedOn` only when there is something in it.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(oneOff, forKey: .oneOff)
        try c.encode(completed, forKey: .completed)
        try c.encode(removedRecurring, forKey: .removedRecurring)
        if !tickedOn.isEmpty { try c.encode(tickedOn, forKey: .tickedOn) }
    }

    public func isDone(_ taskId: String) -> Bool { completed[taskId] == true }
}

public struct Goal: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    /// "project" can be achieved; anything else, including absent, is "ongoing".
    public var kind: String?
    public var achievedDate: DateKey?
    /// A colour chosen by hand. Absent means the goal's place in the list.
    public var colorSlot: Int?
    public var icon: String?
    /// For a mission (`kind` "project"): the category it sits under, if any.
    public var parentId: String?
    /// For a mission: when it must be finished by, if anything.
    public var deadline: DateKey?
    /// The colour it wears, of Goals.colorSlots: given when a category is made, and written
    /// once on one from before, so it never moves. Takes the place of `colorSlot`, which
    /// counted in fives.
    public var color: Int?

    public init(id: String, name: String, kind: String? = nil, achievedDate: DateKey? = nil,
                colorSlot: Int? = nil, icon: String? = nil, parentId: String? = nil, deadline: DateKey? = nil,
                color: Int? = nil) {
        self.id = id; self.name = name; self.kind = kind; self.achievedDate = achievedDate
        self.colorSlot = colorSlot; self.icon = icon; self.parentId = parentId; self.deadline = deadline
        self.color = color
    }

    enum CodingKeys: String, CodingKey { case id, name, kind, achievedDate, colorSlot, icon, parentId, deadline, color }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.string(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a goal needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        kind = c.string(.kind)
        achievedDate = c.nonEmptyString(.achievedDate)
        colorSlot = c.int(.colorSlot)
        icon = c.nonEmptyString(.icon)
        parentId = c.nonEmptyString(.parentId)
        deadline = c.nonEmptyString(.deadline)
        color = c.int(.color)
    }
}
