import Foundation

// A backup: everything, as one JSON file the person keeps somewhere safe.
//
// Restoring replaces what a backup holds and leaves alone what it does not — a backup
// with no `game`, say, leaves the pets where they are. Read forgivingly, like everything
// stored: a section of the wrong shape is treated as absent rather than failing the whole
// restore.

public struct Backup: Codable, Sendable {
    public var exportedAt: String?
    public var goals: [Goal]?
    public var recurring: [RepeatingTask]?
    public var presets: [Preset]?
    public var days: [DateKey: Day]?
    public var game: Game?
    /// Tasks with no day; absent from backups made before missions, and from those with none.
    public var undated: [UndatedTask]?

    public init(exportedAt: String? = nil, goals: [Goal]? = nil, recurring: [RepeatingTask]? = nil,
                presets: [Preset]? = nil, days: [DateKey: Day]? = nil, game: Game? = nil,
                undated: [UndatedTask]? = nil) {
        self.exportedAt = exportedAt; self.goals = goals; self.recurring = recurring
        self.presets = presets; self.days = days; self.game = game; self.undated = undated
    }

    /// Everything in a snapshot.
    public init(_ s: Snapshot, exportedAt: Date) {
        self.init(exportedAt: ISO8601DateFormatter().string(from: exportedAt), goals: s.goals, recurring: s.recurring,
                  presets: s.presets, days: s.days, game: s.game, undated: s.undated.isEmpty ? nil : s.undated)
    }

    enum CodingKeys: String, CodingKey { case exportedAt, goals, recurring, presets, days, game, undated }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exportedAt = c.string(.exportedAt)
        goals = c.lossy([Goal].self, .goals)
        recurring = c.lossy([RepeatingTask].self, .recurring)
        presets = c.lossy([Preset].self, .presets)
        days = (try? c.decodeIfPresent([DateKey: Day].self, forKey: .days)) ?? nil
        // An object, not a list: a list in its place is not a hatchery.
        game = (try? c.decodeIfPresent(Game.self, forKey: .game)) ?? nil
        undated = c.lossy([UndatedTask].self, .undated)
    }

    /// Reads a backup file; nil if it is not one.
    public static func read(_ data: Data) -> Backup? {
        guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return nil }
        let holdsAnything = backup.goals != nil || backup.recurring != nil || backup.presets != nil
            || backup.days != nil || backup.game != nil || backup.undated != nil
        return holdsAnything ? backup : nil
    }

    /// The file's contents, readable by a person.
    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
