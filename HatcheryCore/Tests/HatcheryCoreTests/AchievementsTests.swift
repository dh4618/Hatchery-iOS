import Foundation
import Testing
@testable import HatcheryCore

// The walk the web suite takes, with a `from` map of the test's own: the cat comes from a
// 5-day streak. The drawn pets all come from store eggs.
@Suite struct AchievementsTests {
    let from = ["cat": "streak-5", "inky": "daily-30"]
    let T = "2026-12-01"

    func run(_ n: Int, endingDaysAgo end: Int = 0, id: String = "x") -> [DateKey: Day] {
        Dictionary(uniqueKeysWithValues: (0..<n).map { i in (Dates.addDays(T, -(end + i)), Day(completed: [id: true])) })
    }

    @Test func historyCountsAndEachEggComesOnce() throws {
        let facts = Achievements.facts(days: run(12, endingDaysAgo: 40), recurring: [], goals: [], today: T)
        #expect(Achievements.earned(facts) == ["streak-5", "streak-10"], "a best run of 12 long ago earns both")
        var g = Game(baseline: 0)
        #expect(g.giftsWaiting(facts, from: from) == [Achievements.Gift(id: "streak-5", species: "cat")])
        g = try #require(g.acceptingGift("streak-5", eggId: "gift", facts: facts, from: from))
        #expect(g.eggs == [Entry(id: "gift", species: "cat", progress: 0)] && g.gifts == ["streak-5"])
        #expect(g.giftsWaiting(facts, from: from).isEmpty, "never again")
    }

    @Test func aFullShelfLeavesItOnTheDoorstep() {
        let facts = Achievements.facts(days: run(6), recurring: [], goals: [], today: T)
        let full = Game(baseline: 0, eggs: ["a", "b", "c"].map { Entry(id: $0, species: "fox", progress: 0) })
        #expect(full.acceptingGift("streak-5", eggId: "g", facts: facts, from: from) == nil)
        #expect(full.giftsWaiting(facts, from: from).count == 1)
        var room = full
        room.eggs.removeFirst()
        #expect(room.acceptingGift("streak-5", eggId: "g", facts: facts, from: from) != nil)
    }

    @Test func anEveryDayTaskThirtyDaysRunning() {
        let daily = RepeatingTask(id: "d", name: "Walk", days: [0, 1, 2, 3, 4, 5, 6], createdDate: Dates.addDays(T, -60))
        #expect(Achievements.facts(days: run(30, id: "d"), recurring: [daily], goals: [], today: T).daily == 30)
        var weekdays = daily
        weekdays.days = [1, 2, 3, 4, 5]
        #expect(Achievements.facts(days: run(40, id: "d"), recurring: [weekdays], goals: [], today: T).daily == 0)
    }

    @Test func achievementPetsNeverComeFromTheStore() {
        #expect(Game.storePets(from: from) == ["fox", "frog"])
        #expect(Game(baseline: 0).eggPool(tiers: [:], from: from) == ["fox", "frog"])
    }

    @Test func giftsRoundTripAndMerge() throws {
        let g = Game(baseline: 0, gifts: ["streak-5", "from-later"])
        #expect(try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g)) == g)
        let odd = try JSONDecoder().decode(Game.self, from: Data(#"{"gifts":["streak-5","streak-5",3,"","x"]}"#.utf8))
        #expect(odd.gifts == ["streak-5", "x"])
        let a = Game(baseline: 0, gifts: ["streak-5"])
        let b = Game(baseline: 0, gifts: ["project", "streak-5"])
        #expect(a.combining(b).gifts == ["streak-5", "project"])
    }
}
