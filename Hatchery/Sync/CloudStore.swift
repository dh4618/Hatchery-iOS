@preconcurrency import FirebaseFirestore
import Foundation
import HatcheryStore

/// The account's store: Firestore, under `users/{uid}`, one collection per kind of record
/// (see `Documents` in the core for the shapes and the names).
///
/// Firestore keeps a copy on the phone, so this works offline: a change is in that copy at
/// once and goes to the server when it can, and listeners hear about it — and about every
/// other device's changes — as they land. What this holds is always the latest those
/// listeners have said; a change also updates it straight away, so the next tap reads it.
///
/// It reads the whole account from the server only on a phone's first sync and once a week
/// after. Otherwise it starts from Firestore's copy on the phone, which costs no reads, and
/// listens only to what changed since a day before the last sync. Every write says when it
/// was made, and a deletion leaves a tombstone, so that is enough. The rules are `Sync`, in
/// the core.
@MainActor
final class CloudStore: RecordStore {
    let uid: String
    /// Which device this is, for its copy of the hatchery.
    let device: String
    var onChange: (() -> Void)?
    /// A write the server refused, or a listener that failed.
    var onError: ((String) -> Void)?

    /// Every kind has been read from the server, not only from the phone's copy — so what
    /// this holds is the account as it is, which is what a first sign-in needs before it
    /// adds the phone's records to it.
    private(set) var isSynced = false
    private var whenSynced: [() -> Void] = []
    var isComplete: Bool { isSynced }

    private var held = Records()
    /// The documents behind `held`, by collection and id, as the listeners last said.
    private var docs: [Documents.Kind: [String: Document]] = [:]
    private var fromServer = Set<Documents.Kind>()
    private var listeners: [ListenerRegistration] = []
    private let db = Firestore.firestore()
    /// When this launch's listeners started, and whether they read everything.
    private let started = Date()
    private var full = true
    /// What the phone's copy held for each collection, before listening.
    private var cached: [Documents.Kind: [(id: String, data: Document)]] = [:]
    private var stopped = false

    init(uid: String, device: String) {
        self.uid = uid
        self.device = device
        readCache()
    }

    /// Runs `action` once the account has been read from the server — now, if it has.
    func afterSync(_ action: @escaping () -> Void) {
        if isSynced { action() } else { whenSynced.append(action) }
    }

    func stop() {
        stopped = true
        for listener in listeners { listener.remove() }
        listeners = []
    }

    // ---- remembering when it synced ----

    private var marksKey: String { "sync.\(uid)" }

    private var marks: Sync.Marks {
        get {
            let d = UserDefaults.standard
            func date(_ key: String) -> Date? {
                d.object(forKey: key) == nil ? nil : Date(timeIntervalSince1970: d.double(forKey: key))
            }
            return Sync.Marks(last: date(marksKey + ".last"), full: date(marksKey + ".full"))
        }
        set {
            let d = UserDefaults.standard
            func put(_ value: Date?, _ key: String) {
                if let value { d.set(value.timeIntervalSince1970, forKey: key) } else { d.removeObject(forKey: key) }
            }
            put(newValue.last, marksKey + ".last")
            put(newValue.full, marksKey + ".full")
        }
    }

    // ---- reading ----

    private func collection(_ kind: Documents.Kind) -> CollectionReference {
        db.collection("users").document(uid).collection(kind.rawValue)
    }

    /// First, what the phone's copy already holds — read from the phone, so it costs
    /// nothing — to decide whether to ask the server for everything or only what changed.
    private func readCache() {
        for kind in Documents.Kind.allCases {
            // Firestore calls back on the main queue. Only plain values cross over.
            collection(kind).getDocuments(source: .cache) { [weak self] snapshot, _ in
                let found = snapshot?.documents.map { (id: $0.documentID, data: $0.data()) } ?? []
                guard let store = self else { return }
                MainActor.assumeIsolated { store.readFromCache(kind, found) }
            }
        }
    }

