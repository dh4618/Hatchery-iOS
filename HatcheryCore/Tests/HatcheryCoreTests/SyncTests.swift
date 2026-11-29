import Foundation
import Testing
@testable import HatcheryCore

// Records as cloud documents, two hatcheries becoming one, and a phone's records joining
// an account.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Suite("Records as documents")
struct DocumentTests {
    /// Through JSON and back, as a document database hands a document back: numbers and
    /// booleans as JSON values, not as the Swift types they were written as.
    func roundTrip(_ d: Document) -> Document {
        let data = try! JSONSerialization.data(withJSONObject: d)
        return try! JSONSerialization.jsonObject(with: data) as! Document
    }

    @Test func everyKindReadsBackAsWritten() {
        let records = Records(
            goals: [Positioned(Goal(id: "g", name: "Home", kind: "project", achievedDate: "2026-11-01", colorSlot: 3, icon: "leaf"), at: 2)],
            repeats: [Positioned(RepeatingTask(id: "r", name: "Rent", time: "09:00", goalId: "g", freq: "monthly", days: [1, 2],
                                               monthDays: [31], createdDate: "2026-01-01", endDate: "2027-01-01"), at: 0.5)],
            presets: [Positioned(Preset(id: "p", name: "Laundry", carryOver: true), at: 1)],
            tasks: [StoredTask(OneOffTask(id: "t", name: "Call", time: "10:30", goalId: "g", carryOver: true), on: "2026-11-29", at: 3)],
            ticks: [Tick(date: "2026-11-29", taskId: "t", done: true, at: t0)],
            skips: [Skip(date: "2026-11-28", repeatId: "r")],
            games: [SavedGame(Game(baseline: 0, spent: 4, eggs: [Entry(id: "e", species: "fox", progress: 0)],
                                   creatures: [Entry(id: "c", species: "cat", progress: 2)], activeId: "c",
                                   icon: Icon(species: "cat", stage: .young), owned: ["cushion"], room: ["nest": "nest-woven"]),
                              at: t0, device: "phone")]
        )
        var back = Records()
        for kind in Documents.Kind.allCases {
            let docs = Documents.all(records).filter { $0.kind == kind }.map { (id: $0.id, data: roundTrip($0.data)) }
            Documents.read(kind, docs, into: &back)
        }
        #expect(back.goals.map(\.value) == records.goals.map(\.value) && back.goals[0].position == 2)
        #expect(back.repeats.map(\.value) == records.repeats.map(\.value) && back.repeats[0].position == 0.5)
        #expect(back.presets.map(\.value) == records.presets.map(\.value))
        #expect(back.tasks.map(\.task) == records.tasks.map(\.task) && back.tasks[0].date == "2026-11-29" && back.tasks[0].position == 3)
        #expect(back.ticks.count == 1 && back.ticks[0].done && back.ticks[0].at == t0 && back.ticks[0].taskId == "t")
        #expect(back.skips.count == 1 && back.skips[0].repeatId == "r")
        #expect(back.games.count == 1 && back.games[0].game == records.games[0].game && back.games[0].device == "phone")
        #expect(Snapshot(back).days == Snapshot(records).days)
    }

    @Test func idsAreWhatTheyAreAbout() {
        let r = Records(ticks: [Tick(date: "2026-11-29", taskId: "a", done: true, at: t0)],
                        skips: [Skip(date: "2026-11-29", repeatId: "r")])
        #expect(Documents.ids(.ticks, in: r) == ["2026-11-29_a"])
        #expect(Documents.ids(.skips, in: r) == ["2026-11-29_r"])
    }

    @Test func theDocumentsIdStandsForTheRecords() {
        let g = Documents.goal(id: "real", ["id": "stale", "name": "Home", "position": 1])
        #expect(g?.value.id == "real")
    }

    @Test func somethingThatIsNotARecordIsSkipped() {
        #expect(Documents.task(id: "t", ["name": "No day"]) == nil, "a task needs its day")
        #expect(Documents.tick(["taskId": "a"]) == nil)
        #expect(Documents.goal(id: "g", ["name": 42, "position": "x"])?.value.name == "", "a field of the wrong type costs that field")
        var r = Records()
        Documents.read(.tasks, [(id: "a", data: ["name": "x"]), (id: "b", data: ["name": "y", "date": "2026-11-29"])], into: &r)
        #expect(r.tasks.map(\.task.id) == ["b"])
    }
}

@Suite("Two hatcheries becoming one")
struct CombiningTests {
    @Test func whatEachSpentCountsTogether() {
        // Each side earned on its own ticks; once both sets of ticks count, so does what
        // each spent, or the joined account would be handed the other side's stars free.
        let account = Game(baseline: 2, spent: 5)
        let phone = Game(baseline: 1, spent: 3)
        let joined = account.combining(phone)
        #expect(joined.baseline == 0 && joined.spent == 11)
        #expect(joined.stars(total: 20).balance == account.stars(total: 12).balance + phone.stars(total: 8).balance)
    }

