import Foundation
import SwiftData
import Testing
@testable import HatcheryStore

// Saving and fetching, against a real SwiftData store held in memory. What is decided —
// order, which tick wins, how two hatcheries merge — is tested in HatcheryCore; these check
// that the records carry it there and back, and that duplicates a sync can leave behind are
// folded away rather than piling up.

@MainActor
@Suite("The ledger")
struct LedgerTests {
    let container: ModelContainer
    let clock = Clock()

    init() throws { container = try HatcheryStore.container(inMemory: true) }

    /// A clock the test moves by hand.
    final class Clock: @unchecked Sendable {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        func tick(_ seconds: Double = 1) { now = now.addingTimeInterval(seconds) }
    }

    func ledger() -> Ledger {
        let clock = self.clock
        return Ledger(ModelContext(container)) { clock.now }
    }

    func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<T>())
    }

    @Test func aFreshStoreIsEmptyWithAHatcheryAtZero() throws {
        let s = try ledger().snapshot()
        #expect(s.goals.isEmpty && s.recurring.isEmpty && s.presets.isEmpty && s.days.isEmpty)
        #expect(s.game.baseline == 0 && s.game.stars(total: 0).balance == 0)
    }

    @Test func goalsKeepTheirOrderAndChangeInPlace() throws {
        let l = ledger()
        try l.save(Goal(id: "g1", name: "Home"))
        try l.save(Goal(id: "g2", name: "Work", kind: "project"))
        try l.save(Goal(id: "g1", name: "House", colorSlot: 3))
        let goals = try l.snapshot().goals
        #expect(goals.map(\.id) == ["g1", "g2"], "a change keeps its place")
        #expect(goals[0].name == "House" && goals[0].colorSlot == 3)
        #expect(goals[1].isProject)
        try l.deleteGoal("g1")
        #expect(try l.snapshot().goals.map(\.id) == ["g2"])
        #expect(try count(GoalRecord.self) == 1)
    }

    @Test func repeatsKeepTheirScheduleExactly() throws {
        let l = ledger()
        let everyDay = RepeatingTask(id: "r1", name: "Water", createdDate: "2026-11-01")
        let weekdays = RepeatingTask(id: "r2", name: "Gym", freq: "weekly", days: [1, 2, 3, 4, 5], createdDate: "2026-11-01")
        let rent = RepeatingTask(id: "r3", name: "Rent", time: "09:00", freq: "monthly", monthDays: [31], createdDate: "2026-01-01", endDate: "2027-01-01")
        let none = RepeatingTask(id: "r4", name: "Any day", freq: "weekly", days: [], createdDate: "2026-11-01")
        for r in [everyDay, weekdays, rent, none] { try l.save(r) }
        #expect(try l.snapshot().recurring == [everyDay, weekdays, rent, none], "absent and empty day lists stay distinct")
        var stopped = rent; stopped.endDate = "2026-11-30"
        try l.save(stopped)
        #expect(try l.snapshot().recurring[2].endDate == "2026-11-30")
        try l.deleteRepeat("r2")
        #expect(try l.snapshot().recurring.map(\.id) == ["r1", "r3", "r4"])
    }

    @Test func presetsRoundTrip() throws {
        let l = ledger()
        let p = Preset(id: "p1", name: "Laundry", goalId: "g1", carryOver: true)
        try l.save(p)
        #expect(try l.snapshot().presets == [p])
        try l.deletePreset("p1")
        #expect(try l.snapshot().presets.isEmpty)
    }

    @Test func tasksSitOnTheirDayInTheOrderAdded() throws {
        let l = ledger()
        try l.save(OneOffTask(id: "a", name: "First"), on: "2026-11-02")
        try l.save(OneOffTask(id: "b", name: "Second", time: "08:00"), on: "2026-11-02")
        try l.save(OneOffTask(id: "c", name: "Elsewhere", carryOver: true), on: "2026-11-03")
        let days = try l.snapshot().days
        #expect(days["2026-11-02"]?.oneOff.map(\.id) == ["a", "b"])
        #expect(days["2026-11-03"]?.oneOff.first?.carryOver == true)

        try l.save(OneOffTask(id: "a", name: "First, renamed"), on: "2026-11-04")
        let moved = try l.snapshot().days
        #expect(moved["2026-11-02"]?.oneOff.map(\.id) == ["b"], "an edit can move a task to another day")
        #expect(moved["2026-11-04"]?.oneOff.first?.name == "First, renamed")
    }

    @Test func ticksAreOneRecordWithTheLatestWord() throws {
        let l = ledger()
        try l.setDone(true, task: "a", on: "d")
        clock.tick()
        try l.setDone(false, task: "a", on: "d")
        #expect(try l.snapshot().days["d"]?.completed == ["a": false], "unticking is stored as false")
        #expect(try count(TickRecord.self) == 1, "the same record, changed")

        // A second copy, as another device would leave before syncing, is folded away by
        // the next change to that tick.
        let other = ModelContext(container)
        other.insert(TickRecord(date: "d", taskId: "a", done: true, at: clock.now.addingTimeInterval(-10)))
        try other.save()
        #expect(try count(TickRecord.self) == 2)
        #expect(try l.snapshot().days["d"]?.completed["a"] == false, "until then the latest still wins")
        clock.tick()
        try l.setDone(true, task: "a", on: "d")
        #expect(try count(TickRecord.self) == 1)
        #expect(try l.snapshot().days["d"]?.completed["a"] == true)
    }

    @Test func aTickKeepsTheDayItWasMadeAndAnUntickForgetsIt() throws {
        let l = ledger()
        try l.setDone(true, task: "a", on: "2026-11-30", tickedOn: "2026-12-01")
        try l.setDone(true, task: "b", on: "2026-11-30")
        #expect(try l.snapshot().days["2026-11-30"]?.tickedOn == ["a": "2026-12-01"], "a tick with no day, as before the limit, has none")
        clock.tick()
        try l.setDone(false, task: "a", on: "2026-11-30", tickedOn: "2026-12-01")
        #expect(try l.snapshot().days["2026-11-30"]?.tickedOn == [:])

        // A backup carries the days, and a restore keeps them.
        let backup = Backup(days: ["2026-11-29": Day(completed: ["x": true, "y": true], tickedOn: ["x": "2026-11-29"])])
        try l.restore(backup)
        #expect(try l.snapshot().days["2026-11-29"]?.tickedOn == ["x": "2026-11-29"])
    }

    @Test func deletingATaskTakesItsTickOnItsDayAndNoOther() throws {
        let l = ledger()
        try l.save(OneOffTask(id: "c", name: "Carried", carryOver: true), on: "2026-11-01")
        try l.setDone(true, task: "c", on: "2026-11-01")
        try l.setDone(true, task: "c", on: "2026-11-02")
        try l.deleteTask("c")
        let days = try l.snapshot().days
        #expect(days["2026-11-01"] == nil, "nothing is left on the day it was stored on")
        #expect(days["2026-11-02"]?.completed["c"] == true, "a tick on another day stays, as the prototype kept it")
    }

    @Test func aSkipIsSavedOnce() throws {
        let l = ledger()
        try l.skip("r1", on: "d")
        try l.skip("r1", on: "d")
        #expect(try l.snapshot().days["d"]?.removedRecurring == ["r1"])
        #expect(try count(SkipRecord.self) == 1)
    }

    @Test func theHatcheryIsSavedWhole() throws {
        let l = ledger()
        let start = try l.snapshot().game
        let bought = try #require(start.buyingEgg(total: 5, id: "e1"))
        try l.save(bought)
        #expect(try l.snapshot().game == bought)
        #expect(try count(GameRecord.self) == 1)
    }

    // Two devices each started a hatchery before they synced.
    @Test func twoHatcheriesAreMergedAndThenBecomeOne() throws {
        let phone = ModelContext(container)
        phone.insert(GameRecord(Game(baseline: 0, spent: 1, eggs: [Entry(id: "a")]), at: clock.now))
        phone.insert(GameRecord(Game(baseline: 0, spent: 2, creatures: [Entry(id: "b", species: "fox", progress: 1)], activeId: "b"),
                                at: clock.now.addingTimeInterval(5)))
        try phone.save()

        let l = ledger()
        let merged = try l.snapshot().game
        #expect(merged.eggs.map(\.id) == ["a"] && merged.creatures.map(\.id) == ["b"], "both pets are there")
        #expect(merged.spent == 2)

        clock.tick(10)
        try l.save(merged)
        #expect(try count(GameRecord.self) == 1, "and saving folds the copies into one")
        #expect(try l.snapshot().game == merged)
    }

    @Test func whatIsSavedIsThereForTheNextLook() throws {
        try ledger().save(Goal(id: "g", name: "Kept"))
        // A new context on the same store: what a relaunch, or the view's queries, would see.
        let fresh = Ledger(ModelContext(container))
        #expect(try fresh.snapshot().goals.map(\.name) == ["Kept"])
    }

    @Test func everythingCanBeClearedAtOnce() throws {
        let l = ledger()
        try l.save(Goal(id: "g", name: "Home"))
        try l.save(OneOffTask(id: "t", name: "Task"), on: "2026-11-01")
        try l.setDone(true, task: "t", on: "2026-11-01")
        try l.skip("r", on: "2026-11-01")
        try l.save(Game(baseline: 0, spent: 1))
        #expect(try !l.records().isEmpty)
        try l.deleteEverything()
        #expect(try l.records().isEmpty)
    }

    @Test func recordsKeepWhatTheSnapshotLeavesOut() throws {
        let l = ledger()
        try l.save(OneOffTask(id: "t", name: "Task"), on: "2026-11-01")
        try l.setDone(true, task: "t", on: "2026-11-01")
        let r = try l.records()
        #expect(r.tasks.first?.date == "2026-11-01" && r.ticks.first?.at == clock.now, "the day and when the tick was said")
    }

    @Test func aRestoreReplacesWhatTheBackupHoldsAndNothingElse() throws {
        let l = ledger()
        try l.save(Goal(id: "old", name: "Old goal"))
        try l.save(OneOffTask(id: "old-task", name: "Old task"), on: "2026-11-01")
        let pets = try #require(Game(baseline: 0).buyingEgg(total: 3, id: "egg"))
        try l.save(pets)

        let backup = Backup(
            goals: [Goal(id: "g1", name: "Home"), Goal(id: "g2", name: "Work")],
            days: ["2026-11-05": Day(oneOff: [OneOffTask(id: "a", name: "A"), OneOffTask(id: "b", name: "B")],
                                     completed: ["a": true, "b": false], removedRecurring: ["r1"])]
        )
        try l.restore(backup)
        let s = try l.snapshot()
        #expect(s.goals.map(\.id) == ["g1", "g2"], "goals replaced, in the backup's order")
        #expect(s.days.keys.sorted() == ["2026-11-05"], "the old day is gone")
        #expect(s.days["2026-11-05"] == backup.days!["2026-11-05"], "and the new one is whole")
        #expect(s.game == pets, "a backup with no hatchery leaves the pets alone")

        try l.restore(Backup(game: Game(baseline: 5)))
        #expect(try l.snapshot().game.baseline == 5)
        #expect(try l.snapshot().goals.map(\.id) == ["g1", "g2"], "and one with only a hatchery leaves the goals")
        #expect(try count(GameRecord.self) == 1)
    }
}
