import Foundation
import Testing
@testable import HatcheryCore

// Turning saved records back into what the rules work on — and agreeing, on every
// device, about what two devices saved at once.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }

@Suite("Assembling what was saved")
struct SnapshotTests {
    @Test func listsFollowTheirPositionsAndTiesBreakOnId() {
        let s = Snapshot(
            goals: [Positioned(Goal(id: "b", name: "B"), at: 1), Positioned(Goal(id: "a", name: "A"), at: 1), Positioned(Goal(id: "c", name: "C"), at: 0)],
            recurring: [], presets: [], tasks: [], ticks: [], skips: [], games: [])
        #expect(s.goals.map(\.id) == ["c", "a", "b"], "two devices adding at once still agree on the order")
    }

    @Test func aRepeatedIdIsKeptOnce() {
        let s = Snapshot(goals: [Positioned(Goal(id: "a", name: "first"), at: 0), Positioned(Goal(id: "a", name: "again"), at: 3)],
                         recurring: [], presets: [], tasks: [], ticks: [], skips: [], games: [])
        #expect(s.goals.map(\.name) == ["first"])
    }

    @Test func daysAreBuiltFromTheirTasksTicksAndSkips() {
        let s = Snapshot(
            goals: [], recurring: [], presets: [],
            tasks: [StoredTask(OneOffTask(id: "t2", name: "Second"), on: "2026-11-02", at: 1),
                    StoredTask(OneOffTask(id: "t1", name: "First"), on: "2026-11-02", at: 0),
                    StoredTask(OneOffTask(id: "t3", name: "Elsewhere"), on: "2026-11-03", at: 0)],
            ticks: [Tick(date: "2026-11-02", taskId: "t1", done: true, at: at(0)),
                    Tick(date: "2026-11-05", taskId: "r1", done: true, at: at(0))],
            skips: [Skip(date: "2026-11-04", repeatId: "r1")],
            games: [])
        #expect(s.days["2026-11-02"]?.oneOff.map(\.id) == ["t1", "t2"], "tasks in their order on the day")
        #expect(s.days["2026-11-02"]?.completed == ["t1": true])
        #expect(s.days["2026-11-03"]?.oneOff.map(\.id) == ["t3"])
        #expect(s.days["2026-11-04"]?.removedRecurring == ["r1"], "a day with only a skip exists")
        #expect(s.days["2026-11-05"]?.completed == ["r1": true], "and so does one with only a tick")
        #expect(s.log(today: "2026-11-05").completedTotal == 2)
    }

    @Test func theLatestWordOnATickWins() {
        let ticks = [Tick(date: "d", taskId: "t", done: true, at: at(0)),
                     Tick(date: "d", taskId: "t", done: false, at: at(5)),
                     Tick(date: "d", taskId: "u", done: false, at: at(1)),
                     Tick(date: "d", taskId: "u", done: true, at: at(1))]
        for order in [ticks, ticks.reversed()] {
            let s = Snapshot(goals: [], recurring: [], presets: [], tasks: [], ticks: order, skips: [], games: [])
            #expect(s.days["d"]?.completed["t"] == false, "an untick after a tick is an untick")
            #expect(s.days["d"]?.completed["u"] == true, "at the same instant, done wins")
        }
    }

    @Test func aSkipSavedTwiceIsOneSkip() {
        let s = Snapshot(goals: [], recurring: [], presets: [], tasks: [], ticks: [],
                         skips: [Skip(date: "d", repeatId: "r"), Skip(date: "d", repeatId: "r")], games: [])
        #expect(s.days["d"]?.removedRecurring == ["r"])
    }

    @Test func aTaskSavedTwiceIsShownOnce() {
        let task = OneOffTask(id: "t", name: "x")
        let s = Snapshot(goals: [], recurring: [], presets: [],
                         tasks: [StoredTask(task, on: "d", at: 0), StoredTask(task, on: "d", at: 1)],
                         ticks: [], skips: [], games: [])
        #expect(s.days["d"]?.oneOff.count == 1)
    }