    @Test func everythingRaisedIsKeptAndTheAccountsChoicesStand() {
        let account = Game(baseline: 0, spent: 3, eggs: [Entry(id: "a1")], creatures: [Entry(id: "a2", species: "fox", progress: 2)],
                           activeId: "a2", icon: Icon(species: "fox", stage: .kid), owned: ["cushion"], room: ["nest": "nest-woven"])
        let phone = Game(baseline: 0, spent: 2, eggs: [Entry(id: "p1", species: "frog", progress: 0)],
                         creatures: [Entry(id: "p2", species: "cat", progress: 3)],
                         activeId: "p2", icon: Icon(species: "cat", stage: .adult), owned: ["cushion"], room: ["carpet": "carpet-round"])
        let joined = account.combining(phone)
        #expect(joined.creatures.map(\.id) == ["a2", "p2"] && joined.eggs.map(\.id) == ["a1", "p1"])
        #expect(joined.activeId == "a2" && joined.icon == Icon(species: "fox", stage: .kid))
        #expect(joined.owned == ["cushion"])
        #expect(joined.room == ["nest": "nest-woven", "carpet": "carpet-round"])
    }

    @Test func anEmptyAccountTakesThePhonesHatchery() {
        let phone = Game(baseline: 0, spent: 2, creatures: [Entry(id: "c", species: "cat", progress: 1)], activeId: "c")
        let joined = Game(baseline: 0).combining(phone)
        #expect(joined.creatures == phone.creatures && joined.activeId == "c" && joined.spent == 2)
    }

    @Test func aCopySavedFromItOutweighsTheAccountsOldCopies() {
        // Other devices' copies of the account's hatchery stay in the cloud; merging takes
        // the most spent and the earliest baseline, so the joined copy must win both.
        let old = Game(baseline: 4, spent: 1, eggs: [Entry(id: "a")])
        let joined = old.combining(Game(baseline: 0, spent: 2, eggs: [Entry(id: "b")]))
        let merged = Game.merging([SavedGame(old, at: t0), SavedGame(joined, at: t0.addingTimeInterval(1))])
        #expect(merged.spent == joined.spent && merged.baseline == 0)
        #expect(merged.stars(total: 30).balance == joined.stars(total: 30).balance)
    }
}

@Suite("A phone joining an account")
struct JoiningTests {
    let account = Records(
        goals: [Positioned(Goal(id: "g1", name: "Work"), at: 0), Positioned(Goal(id: "g2", name: "Home"), at: 1)],
        tasks: [StoredTask(OneOffTask(id: "t1", name: "Account task"), on: "2026-11-29", at: 0)],
        ticks: [Tick(date: "2026-11-29", taskId: "t1", done: true, at: t0)],
        games: [SavedGame(Game(baseline: 0, spent: 3, eggs: [Entry(id: "ae")]), at: t0, device: "ipad")]
    )

    @Test func nothingLocalAddsNothing() {
        let add = Records.joining(Records(), into: account, device: "phone", now: t0)
        #expect(add.isEmpty)
    }

    @Test func newRecordsGoAfterTheAccountsOwn() {
        let local = Records(
            goals: [Positioned(Goal(id: "g9", name: "Garden"), at: 0), Positioned(Goal(id: "g2", name: "Home (phone)"), at: 1)],
            tasks: [StoredTask(OneOffTask(id: "t9", name: "Phone task"), on: "2026-11-29", at: 0),
                    StoredTask(OneOffTask(id: "t8", name: "Earlier"), on: "2026-11-28", at: 0)]
        )
        let add = Records.joining(local, into: account, device: "phone", now: t0)
        #expect(add.goals.map(\.value.id) == ["g9"], "a goal the account already has is not overwritten")
        #expect(add.goals[0].position == 2)
        #expect(add.tasks.map(\.task.id) == ["t8", "t9"])
        #expect(add.tasks.first { $0.task.id == "t9" }?.position == 1, "after the account's task on that day")
        #expect(add.tasks.first { $0.task.id == "t8" }?.position == 0)
    }

    @Test func theAccountsTickStandsAndTheRestAreAdded() {
        let local = Records(ticks: [
            Tick(date: "2026-11-29", taskId: "t1", done: false, at: t0.addingTimeInterval(60)),
            Tick(date: "2026-11-29", taskId: "t9", done: true, at: t0),
            Tick(date: "2026-11-29", taskId: "t9", done: false, at: t0.addingTimeInterval(5)),
        ])
        let add = Records.joining(local, into: account, device: "phone", now: t0)
        #expect(add.ticks.count == 1 && add.ticks[0].taskId == "t9" && add.ticks[0].done == false, "the latest local word")
    }

    @Test func theHatcheriesAreCombinedIntoThisDevicesCopy() {
        let local = Records(games: [SavedGame(Game(baseline: 0, spent: 2, eggs: [Entry(id: "pe")]), at: t0)])
        let add = Records.joining(local, into: account, device: "phone", now: t0)
        #expect(add.games.count == 1 && add.games[0].device == "phone")
        let after = Game.merging(account.games + add.games)
        #expect(after.eggs.map(\.id).sorted() == ["ae", "pe"] && after.spent == 5)
    }
}
