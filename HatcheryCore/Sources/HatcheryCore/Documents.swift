import Foundation

// Records as cloud documents: the shape each one is written in, and how it is read back.
//
// A document is a plain dictionary of JSON values — strings, numbers, booleans, null,
// arrays and maps — which is everything a document database stores and nothing that ties
// these rules to one. The fields are the records' own Codable fields, so a goal in the
// cloud reads exactly like a goal in a backup, plus what puts it back in place: its
// position in its list, the day a task is on, when a tick was said.
//
// Reading is as forgiving as everywhere else: a field of the wrong type costs that field,
// and a document that is not a record at all is skipped rather than failing the rest.
//
// Where they live, per account:
//
//     goals/{goal id}          repeats/{repeat id}        presets/{preset id}
//     tasks/{task id}          ticks/{date}_{task id}     skips/{date}_{repeat id}
//     games/{device id}        undated/{task id}
//
// Ticks and skips are keyed by what they are about, so there is only ever one of each.
// The hatchery is saved one copy per device and the copies merged on reading (see
// `Game.merging`), so two phones feeding pets offline at once both keep what they did.

public typealias Document = [String: Any]

public enum Documents {
    public enum Kind: String, CaseIterable, Sendable {
        case goals, repeats, presets, tasks, ticks, skips, games, undated
    }

    public static func tickId(date: DateKey, taskId: String) -> String { "\(date)_\(taskId)" }
    public static func skipId(date: DateKey, repeatId: String) -> String { "\(date)_\(repeatId)" }

    // ---- writing ----

    public static func goal(_ p: Positioned<Goal>) -> Document { encode(p.value, ["position": p.position]) }
    public static func repeating(_ p: Positioned<RepeatingTask>) -> Document { encode(p.value, ["position": p.position]) }
    public static func preset(_ p: Positioned<Preset>) -> Document { encode(p.value, ["position": p.position]) }
    public static func task(_ t: StoredTask) -> Document { encode(t.task, ["date": t.date, "position": t.position]) }

    /// `on`, the day the tick was made, only when there is one: an untick, or a tick saved
    /// before the daily limit, is written as it always was.
    public static func tick(_ t: Tick) -> Document {
        var d: Document = ["date": t.date, "taskId": t.taskId, "done": t.done, "at": t.at.timeIntervalSince1970]
        if t.done, let on = t.on, !on.isEmpty { d["on"] = on }
        return d
    }

    public static func skip(_ s: Skip) -> Document { ["date": s.date, "repeatId": s.repeatId] }

    public static func game(_ g: SavedGame) -> Document { encode(g.game, ["at": g.at.timeIntervalSince1970]) }

    /// A task with no day (Missions.swift). Its own collection, so an app from before
    /// missions never sees one.
    public static func undated(_ p: Positioned<UndatedTask>) -> Document { encode(p.value, ["position": p.position]) }

    /// Every record as (kind, document id, document), for writing a set of records at once.
    public static func all(_ r: Records) -> [(kind: Kind, id: String, data: Document)] {
        var out: [(kind: Kind, id: String, data: Document)] = []
        for g in r.goals { out.append((.goals, g.value.id, goal(g))) }
        for p in r.repeats { out.append((.repeats, p.value.id, repeating(p))) }
        for p in r.presets { out.append((.presets, p.value.id, preset(p))) }
        for t in r.tasks { out.append((.tasks, t.task.id, task(t))) }
        for t in r.ticks { out.append((.ticks, tickId(date: t.date, taskId: t.taskId), tick(t))) }
        for s in r.skips { out.append((.skips, skipId(date: s.date, repeatId: s.repeatId), skip(s))) }
        for g in r.games { out.append((.games, g.device ?? "unknown", game(g))) }
        for u in r.undated { out.append((.undated, u.value.id, undated(u))) }
        return out
    }

    // ---- reading ----

    public static func goal(id: String, _ d: Document) -> Positioned<Goal>? {
        decode(Goal.self, d, id: id).map { Positioned($0, at: number(d["position"]) ?? 0) }
    }

    public static func repeating(id: String, _ d: Document) -> Positioned<RepeatingTask>? {
        decode(RepeatingTask.self, d, id: id).map { Positioned($0, at: number(d["position"]) ?? 0) }
    }