    @Test func nextPositionGoesAfterEverything() {
        #expect(Snapshot.nextPosition(after: []) == 0)
        #expect(Snapshot.nextPosition(after: [0, 4, 2]) == 5)
    }

    @Test func todaysKeyIsTheLocalCalendarDay() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
        // 2026-11-28 20:30 UTC is already the 29th in Auckland.
        let instant = Date(timeIntervalSince1970: 1_795_897_800)
        #expect(Dates.key(for: instant, calendar: cal) == "2026-11-29")
    }
}

@Suite("Two copies of the hatchery")
struct GameMergeTests {
    @Test func nothingSavedIsAFreshHatchery() {
        let g = Game.merging([])
        #expect(g.baseline == 0 && g.eggs.isEmpty && g.creatures.isEmpty && g.spent == 0)
    }

    @Test func oneCopyIsThatCopy() {
        let g = Game(baseline: 2, spent: 3, eggs: [Entry(id: "e1")], activeId: nil)
        #expect(Game.merging([SavedGame(g, at: t0)]) == g)
    }

    // Each phone bought an egg before hearing from the other.
    @Test func nothingEitherDeviceDidIsLost() {
        let phone = Game(baseline: 0, spent: 2, eggs: [Entry(id: "a", species: "fox")],
                         creatures: [Entry(id: "c", species: "cat", progress: 2)], activeId: "a", owned: ["cushion"])
        let pad = Game(baseline: 0, spent: 1, eggs: [Entry(id: "b")],
                       creatures: [Entry(id: "c", species: "cat", progress: 3)], activeId: "c")
        let merged = Game.merging([SavedGame(phone, at: at(10)), SavedGame(pad, at: at(20))])
        #expect(Set(merged.eggs.map(\.id)) == ["a", "b"], "both eggs are kept")
        #expect(merged.creatures.first { $0.id == "c" }?.progress == 3, "a pet keeps the furthest it got")
        #expect(merged.spent == 2, "nothing bought is refunded")
        #expect(merged.owned == ["cushion"], "what either bought is owned")
        #expect(merged.activeId == "c", "the choice on show is the copy saved last")
    }

    @Test func anEggThatHatchedOnOneDeviceIsACreature() {
        let before = Game(baseline: 0, eggs: [Entry(id: "e", species: "frog", progress: 0)], activeId: "e")
        let after = Game(baseline: 0, spent: Game.stageAt[1], creatures: [Entry(id: "e", species: "frog", progress: Game.stageAt[1])], activeId: "e")
        let merged = Game.merging([SavedGame(before, at: at(30)), SavedGame(after, at: at(10))])
        #expect(merged.eggs.isEmpty && merged.creatures.map(\.id) == ["e"])
        #expect(merged.creatures[0].progress == Game.stageAt[1])
    }

    @Test func theEarliestBaselineIsKept() {
        let a = Game(baseline: 4), b = Game(baseline: nil), c = Game(baseline: 7)
        #expect(Game.merging([SavedGame(a, at: at(1)), SavedGame(b, at: at(2)), SavedGame(c, at: at(3))]).baseline == 4)
    }

    @Test func everyDeviceMergesTheSameWayWhateverOrderItFetchesIn() {
        let copies = [
            SavedGame(Game(baseline: 0, spent: 1, eggs: [Entry(id: "x")], activeId: nil, owned: ["cushion"]), at: at(5)),
            SavedGame(Game(baseline: 0, spent: 1, creatures: [Entry(id: "y", species: "fox", progress: 1)], activeId: "y"), at: at(5)),
            SavedGame(Game(baseline: 1, spent: 0, eggs: [Entry(id: "z", species: "cat")]), at: at(1)),
        ]
        let first = Game.merging(copies)
        for order in [copies.reversed(), [copies[1], copies[2], copies[0]], [copies[2], copies[0], copies[1]]] {
            #expect(Game.merging(Array(order)) == first)
        }
    }
}
