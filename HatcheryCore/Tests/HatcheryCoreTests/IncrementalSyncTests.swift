import Foundation
import Testing
@testable import HatcheryCore

// Asking the server only for what changed: when a launch reads everything, when it reads
// only recent changes, and how what a listener reports updates the phone's copy.

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 60 * 60
private let day: TimeInterval = 24 * hour

@Suite("Syncing only what changed")
struct IncrementalSyncTests {
    @Test func aPhoneThatHasNeverSyncedReadsEverything() {
        #expect(Sync.since(Sync.Marks(), cached: true, now: now) == nil)
        #expect(Sync.since(Sync.Marks(last: now - hour), cached: true, now: now) == nil)
    }

    @Test func afterAFullReadALaunchAsksForADayBeforeTheLastSync() {
        let marks = Sync.Marks(last: now - 3 * hour, full: now - 2 * day)
        #expect(Sync.since(marks, cached: true, now: now) == now - 3 * hour - day)
    }

    @Test func aWeekOnItReadsEverythingAgain() {
        let marks = Sync.Marks(last: now - hour, full: now - 7 * day)
        #expect(Sync.since(marks, cached: true, now: now) == nil)
        let justUnder = Sync.Marks(last: now - hour, full: now - 7 * day + 60)
        #expect(Sync.since(justUnder, cached: true, now: now) != nil)
    }

    @Test func anEmptyCopyOnThePhoneReadsEverything() {
        let marks = Sync.Marks(last: now - hour, full: now - day)
        #expect(Sync.since(marks, cached: false, now: now) == nil)
    }

    @Test func aClockThatWentBackReadsEverything() {
        let marks = Sync.Marks(last: now + hour, full: now - day)
        #expect(Sync.since(marks, cached: true, now: now) == nil)
        let fullAhead = Sync.Marks(last: now - hour, full: now + hour)
        #expect(Sync.since(fullAhead, cached: true, now: now) == nil)
    }

    @Test func aSyncIsRememberedFromWhenItsListenersStarted() {
        let before = Sync.Marks(last: now - day, full: now - 3 * day)
        #expect(Sync.synced(before, started: now, full: false) == Sync.Marks(last: now, full: now - 3 * day))
        #expect(Sync.synced(before, started: now, full: true) == Sync.Marks(last: now, full: now))
    }

    @Test func everyWriteIsStampedAndADeletionIsATombstone() {
        let doc = Sync.stamped(["name": "Home"], at: now)
        #expect(doc["name"] as? String == "Home")
        #expect(doc[Sync.updated] as? Double == now.timeIntervalSince1970)
        #expect(!Sync.isTombstone(doc))
        let gone = Sync.tombstone(at: now)
        #expect(Sync.isTombstone(gone) && gone[Sync.updated] as? Double == now.timeIntervalSince1970)
    }

    @Test func whatAListenerReportsUpdatesTheCopy() {
        var docs: [String: Document] = ["a": ["n": 1], "b": ["n": 2], "c": ["n": 3]]
        Sync.apply([
            .put(id: "a", data: ["n": 10]),      // changed
            .put(id: "b", data: Sync.tombstone(at: now)),  // deleted, by a tombstone
            .gone(id: "c"),                      // deleted outright, by an older app
            .put(id: "d", data: ["n": 4]),       // new
            .put(id: "e", data: Sync.tombstone(at: now)),  // deleted before this phone saw it
        ], to: &docs)
        #expect(docs.keys.sorted() == ["a", "d"])
        #expect(docs["a"]?["n"] as? Int == 10)
        #expect(Sync.ordered(docs).map(\.id) == ["a", "d"])
    }

    @Test func aStampedDocumentStillReadsAsItsRecord() {
        let goal = Positioned(Goal(id: "g", name: "Home"), at: 1)
        var records = Records()
        Documents.read(.goals, [(id: "g", data: Sync.stamped(Documents.goal(goal), at: now))], into: &records)
        #expect(records.goals.map(\.value) == [goal.value])
        var none = Records()
        Documents.read(.ticks, [(id: "x", data: Sync.tombstone(at: now))], into: &none)
        #expect(none.ticks.isEmpty)
    }
}