    public static func preset(id: String, _ d: Document) -> Positioned<Preset>? {
        decode(Preset.self, d, id: id).map { Positioned($0, at: number(d["position"]) ?? 0) }
    }

    public static func task(id: String, _ d: Document) -> StoredTask? {
        guard let date = d["date"] as? String, !date.isEmpty, let task = decode(OneOffTask.self, d, id: id) else { return nil }
        return StoredTask(task, on: date, at: number(d["position"]) ?? 0)
    }

    public static func tick(_ d: Document) -> Tick? {
        guard let date = d["date"] as? String, let taskId = d["taskId"] as? String else { return nil }
        let on = (d["on"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return Tick(date: date, taskId: taskId, done: d["done"] as? Bool ?? false,
                    at: Date(timeIntervalSince1970: number(d["at"]) ?? 0), on: on)
    }

    public static func skip(_ d: Document) -> Skip? {
        guard let date = d["date"] as? String, let repeatId = d["repeatId"] as? String else { return nil }
        return Skip(date: date, repeatId: repeatId)
    }

    public static func undated(id: String, _ d: Document) -> Positioned<UndatedTask>? {
        decode(UndatedTask.self, d, id: id).map { Positioned($0, at: number(d["position"]) ?? 0) }
    }

    public static func game(id: String, _ d: Document) -> SavedGame? {
        decode(Game.self, d, id: nil).map { SavedGame($0, at: Date(timeIntervalSince1970: number(d["at"]) ?? 0), device: id) }
    }

    /// Reads one kind's documents into `records`, replacing what it held of that kind.
    public static func read(_ kind: Kind, _ docs: [(id: String, data: Document)], into records: inout Records) {
        switch kind {
        case .goals: records.goals = docs.compactMap { goal(id: $0.id, $0.data) }
        case .repeats: records.repeats = docs.compactMap { repeating(id: $0.id, $0.data) }
        case .presets: records.presets = docs.compactMap { preset(id: $0.id, $0.data) }
        case .tasks: records.tasks = docs.compactMap { task(id: $0.id, $0.data) }
        case .ticks: records.ticks = docs.compactMap { tick($0.data) }
        case .skips: records.skips = docs.compactMap { skip($0.data) }
        case .games: records.games = docs.compactMap { game(id: $0.id, $0.data) }
        case .undated: records.undated = docs.compactMap { undated(id: $0.id, $0.data) }
        }
    }

    /// The ids of what `records` holds of one kind, as its documents are named.
    public static func ids(_ kind: Kind, in r: Records) -> [String] {
        switch kind {
        case .goals: r.goals.map(\.value.id)
        case .repeats: r.repeats.map(\.value.id)
        case .presets: r.presets.map(\.value.id)
        case .tasks: r.tasks.map(\.task.id)
        case .ticks: r.ticks.map { tickId(date: $0.date, taskId: $0.taskId) }
        case .skips: r.skips.map { skipId(date: $0.date, repeatId: $0.repeatId) }
        case .games: r.games.map { $0.device ?? "unknown" }
        case .undated: r.undated.map(\.value.id)
        }
    }

    // ---- through JSON ----

    static func encode<T: Encodable>(_ value: T, _ extra: Document) -> Document {
        guard let data = try? JSONEncoder().encode(value),
              let object = try? JSONSerialization.jsonObject(with: data),
              var doc = object as? Document else { return extra }
        for (key, value) in extra { doc[key] = value }
        return doc
    }

    /// Decodes a record from a document, with the document's own id standing for the
    /// record's — a document renamed by hand still reads as the record it is filed as.
    static func decode<T: Decodable>(_ type: T.Type, _ d: Document, id: String?) -> T? {
        var doc = d
        if let id { doc["id"] = id }
        // Anything that is not plain JSON — a timestamp written by another tool, say — is
        // dropped rather than allowed to fail the conversion.
        doc = doc.filter { JSONSerialization.isValidJSONObject(["v": $0.value]) }
        guard let data = try? JSONSerialization.data(withJSONObject: doc) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as Double: n
        case let n as Int: Double(n)
        case let n as NSNumber: n.doubleValue
        default: nil
        }
    }
}
