import Foundation
import HatcheryStore

/// Where the app keeps things, as the app model sees it: the phone, while nobody is signed
/// in, or the account in the cloud. Each change is the same in either; what differs is
/// where it goes and how other devices hear about it.
///
/// A store says when what it holds has changed — its own writes, or another device's
/// arriving — and the app model rebuilds what the screens show.
@MainActor
protocol RecordStore: AnyObject {
    var onChange: (() -> Void)? { get set }
    /// Whether what it holds is everything there is: the phone's store always; the
    /// account's once every kind of record has come from the server. Until then a sum over
    /// the records — what has been earned against what was spent — can be short.
    var isComplete: Bool { get }

    func records() throws -> Records

    func save(_ goal: Goal) throws
    func deleteGoal(_ id: String) throws
    func save(_ repeating: RepeatingTask) throws
    func deleteRepeat(_ id: String) throws
    func save(_ preset: Preset) throws
    func deletePreset(_ id: String) throws
    func save(_ task: OneOffTask, on date: DateKey) throws
    func deleteTask(_ id: String) throws
    /// A task with no day, in a mission or Someday.
    func save(_ undated: UndatedTask) throws
    func deleteUndated(_ id: String) throws
    /// `tickedOn` is today, for a tick: the day its star counts toward under the daily limit.
    func setDone(_ done: Bool, task taskId: String, on date: DateKey, tickedOn: DateKey?) throws
    func skip(_ repeatId: String, on date: DateKey) throws
    func save(_ game: Game) throws
    func restore(_ backup: Backup) throws
}

extension RecordStore {
    func snapshot() throws -> Snapshot { Snapshot(try records()) }
}

/// The phone's own store: SwiftData, through the ledger.
@MainActor
final class LocalStore: RecordStore {
    let ledger: Ledger
    var onChange: (() -> Void)?
    var isComplete: Bool { true }

    init(_ ledger: Ledger) { self.ledger = ledger }

    func records() throws -> Records { try ledger.records() }

    func save(_ goal: Goal) throws { try ledger.save(goal); changed() }
    func deleteGoal(_ id: String) throws { try ledger.deleteGoal(id); changed() }
    func save(_ repeating: RepeatingTask) throws { try ledger.save(repeating); changed() }
    func deleteRepeat(_ id: String) throws { try ledger.deleteRepeat(id); changed() }
    func save(_ preset: Preset) throws { try ledger.save(preset); changed() }
    func deletePreset(_ id: String) throws { try ledger.deletePreset(id); changed() }
    func save(_ task: OneOffTask, on date: DateKey) throws { try ledger.save(task, on: date); changed() }
    func deleteTask(_ id: String) throws { try ledger.deleteTask(id); changed() }
    func save(_ undated: UndatedTask) throws { try ledger.save(undated); changed() }
    func deleteUndated(_ id: String) throws { try ledger.deleteUndated(id); changed() }
    func setDone(_ done: Bool, task taskId: String, on date: DateKey, tickedOn: DateKey?) throws {
        try ledger.setDone(done, task: taskId, on: date, tickedOn: tickedOn); changed()
    }
    func skip(_ repeatId: String, on date: DateKey) throws { try ledger.skip(repeatId, on: date); changed() }
    func save(_ game: Game) throws { try ledger.save(game); changed() }
    func restore(_ backup: Backup) throws { try ledger.restore(backup); changed() }

    /// Once what it held is in an account.
    func clear() throws { try ledger.deleteEverything(); changed() }

    private func changed() { onChange?() }
}
