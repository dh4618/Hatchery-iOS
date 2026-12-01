import Testing
@testable import HatcheryCore

// The walk the web suite takes: two commons, a rare and a legendary, found in that order.
// The shipped art has every pet Common for now, so the tiers here are the test's own.
@Suite struct RarityTests {
    let tiers = ["fox": "common", "frog": "common", "cat": "rare", "inky": "legendary"]

    func raised(_ g: Game, _ id: String) -> Game {
        var g = g.selecting(id)!
        while let next = g.feeding(total: 1000, id: id, tiers: tiers) { g = next }
        return g
    }

    @Test func everyShippedPetHasATier() {
        for species in Sprites.speciesIds { #expect(Sprites.tiers[species].flatMap(Tier.init(rawValue:)) != nil, "\(species)") }
        #expect(Tier.of("fox", tiers: [:]) == .common && Tier.of("fox", tiers: ["fox": "mythic"]) == .common)
        #expect(Tier.common.sparkles == 1 && Tier.rare.sparkles == 2 && Tier.legendary.sparkles == 3)
    }

    @Test func rarerPetsAreEarned() throws {
        var g = Game(baseline: 0)
        #expect(g.eggPool(tiers: tiers) == ["fox", "frog"])
        g = try #require(g.buyingEgg(total: 1000, id: "e1", tiers: tiers))
        g = try #require(g.buyingEgg(total: 1000, id: "e2", tiers: tiers))
        #expect(g.buyingEgg(total: 1000, id: "e3", tiers: tiers) == nil, "no new pet for a third")
        #expect(g.eggBlock(tiers: tiers) == .held)
        g = try #require(g.openingEgg("e1", pick: 0, tiers: tiers)?.openingEgg("e2", pick: 0, tiers: tiers))
        #expect(g.eggs.map(\.species) == ["fox", "frog"], "no repeats")
        #expect(g.eggBlock(tiers: tiers) == .rare(need: 2))
        g = raised(g, "e1")
        #expect(g.eggBlock(tiers: tiers) == .rare(need: 1))
        g = raised(g, "e2")
        #expect(g.eggPool(tiers: tiers) == ["cat"])
        g = try #require(g.buyingEgg(total: 1000, id: "e3", tiers: tiers)?.openingEgg("e3", pick: 99, tiers: tiers))
        #expect(g.eggBlock(tiers: tiers) == .legendary)
        g = raised(g, "e3")
        #expect(g.eggPool(tiers: tiers) == ["inky"])
        g = try #require(g.buyingEgg(total: 1000, id: "e4", tiers: tiers)?.openingEgg("e4", pick: 7, tiers: tiers))
        #expect(g.eggBlock(tiers: tiers) == .all)
        let rows = g.collection(tiers: tiers)
        #expect(rows.first { $0.id == "e4" }?.tier == .legendary)
    }

    @Test func eachPetIsWeightedOnItsOwn() {
        let g = Game(baseline: 0, eggs: [Entry(id: "e")],
                     creatures: [Entry(id: "a", species: "inky", progress: 99), Entry(id: "b", species: "inky", progress: 99)])
        let roll = { (p: Int) in g.openingEgg("e", pick: p, tiers: tiers)?.eggs[0].species }
        // fox 0–5, frog 6–11, cat 12–14, then round again.
        #expect(roll(0) == "fox" && roll(5) == "fox" && roll(6) == "frog" && roll(11) == "frog")
        #expect(roll(12) == "cat" && roll(14) == "cat" && roll(15) == "fox" && roll(-7) == "frog")
    }
}