    private func readFromCache(_ kind: Documents.Kind, _ found: [(id: String, data: Document)]) {
        cached[kind] = found
        guard !stopped, cached.count == Documents.Kind.allCases.count else { return }
        let anything = cached.values.contains { !$0.isEmpty }
        let since = Sync.since(marks, cached: anything, now: started)
        full = since == nil
        if since != nil {
            // Only changes are coming, so start from everything the phone already has.
            for (each, list) in cached {
                Sync.apply(list.map { Sync.Change.put(id: $0.id, data: $0.data) }, to: &docs[each, default: [:]])
                rebuild(each)
            }
            onChange?()
        }
        cached = [:]
        listen(since: since)
    }

    private func listen(since: Date?) {
        for kind in Documents.Kind.allCases {
            let query: Query = since.map {
                collection(kind).whereField(Sync.updated, isGreaterThanOrEqualTo: $0.timeIntervalSince1970)
            } ?? collection(kind)
            let registration = query.addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                guard let store = self else { return }
                if let error {
                    let message = error.localizedDescription
                    MainActor.assumeIsolated { store.onError?(message) }
                    return
                }
                guard let snapshot else { return }
                let changes: [Sync.Change] = snapshot.documentChanges.map { change in
                    change.type == .removed ? Sync.Change.gone(id: change.document.documentID)
                        : Sync.Change.put(id: change.document.documentID, data: change.document.data())
                }
                let fromServer = !snapshot.metadata.isFromCache
                MainActor.assumeIsolated { store.received(kind, changes, fromServer: fromServer) }
            }
            listeners.append(registration)
        }
    }

    private func received(_ kind: Documents.Kind, _ changes: [Sync.Change], fromServer server: Bool) {
        Sync.apply(changes, to: &docs[kind, default: [:]])
        rebuild(kind)
        if server { fromServer.insert(kind) }
        onChange?()
        if !isSynced && fromServer.count == Documents.Kind.allCases.count {
            isSynced = true
            marks = Sync.synced(marks, started: started, full: full)
            let actions = whenSynced
            whenSynced = []
            for action in actions { action() }
        }
    }

    /// `held`'s records of one kind, from the documents behind them.
    private func rebuild(_ kind: Documents.Kind) {
        var part = Records()
        Documents.read(kind, Sync.ordered(docs[kind] ?? [:]), into: &part)
        switch kind {
        case .goals: held.goals = part.goals
        case .repeats: held.repeats = part.repeats
        case .presets: held.presets = part.presets
        case .tasks: held.tasks = part.tasks
        case .ticks: held.ticks = part.ticks
        case .skips: held.skips = part.skips
        case .games: held.games = part.games
        case .undated: held.undated = part.undated
        }
    }

    func records() throws -> Records { held }

    // ---- changing ----

    func save(_ goal: Goal) throws {
        let p = Positioned(goal, at: held.goals.first { $0.value.id == goal.id }?.position
                           ?? Snapshot.nextPosition(after: held.goals.map(\.position)))
        Self.upsert(&held.goals, p) { $0.value.id == goal.id }
        write(.goals, goal.id, Documents.goal(p))
    }

    func deleteGoal(_ id: String) throws {
        held.goals.removeAll { $0.value.id == id }
        remove(.goals, id)
    }

    func save(_ repeating: RepeatingTask) throws {
        let p = Positioned(repeating, at: held.repeats.first { $0.value.id == repeating.id }?.position
                           ?? Snapshot.nextPosition(after: held.repeats.map(\.position)))
        Self.upsert(&held.repeats, p) { $0.value.id == repeating.id }
        write(.repeats, repeating.id, Documents.repeating(p))
    }

    func deleteRepeat(_ id: String) throws {
        held.repeats.removeAll { $0.value.id == id }
        remove(.repeats, id)
    }

    func save(_ preset: Preset) throws {
        let p = Positioned(preset, at: held.presets.first { $0.value.id == preset.id }?.position
                           ?? Snapshot.nextPosition(after: held.presets.map(\.position)))
        Self.upsert(&held.presets, p) { $0.value.id == preset.id }
        write(.presets, preset.id, Documents.preset(p))
    }

    func deletePreset(_ id: String) throws {
        held.presets.removeAll { $0.value.id == id }
        remove(.presets, id)
    }

    /// A task with no day, at the end of its list when new.
    func save(_ undated: UndatedTask) throws {
        let p = Positioned(undated, at: held.undated.first { $0.value.id == undated.id }?.position
                           ?? Snapshot.nextPosition(after: held.undated.map(\.position)))
        Self.upsert(&held.undated, p) { $0.value.id == undated.id }
        write(.undated, undated.id, Documents.undated(p))
    }

    func deleteUndated(_ id: String) throws {
        held.undated.removeAll { $0.value.id == id }
        remove(.undated, id)
    }

    /// Puts a task on `date`, or — for one already saved — changes it and moves it there,
    /// keeping its place, as the ledger does.
    func save(_ task: OneOffTask, on date: DateKey) throws {
        let position = held.tasks.first { $0.task.id == task.id }?.position
            ?? Snapshot.nextPosition(after: held.tasks.filter { $0.date == date }.map(\.position))
        let stored = StoredTask(task, on: date, at: position)
        Self.upsert(&held.tasks, stored) { $0.task.id == task.id }
        write(.tasks, task.id, Documents.task(stored))
    }

    /// The task goes from the day it is stored on, and so does its tick there.
    func deleteTask(_ id: String) throws {
        let date = held.tasks.first { $0.task.id == id }?.date
        held.tasks.removeAll { $0.task.id == id }
        remove(.tasks, id)
        if let date {
            held.ticks.removeAll { $0.date == date && $0.taskId == id }
            remove(.ticks, Documents.tickId(date: date, taskId: id))
        }
    }

    func setDone(_ done: Bool, task taskId: String, on date: DateKey, tickedOn: DateKey?) throws {
        let tick = Tick(date: date, taskId: taskId, done: done, at: Date(), on: done ? tickedOn : nil)
        Self.upsert(&held.ticks, tick) { $0.date == date && $0.taskId == taskId }
        write(.ticks, Documents.tickId(date: date, taskId: taskId), Documents.tick(tick))
    }

    func skip(_ repeatId: String, on date: DateKey) throws {
        let skip = Skip(date: date, repeatId: repeatId)
        Self.upsert(&held.skips, skip) { $0.date == date && $0.repeatId == repeatId }
        write(.skips, Documents.skipId(date: date, repeatId: repeatId), Documents.skip(skip))
    }

    /// This device's copy of the hatchery. `game` is built on the merge of every copy, so
    /// it already holds what the others did.
    func save(_ game: Game) throws {
        let saved = SavedGame(game, at: Date(), device: device)
        Self.upsert(&held.games, saved) { $0.device == device }
        write(.games, device, Documents.game(saved))
    }

    /// Replaces what a backup holds and leaves alone what it does not, as the ledger does.
    func restore(_ backup: Backup) throws {
        var replaced = Records()
        var kinds: [Documents.Kind] = []
        if let goals = backup.goals {
            kinds.append(.goals)
            replaced.goals = goals.enumerated().map { Positioned($1, at: Double($0)) }
        }
        if let recurring = backup.recurring {
            kinds.append(.repeats)
            replaced.repeats = recurring.enumerated().map { Positioned($1, at: Double($0)) }
        }
        if let presets = backup.presets {
            kinds.append(.presets)
            replaced.presets = presets.enumerated().map { Positioned($1, at: Double($0)) }
        }
        if let days = backup.days {
            kinds += [.tasks, .ticks, .skips]
            let at = Date()
            for (date, day) in days.sorted(by: { $0.key < $1.key }) {
                replaced.tasks += day.oneOff.enumerated().map { StoredTask($1, on: date, at: Double($0)) }
                replaced.ticks += day.completed.map {
                    Tick(date: date, taskId: $0.key, done: $0.value, at: at, on: $0.value ? day.tickedOn[$0.key] : nil)
                }
                replaced.skips += day.removedRecurring.map { Skip(date: date, repeatId: $0) }
            }
        }
        if let game = backup.game {
            // Every copy goes, so no other device's older copy is merged back in.
            kinds.append(.games)
            replaced.games = [SavedGame(game, at: Date(), device: device)]
        }
        // A backup's days hold every task with a day; one from before missions has no list,
        // and restoring it clears the list too, so nothing waits that the backup never had.
        if backup.days != nil || backup.undated != nil {
            kinds.append(.undated)
            replaced.undated = (backup.undated ?? []).enumerated().map { Positioned($1, at: Double($0)) }
        }

        var ops: [Op] = []
        for kind in kinds {
            for id in Documents.ids(kind, in: held) { ops.append(.delete(kind, id)) }
        }
        for doc in Documents.all(replaced) { ops.append(.set(doc.kind, doc.id, doc.data)) }
        for kind in kinds {
            switch kind {
            case .goals: held.goals = replaced.goals
            case .repeats: held.repeats = replaced.repeats
            case .presets: held.presets = replaced.presets
            case .tasks: held.tasks = replaced.tasks
            case .ticks: held.ticks = replaced.ticks
            case .skips: held.skips = replaced.skips
            case .games: held.games = replaced.games
            case .undated: held.undated = replaced.undated
            }
        }
        commit(ops)
        onChange?()
    }

    /// Adds records made elsewhere — a phone's, on its first sign-in.
    func add(_ records: Records) {
        guard !records.isEmpty else { return }
        held.goals += records.goals
        held.repeats += records.repeats
        held.presets += records.presets
        held.tasks += records.tasks
        held.ticks += records.ticks
        held.skips += records.skips
        held.undated += records.undated
        for game in records.games { Self.upsert(&held.games, game) { $0.device == game.device } }
        commit(Documents.all(records).map { .set($0.kind, $0.id, $0.data) })
        onChange?()
    }

    /// Everything in the account, gone — for deleting the account. Waits for the server,
    /// since the account itself goes next and could not finish this afterwards.
    func deleteEverything() async throws {
        var ops: [Op] = []
        for kind in Documents.Kind.allCases {
            for id in Documents.ids(kind, in: held) { ops.append(.delete(kind, id)) }
        }
        for batch in batches(ops, hard: true) {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                batch.commit { error in
                    if let error { done.resume(throwing: error) } else { done.resume() }
                }
            }
        }
        held = Records()
        docs = [:]
        marks = Sync.Marks()
        onChange?()
    }

    // ---- writing ----

    private enum Op {
        case set(Documents.Kind, String, Document)
        case delete(Documents.Kind, String)
    }

    /// Every write says when it was made, so phones that only ask what changed hear of it.
    private func write(_ kind: Documents.Kind, _ id: String, _ data: Document) {
        let stamped = Sync.stamped(data, at: Date())
        docs[kind, default: [:]][id] = stamped
        collection(kind).document(id).setData(stamped) { [weak self] error in self?.report(error) }
        onChange?()
    }

    /// A deletion leaves a tombstone rather than nothing, for the same reason.
    private func remove(_ kind: Documents.Kind, _ id: String) {
        docs[kind]?[id] = nil
        collection(kind).document(id).setData(Sync.tombstone(at: Date())) { [weak self] error in self?.report(error) }
        onChange?()
    }

    private func commit(_ ops: [Op]) {
        for op in ops {
            switch op {
            case .set(let kind, let id, let data): docs[kind, default: [:]][id] = data
            case .delete(let kind, let id): docs[kind]?[id] = nil
            }
        }
        for batch in batches(ops) {
            batch.commit { [weak self] error in self?.report(error) }
        }
    }

    /// Firestore takes at most 500 writes in one batch. Writes are stamped and deletions
    /// leave tombstones, except when the account itself is going (`hard`).
    private func batches(_ ops: [Op], hard: Bool = false) -> [WriteBatch] {
        let at = Date()
        return stride(from: 0, to: ops.count, by: 400).map { start in
            let batch = db.batch()
            for op in ops[start..<min(start + 400, ops.count)] {
                switch op {
                case .set(let kind, let id, let data):
                    batch.setData(Sync.stamped(data, at: at), forDocument: collection(kind).document(id))
                case .delete(let kind, let id):
                    if hard {
                        batch.deleteDocument(collection(kind).document(id))
                    } else {
                        batch.setData(Sync.tombstone(at: at), forDocument: collection(kind).document(id))
                    }
                }
            }
            return batch
        }
    }

    /// Write callbacks come on the main queue too.
    private nonisolated func report(_ error: Error?) {
        guard let error else { return }
        let message = error.localizedDescription
        MainActor.assumeIsolated { self.onError?(message) }
    }

    private static func upsert<T>(_ list: inout [T], _ item: T, where matches: (T) -> Bool) {
        if let i = list.firstIndex(where: matches) { list[i] = item } else { list.append(item) }
    }
}
