import Testing
@testable import HatcheryCore

// The walk the web suite takes: two commons, a rare and a legendary, found in that order.
// The tiers here are the test's own, so the shipped ones can change; `from` leaves the store
// just those four, by giving every other store pet an achievement to come from.
@Suite struct RarityTests {
    let tiers = ["dumpling": "common", "pebble": "common", "cloudlet": "rare", "inky": "legendary"]
    let from = ["ember": "streak-5", "moonmoth": "daily-30", "sprig": "streak-10", "puddi": "project",
                "starling": "project", "duo": "project", "wobbly": "project", "cap": "project", "lotl": "project",
                "pip": "project", "toast": "project", "blip": "project", "puff": "project", "lumi": "project",
                "lune": "project", "eggo": "project", "ringo": "project", "mocha": "project", "rasher": "project"]

    func raised(_ g: Game, _ id: String) -> Game {
        var g = g.selecting(id)!
        while let next = g.feeding(total: 1000, id: id, tiers: tiers) { g = next }
        return g
    }

    @Test func everyShippedPetHasATier() {
        for species in Sprites.speciesIds { #expect(Sprites.tiers[species].flatMap(Tier.init(rawValue:)) != nil, "\(species)") }
        #expect(Tier.of("dumpling", tiers: [:]) == .common && Tier.of("dumpling", tiers: ["dumpling": "mythic"]) == .common)
        #expect(Tier.common.sparkles == 1 && Tier.rare.sparkles == 2 && Tier.legendary.sparkles == 3)
    }

    @Test func rarerPetsAreEarned() throws {
        var g = Game(baseline: 0)
        #expect(g.eggPool(tiers: tiers, from: from) == ["dumpling", "pebble"])
        g = try #require(g.buyingEgg(total: 1000, id: "e1", tiers: tiers, from: from))
        g = try #require(g.buyingEgg(total: 1000, id: "e2", tiers: tiers, from: from))
        #expect(g.buyingEgg(total: 1000, id: "e3", tiers: tiers, from: from) == nil, "no new pet for a third")
        #expect(g.eggBlock(tiers: tiers, from: from) == .held)
        g = try #require(g.openingEgg("e1", pick: 0, tiers: tiers, from: from)?.openingEgg("e2", pick: 0, tiers: tiers, from: from))
        #expect(g.eggs.map(\.species) == ["dumpling", "pebble"], "no repeats")
        #expect(g.eggBlock(tiers: tiers, from: from) == .rare(need: 2))
        g = raised(g, "e1")
        #expect(g.eggBlock(tiers: tiers, from: from) == .rare(need: 1))
        g = raised(g, "e2")
        #expect(g.eggPool(tiers: tiers, from: from) == ["cloudlet"])
        g = try #require(g.buyingEgg(total: 1000, id: "e3", tiers: tiers, from: from)?.openingEgg("e3", pick: 99, tiers: tiers, from: from))
        #expect(g.eggBlock(tiers: tiers, from: from) == .legendary)
        g = raised(g, "e3")
        #expect(g.eggPool(tiers: tiers, from: from) == ["inky"])
        g = try #require(g.buyingEgg(total: 1000, id: "e4", tiers: tiers, from: from)?.openingEgg("e4", pick: 7, tiers: tiers, from: from))
        #expect(g.eggBlock(tiers: tiers, from: from) == .all)
        let rows = g.collection(tiers: tiers)
        #expect(rows.first { $0.id == "e4" }?.tier == .legendary)
    }

    @Test func eachPetIsWeightedOnItsOwn() {
        let g = Game(baseline: 0, eggs: [Entry(id: "e")],
                     creatures: [Entry(id: "a", species: "inky", progress: 99), Entry(id: "b", species: "inky", progress: 99)])
        let roll = { (p: Int) in g.openingEgg("e", pick: p, tiers: tiers, from: from)?.eggs[0].species }
        // dumpling 0–5, cloudlet 6–8, pebble 9–14, then round again.
        #expect(roll(0) == "dumpling" && roll(5) == "dumpling" && roll(6) == "cloudlet" && roll(8) == "cloudlet")
        #expect(roll(9) == "pebble" && roll(14) == "pebble" && roll(15) == "dumpling" && roll(-7) == "cloudlet")
    }
}
