import Foundation
import Testing
@testable import HatcheryCore

// The walk the web suite takes, with a `from` map of the test's own — the same as the shipped
// one today: Ember from a 5-day streak, Moonmoth from 30 days running of an every-day task.
@Suite struct AchievementsTests {
    let from = ["ember": "streak-5", "pebble": "project", "moonmoth": "daily-30"]
    let T = "2026-12-01"

    func run(_ n: Int, endingDaysAgo end: Int = 0, id: String = "x") -> [DateKey: Day] {
        Dictionary(uniqueKeysWithValues: (0..<n).map { i in (Dates.addDays(T, -(end + i)), Day(completed: [id: true])) })
    }

    @Test func historyCountsAndEachEggComesOnce() throws {
        let facts = Achievements.facts(days: run(12, endingDaysAgo: 40), recurring: [], goals: [], today: T)
        #expect(Achievements.earned(facts) == ["streak-5", "streak-10"], "a best run of 12 long ago earns both")
        var g = Game(baseline: 0)
        #expect(g.giftsWaiting(facts, from: from) == [Achievements.Gift(id: "streak-5", species: "ember")])
        g = try #require(g.acceptingGift("streak-5", eggId: "gift", facts: facts, from: from))
        #expect(g.eggs == [Entry(id: "gift", species: "ember", progress: 0)] && g.gifts == ["streak-5"])
        #expect(g.giftsWaiting(facts, from: from).isEmpty, "never again")
    }

    @Test func aFullShelfLeavesItOnTheDoorstep() {
        let facts = Achievements.facts(days: run(6), recurring: [], goals: [], today: T)
        let full = Game(baseline: 0, eggs: ["a", "b", "c"].map { Entry(id: $0, species: "dumpling", progress: 0) })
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
        let store = ["dumpling", "cloudlet", "sprig", "puddi", "inky", "starling", "duo", "wobbly", "cap", "lotl", "pip", "toast", "blip", "puff", "lumi", "lune", "eggo", "ringo", "mocha", "rasher"]
        #expect(Game.storePets(from: from) == store)
        #expect(Game(baseline: 0).eggPool(tiers: [:], from: from) == store)
    }

    // Fox, Frog and Tabby Cat are archived: none is found any more, but one you have stays.
    @Test func archivedPetsAreFoundNoMore() throws {
        #expect(Sprites.archived == ["fox", "frog", "cat"])
        #expect(Sprites.archived.allSatisfy { Sprites.from[$0] == nil }, "an archived pet comes from no achievement")
        #expect(Sprites.archived.allSatisfy { s in Stage.allCases.allSatisfy { Sprites.creatures[s]?[$0] != nil } }, "still drawn")
        #expect(Game.storePets().allSatisfy { !Sprites.archived.contains($0) })
        #expect(Game.storePets(from: [:], archived: []) == Sprites.speciesIds)
        let shelf = Game(baseline: 0, eggs: [Entry(id: "e")])
        for pick in 0..<40 {
            let species = try #require(shelf.openingEgg("e", pick: pick)?.eggs[0].species)
            #expect(!Sprites.archived.contains(species), "roll \(pick)")
        }
        let every = Game(baseline: 0, eggs: [Entry(id: "z")],
                         creatures: Game.storePets().enumerated().map { Entry(id: "c\($0.offset)", species: $0.element) })
        #expect(!Sprites.archived.contains(try #require(every.openingEgg("z", pick: 7)?.eggs[0].species)), "nor with nothing new left")
        #expect(Game(baseline: 0, creatures: every.creatures).eggBlock() == .all, "and none of them is needed to have found every pet")
        #expect(Game(baseline: 0).undiscovered().allSatisfy { !Sprites.archived.contains($0.species) }, "not greyed out")
        let kept = Game(baseline: 0, creatures: [Entry(id: "f", species: "fox")], activeId: "f")
        #expect(kept.collection(tiers: Sprites.tiers).contains { $0.species == "fox" } && kept.album.contains { $0.species == "fox" })
        #expect(kept.feeding(total: 1000, id: "f")?.creatures[0].progress == 1, "and grows")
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

    @Test func theFirstTaskBringsABlindBoxToANewHatcheryOnly() throws {
        let one = [T: Day(oneOff: [OneOffTask(id: "a", name: "Buy milk")])]
        let none = Achievements.facts(days: [:], recurring: [], goals: [], today: T)
        let some = Achievements.facts(days: one, recurring: [], goals: [], today: T)
        #expect(none.tasks == 0 && some.tasks == 1)
        #expect(Achievements.facts(days: [:], recurring: [], goals: [], today: T, undated: 1).tasks == 1, "a task in Someday counts")
        let fresh = Game(baseline: 0)
        #expect(fresh.giftsWaiting(none, from: from).isEmpty, "nothing before the first task")
        #expect(fresh.giftsWaiting(some, from: from) == [Achievements.Gift(id: Game.starterGift, species: nil)])
        let given = try #require(fresh.acceptingGift(Game.starterGift, eggId: "e1", facts: some, from: from))
        #expect(given.eggs == [Entry(id: "e1")], "still in its box")
        #expect(given.starterEgg == Entry(id: "e1"))
        #expect(given.activeId == nil)
        #expect(given.giftsWaiting(some, from: from).isEmpty, "given once")
        // A hatchery that already has a pet, or an egg, never gets it.
        #expect(Game(baseline: 0, creatures: [Entry(id: "c", species: "puddi", progress: 3)]).giftsWaiting(some, from: from).isEmpty)
        #expect(Game(baseline: 0, eggs: [Entry(id: "e")]).giftsWaiting(some, from: from).isEmpty)
    }

    @Test func theFirstBoxAlwaysHoldsACommonEggOneStarFromHatching() throws {
        let shut = Game(baseline: 0, eggs: [Entry(id: "e1")], gifts: [Game.starterGift])
        var found = Set<String>()
        for pick in 0..<500 {
            let g = try #require(shut.openingEgg("e1", pick: pick)?.selecting("e1"))
            let egg = try #require(g.starterEgg)
            #expect(Tier.of(egg.species) == .common)
            #expect(Game.stage(egg.progress, tier: .common, species: egg.species) == .egg)
            #expect(g.hatchesWhenFed(), "it hatches on its first star")
            let fed = try #require(g.feeding(total: 1))
            #expect(fed.starterEgg == nil, "the signpost goes once it hatches")
            found.insert(egg.species ?? "")
        }
        #expect(found.count > 3, "any of the Common pets")
    }

    @Test func theStarterHatchesOnOneStarWhateverItsTier() throws {
        for tier in Tier.allCases {
            let at = tier.stageAt
            #expect(Game.stageAt(tier, species: Game.starter) == [0, 1] + at.dropFirst(2).map { $0 - tier.steps[0] + 1 })
            #expect(Game.stageAt(tier, species: "puddi") == at, "every other pet keeps its tier's pacing")
        }
        #expect(Game.stage(0, tier: .common, species: Game.starter) == .egg)
        #expect(Game.stage(1, tier: .common, species: Game.starter) == .kid)
        let g = Game(baseline: 0, eggs: [Entry(id: "e1", species: Game.starter)], activeId: "e1", gifts: [Game.starterGift])
        let fed = try #require(g.feeding(total: 1))
        #expect(fed.eggs.isEmpty && fed.creatures == [Entry(id: "e1", species: Game.starter, progress: 1)])
        #expect(fed.starterEgg == nil, "the signpost goes once it hatches")
    }
}
