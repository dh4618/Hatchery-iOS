import Foundation
import Testing
@testable import HatcheryCore

// Stars — the daily quest, its bonus, and the limit from before it — beyond what the parity
// cases cover: how a tick's day is saved and read back — on the phone, in the account, in a
// backup — and how two devices' hatcheries agree. The rules themselves are held to the web
// app's by ParityTests.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let T = "2026-12-01"

private func day(ticked n: Int, on: DateKey?) -> Day {
    var d = Day()
    for i in 0..<n {
        d.completed["t\(i)"] = true
        if let on { d.tickedOn["t\(i)"] = on }
    }
    return d
}

@Suite("Stars: the daily quest")
struct DailyStarsTests {
    @Test func beforeTheQuestADayEarnedAtMostFive() {
        let g = Game(baseline: 0)
        #expect(Game.dailyStars == 5)
        #expect(DailyStars.counted([T: day(ticked: 3, on: T)], game: g, today: T) == 3)
        #expect(DailyStars.counted([T: day(ticked: 8, on: T)], game: g, today: T) == 5)
        let old = [T: day(ticked: 9, on: nil)]
        #expect(DailyStars.counted(old, game: g, today: T) == 9, "ticks with no day have no limit")
        #expect(DailyStars.counted([T: day(ticked: 3, on: T)], game: Game(baseline: 0, questFrom: T), today: T) == 0,
                "from the quest's first day, ticks count toward the quest instead")
    }

    @Test func untickingAnOldTaskAfterSpendingIsLetOff() {
        let days = [T: day(ticked: 3, on: T)]
        let spentAll = Game(baseline: 0, spent: 3)
        #expect(spentAll.settlingDebt(total: DailyStars.counted(days, game: spentAll, today: T)) == nil)
        let after = [T: day(ticked: 2, on: T)]
        let total = DailyStars.counted(after, game: spentAll, today: T)
        let settled = spentAll.settlingDebt(total: total)!
        #expect(settled.forgiven == 1 && settled.debts.isEmpty && settled.stars(total: total).balance == 0)
        #expect(settled.settlingDebt(total: total) == nil, "settled once")
    }

    @Test func questRewardsArePaidOnceAndKept() throws {
        var g = Game(baseline: 0).startingQuest([:], today: T)!
        #expect(g.questFrom == T)
        var days = [T: day(ticked: 1, on: T)]
        #expect(g.stars(total: 0).balance == 0, "a tick pays nothing of its own")
        #expect(Quest.pending(days, game: g, today: T) == [Quest.Reward(date: T, at: 1, stars: 1)])
        g = try #require(g.claimingReward(days, today: T, date: T, at: 1))
        #expect(g.stars(total: 0).balance == 1 && g.claims == [T: [1]])
        #expect(g.claimingReward(days, today: T, date: T, at: 1) == nil, "once")
        days = [T: day(ticked: 9, on: T)]
        g = try #require(g.claimingReward(days, today: T, date: T, at: 5)?.claimingReward(days, today: T, date: T, at: 3))
        #expect(g.claims == [T: [1, 3, 5]] && g.stars(total: 0).balance == Quest.max)
        #expect(Quest.pending([T: day(ticked: 0, on: T)], game: g, today: T).isEmpty, "unticking takes nothing back")
    }

    @Test func theAllDoneBonusIsTodaysOnly() throws {
        let g = Game(baseline: 0, questFrom: T)
        #expect(g.bonusState(today: T, allDone: false) == .locked)
        let got = try #require(g.claimingBonus(today: T, allDone: true))
        #expect(got.bonus == [T] && got.stars(total: 0).balance == Quest.bonusStars)
        #expect(got.bonusState(today: T, allDone: true) == .claimed && got.claimingBonus(today: T, allDone: true) == nil)
        #expect(got.bonusState(today: "2026-12-02", allDone: true) == .ready, "tomorrow is a new chest")
        #expect(Game(baseline: 0).bonusState(today: T, allDone: true) == .locked, "not before the quest")
    }

    @Test func aGameRoundTripsItsQuestAndWritesNoneWhenThereIsNone() throws {
        let g = Game(baseline: 0, questFrom: T, claims: [T: [1, 3]], bonus: [T])
        #expect(try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g)) == g)
        let clear = String(decoding: try JSONEncoder().encode(Game(baseline: 0)), as: UTF8.self)
        #expect(!clear.contains("questFrom") && !clear.contains("claims") && !clear.contains("bonus"))
        let odd = try JSONDecoder().decode(Game.self, from: Data(
            #"{"questFrom":"soon","claims":{"2026-12-01":[5,1,1,2,"x"],"nonsense":[1],"2026-12-02":[]},"bonus":["2026-12-01","2026-12-01","x",3]}"#.utf8))
        #expect(odd.questFrom == nil && odd.claims == [T: [1, 5]] && odd.bonus == [T])
    }

    // ---- saving the tick's day ----

    @Test func theSnapshotKnowsWhichDayEachTickWasMade() {
        let ticks = [
            Tick(date: "2026-11-30", taskId: "a", done: true, at: t0, on: T),
            Tick(date: "2026-11-30", taskId: "b", done: true, at: t0),
            Tick(date: "2026-11-30", taskId: "c", done: false, at: t0, on: T),
        ]
        let s = Snapshot(goals: [], recurring: [], presets: [], tasks: [], ticks: ticks, skips: [], games: [])
        #expect(s.days["2026-11-30"]!.tickedOn == ["a": T], "a tick from before the limit has no day, and an untick none")
    }

    @Test func aTickDocumentCarriesItsDayOnlyWhenItHasOne() {
        let ticked = Documents.tick(Tick(date: "2026-11-30", taskId: "a", done: true, at: t0, on: T))
        #expect(ticked["on"] as? String == T)
        #expect(Documents.tick(ticked)?.on == T)
        let old = Documents.tick(Tick(date: "2026-11-30", taskId: "a", done: true, at: t0))
        #expect(old["on"] == nil && Documents.tick(old)?.on == nil, "written as it always was")
        let unticked = Documents.tick(Tick(date: "2026-11-30", taskId: "a", done: false, at: t0, on: T))
        #expect(unticked["on"] == nil)
    }

    @Test func aDayRoundTripsWithAndWithoutTickDays() throws {
        let plain = try JSONEncoder().encode(Day(completed: ["a": true]))
        #expect(String(decoding: plain, as: UTF8.self).contains("tickedOn") == false, "a day from before is written as before")
        let withDays = Day(completed: ["a": true], tickedOn: ["a": T])
        #expect(try JSONDecoder().decode(Day.self, from: JSONEncoder().encode(withDays)) == withDays)
        let odd = try JSONDecoder().decode(Day.self, from: Data(#"{"completed":{"a":true},"tickedOn":{"a":5,"b":"","c":"2026-12-01"}}"#.utf8))
        #expect(odd.tickedOn == ["c": T], "read forgivingly")
    }

    @Test func aGameRoundTripsItsDebtsAndWritesNoneWhenThereAreNone() throws {
        let owing = Game(baseline: 0, spent: 4, debts: ["2026-12-02": 2], forgiven: 2)
        #expect(try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(owing)) == owing)
        let clear = String(decoding: try JSONEncoder().encode(Game(baseline: 0)), as: UTF8.self)
        #expect(!clear.contains("debts") && !clear.contains("forgiven"))
        let odd = try JSONDecoder().decode(Game.self, from: Data(#"{"debts":{"2026-12-02":2,"nonsense":3,"2026-12-03":-1},"forgiven":-4}"#.utf8))
        #expect(odd.debts == ["2026-12-02": 2] && odd.forgiven == 0)
    }

    // ---- two devices ----

    @Test func twoDevicesNoticingTheSameUntickOweOnce() {
        let a = Game(baseline: 0, spent: 3, debts: ["2026-12-02": 1], forgiven: 1)
        let b = Game(baseline: 0, spent: 3, debts: ["2026-12-02": 1, "2026-12-05": 2], forgiven: 3)
        let merged = Game.merging([SavedGame(a, at: t0), SavedGame(b, at: t0.addingTimeInterval(5))])
        #expect(merged.debts == ["2026-12-02": 1, "2026-12-05": 2] && merged.forgiven == 3)
    }

    @Test func twoCopiesKeepEveryRewardEitherCollected() {
        let a = Game(baseline: 0, questFrom: "2026-11-30", claims: [T: [1]], bonus: ["2026-11-30"])
        let b = Game(baseline: 0, questFrom: T, claims: [T: [3], "2026-12-02": [1]], bonus: [T])
        let merged = Game.merging([SavedGame(a, at: t0), SavedGame(b, at: t0.addingTimeInterval(5))])
        #expect(merged.questFrom == "2026-11-30")
        #expect(merged.claims == [T: [1, 3], "2026-12-02": [1]] && merged.bonus == ["2026-11-30", T])
    }

    @Test func joiningKeepsBothSidesQuestStars() {
        let account = Game(baseline: 0, spent: 1, questFrom: T, claims: [T: [1, 3]], bonus: [T])
        let phone = Game(baseline: 0, questFrom: "2026-11-30", claims: [T: [1]], bonus: [T])
        let joined = account.combining(phone)
        #expect(joined.claims == [T: [1, 3]] && joined.bonus == [T] && joined.questFrom == "2026-11-30")
        let before = account.stars(total: 0).balance + phone.stars(total: 0).balance
        #expect(joined.stars(total: 0).balance == before, "the same reward on both sides still pays both")
    }

    @Test func joiningAnAccountKeepsWhatBothSidesOwe() {
        let account = Game(baseline: 0, spent: 2, debts: ["2026-12-02": 1], forgiven: 1)
        let phone = Game(baseline: 0, spent: 1, debts: ["2026-12-02": 2, "2026-12-03": 1], forgiven: 3)
        let joined = account.combining(phone)
        #expect(joined.debts == ["2026-12-02": 3, "2026-12-03": 1] && joined.forgiven == 4)
    }

    @Test func aBackupCarriesTheDaysTicksWereMade() throws {
        let backup = try JSONDecoder().decode(Backup.self, from: Data(
            #"{"days":{"2026-11-30":{"oneOff":[],"completed":{"a":true},"removedRecurring":[],"tickedOn":{"a":"2026-12-01"}}}}"#.utf8))
        #expect(backup.days?["2026-11-30"]?.tickedOn == ["a": T])
    }
}

@Suite("The all-done bonus's minimum")
struct BonusMinimumTests {
    @Test func aDayNeedsThreeTasksAllTicked() {
        #expect(Quest.bonusMinimum == 3)
        #expect(!Quest.earnsBonus(tasks: 0, done: 0))
        #expect(!Quest.earnsBonus(tasks: 1, done: 1))
        #expect(!Quest.earnsBonus(tasks: 2, done: 2))
        #expect(Quest.earnsBonus(tasks: 3, done: 3))
        #expect(!Quest.earnsBonus(tasks: 4, done: 3))
        #expect(Quest.earnsBonus(tasks: 6, done: 6))
    }
}
