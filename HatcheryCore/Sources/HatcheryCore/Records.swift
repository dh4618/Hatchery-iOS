// What is stored for tasks and goals, in the shapes a web backup holds them.
//
// The field names and meanings are the web app's, so a backup file decodes straight into
// these. Each type decodes field by field (see Lenient.swift): a field of the wrong type
// is treated as absent rather than failing the import. Empty strings in `time`, `goalId`
// and the dates are read as absent, which is how the web app's rules treat them.

/// A task on one day. `carryOver` is "keep until complete": it moves forward until done.
public struct OneOffTask: Codable, Hashable, Sendable {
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
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "a task needs an id"))
        }
        self.id = id
        name = c.string(.name) ?? ""
        time = c.nonEmptyString(.time)
        goalId = c.nonEmptyString(.goalId)
        carryOver = c.truthy(.carryOver)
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

    public init(oneOff: [OneOffTask] = [], completed: [String: Bool] = [:], removedRecurring: [String] = []) {
        self.oneOff = oneOff; self.completed = completed; self.removedRecurring = removedRecurring
    }

    enum CodingKeys: String, CodingKey { case oneOff, completed, removedRecurring }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oneOff = c.lossy([OneOffTask].self, .oneOff) ?? []
        let ticks = (try? c.decodeIfPresent([String: Truthy].self, forKey: .completed)) ?? nil
        completed = (ticks ?? [:]).mapValues(\.value)
        removedRecurring = c.lossy([String].self, .removedRecurring) ?? []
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

    public init(id: String, name: String, kind: String? = nil, achievedDate: DateKey? = nil,
                colorSlot: Int? = nil, icon: String? = nil) {
        self.id = id; self.name = name; self.kind = kind; self.achievedDate = achievedDate
        self.colorSlot = colorSlot; self.icon = icon
    }

    enum CodingKeys: String, CodingKey { case id, name, kind, achievedDate, colorSlot, icon }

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
    }
}
