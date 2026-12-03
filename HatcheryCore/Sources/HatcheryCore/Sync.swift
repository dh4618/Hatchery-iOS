import Foundation

// Keeping a phone's copy of the account up to date without reading all of it again.
//
// Firestore charges a read for every document a listener returns, and a listener that has
// been away for more than half an hour reads its whole query again. Listening to a whole
// collection, an account read every record it has ever saved each time the app opened —
// a year of ticks, over and over. So instead:
//
// - Every document an app writes carries `updated`, the time it was written, in seconds
//   since 1970 by the writing device's clock.
// - A deletion writes a tombstone, `{deleted: true, updated}`, rather than deleting the
//   document, so a phone that only asks what changed still hears of it.
// - Once a phone has read the whole account from the server, it remembers when. From then
//   on it starts from what Firestore keeps on the phone (no reads) and listens only to the
//   documents updated since a day before it last synced — the day's overlap covers clocks
//   that disagree. Every week, and whenever the phone's copy looks empty, it reads the
//   whole account again, which also picks up anything written by an app too old to stamp
//   `updated`.
//
// The Android app does the same (core/.../Sync.kt), with the same names and numbers.

public enum Sync {
    /// The field every written document carries: when it was written.
    public static let updated = "updated"
    /// The field a tombstone carries.
    public static let deleted = "deleted"

    /// How far before the last sync a phone looks again, for clocks that disagree.
    public static let overlap: TimeInterval = 24 * 60 * 60
    /// How long a phone goes on asking only for changes before reading everything again.
    public static let fullEvery: TimeInterval = 7 * 24 * 60 * 60

    /// When this phone last synced with the server, and when it last read everything.
    public struct Marks: Equatable, Sendable {
        public var last: Date?
        public var full: Date?
        public init(last: Date? = nil, full: Date? = nil) { self.last = last; self.full = full }
    }

    /// From when a launch's listeners should read: nil means everything. Everything when
    /// the phone has never read the whole account, when that was a week ago or more, when
    /// its copy holds nothing (cleared, or a new install), or when the clock has gone back
    /// before the last sync.
    public static func since(_ marks: Marks, cached: Bool, now: Date) -> Date? {
        guard cached, let last = marks.last, let full = marks.full,
              now.timeIntervalSince(full) < fullEvery, last <= now, full <= now else { return nil }
        return last.addingTimeInterval(-overlap)
    }

    /// What to remember once every collection has been read from the server, for listeners
    /// that started at `started`. A full read is remembered as one.
    public static func synced(_ marks: Marks, started: Date, full: Bool) -> Marks {
        Marks(last: started, full: full ? started : marks.full)
    }

    /// `doc`, saying when it was written.
    public static func stamped(_ doc: Document, at time: Date) -> Document {
        var out = doc
        out[updated] = time.timeIntervalSince1970
        return out
    }

    /// What a deletion writes.
    public static func tombstone(at time: Date) -> Document {
        [deleted: true, updated: time.timeIntervalSince1970]
    }

    public static func isTombstone(_ doc: Document) -> Bool {
        doc[deleted] as? Bool == true
    }

    /// One document a listener reported: there now, with these fields, or gone.
    public enum Change {
        case put(id: String, data: Document)
        case gone(id: String)
    }

    /// The documents held for one collection, after what a listener reported. A tombstone
    /// takes its document away, as a deletion does.
    public static func apply(_ changes: [Change], to docs: inout [String: Document]) {
        for change in changes {
            switch change {
            case .put(let id, let data):
                if isTombstone(data) { docs[id] = nil } else { docs[id] = data }
            case .gone(let id):
                docs[id] = nil
            }
        }
    }

    /// The documents held for one collection, in a steady order, for `Documents.read`.
    public static func ordered(_ docs: [String: Document]) -> [(id: String, data: Document)] {
        docs.keys.sorted().map { (id: $0, data: docs[$0]!) }
    }
}
