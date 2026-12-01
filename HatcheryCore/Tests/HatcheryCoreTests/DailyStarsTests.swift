import Foundation
import Testing
@testable import HatcheryCore

// The daily limit, beyond what the parity cases cover: how a tick's day is saved and read
// back — on the phone, in the account, in a backup — and how two devices' hatcheries agree
// about what is owed. The rules themselves are held to the web app's by ParityTests.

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

@Suite("The daily star limit")
struct DailyStarsTests {
    @Test func aDayEarnsAtMostFive() {
        let g = Game(baseline: 0)
        #expect(Game.dailyStars == 5)
        #expect(DailyStars.counted([T: day(ticked: 3, on: T)], game: g, today: T) == 3)
        #expect(DailyStars.counted([T: day(ticked: 8, on: T)], game: g, today: T) == 5)
        let today = DailyStars.today([T: day(ticked: 8, on: T)], game: g, today: T)
        #expect(today.ticked == 8 && today.earned == 5 && today.isFull && !today.earnsMore)
    }

    @Test func starsCountTowardTheDayOfTheTickNotTheTask() {
        let g = Game(baseline: 0)
        let catchingUp = ["2026-11-24": day(ticked: 4, on: T), "2026-11-25": day(ticked: 4, on: T)]
        #expect(DailyStars.counted(catchingUp, game: g, today: T) == 5)
        let onTheDay = ["2026-11-24": day(ticked: 4, on: "2026-11-24"), "2026-11-25": day(ticked: 4, on: "2026-11-25")]
        #expect(DailyStars.counted(onTheDay, game: g, today: T) == 8)
    }

    @Test func ticksFromBeforeTheLimitKeepEveryStar() {
        let old = [T: day(ticked: 9, on: nil)]
        #expect(DailyStars.counted(old, game: Game(baseline: 0), today: T) == 9)
        #expect(DailyStars.today(old, game: Game(baseline: 0), today: T).ticked == 0)
    }

    @Test func untickingWithNoStarsLeftOwesTomorrow() {
        let spentAll = Game(baseline: 0, spent: 3)
        var days = [T: day(ticked: 3, on: T)]
        #expect(spentAll.settlingDebt(total: DailyStars.counted(days, game: spentAll, today: T), today: T) == nil)
        days[T]!.completed["t0"] = false
        days[T]!.tickedOn["t0"] = nil
        let total = DailyStars.counted(days, game: spentAll, today: T)
        let settled = spentAll.settlingDebt(total: total, today: T)!
        #expect(settled.debts == ["2026-12-02": 1] && settled.forgiven == 1)
        #expect(settled.stars(total: total).balance == 0)
        #expect(settled.settlingDebt(total: total, today: T) == nil, "settled once")
        #expect(settled.dailyLimit(on: T) == 5 && settled.dailyLimit(on: "2026-12-02") == 4 && settled.dailyLimit(on: "2026-12-03") == 5)
    }

    @Test func moreThanADaysWorthCarriesOn() {
        let g = Game(baseline: 0, debts: ["2026-12-02": 7], forgiven: 7)
        #expect(g.dailyLimit(on: "2026-12-02") == 0 && g.dailyLimit(on: "2026-12-03") == 3 && g.dailyLimit(on: "2026-12-04") == 5)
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
