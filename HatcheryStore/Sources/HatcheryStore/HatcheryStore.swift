import SwiftData
@_exported import HatcheryCore

/// Opening the store.
public enum HatcheryStore {
    /// Every record type the store holds.
    public static var models: [any PersistentModel.Type] {
        [GoalRecord.self, RepeatRecord.self, PresetRecord.self, TaskRecord.self, TickRecord.self, SkipRecord.self, GameRecord.self]
    }

    /// The app's store.
    ///
    /// Synced through the person's iCloud when the app has the iCloud capability with a
    /// CloudKit container — SwiftData's `.automatic` picks that up by itself — and kept on
    /// the device until then. Nothing else changes between the two.
    ///
    /// `inMemory` is for tests and previews: nothing is written, nothing syncs.
    public static func container(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration = inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            : ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
