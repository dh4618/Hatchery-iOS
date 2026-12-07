import SwiftData
@_exported import HatcheryCore

/// Opening the store.
public enum HatcheryStore {
    /// Every record type the store holds.
    public static var models: [any PersistentModel.Type] {
        [GoalRecord.self, RepeatRecord.self, PresetRecord.self, TaskRecord.self, TickRecord.self, SkipRecord.self, GameRecord.self,
         UndatedRecord.self]
    }

    /// The store on the phone: what the app keeps while nobody is signed in. Never synced
    /// by itself — signing in moves what it holds into the account, which is what syncs —
    /// so it asks SwiftData for no iCloud at all, whatever capabilities the app is given.
    ///
    /// `inMemory` is for tests, previews and the demo: nothing is written.
    public static func container(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
