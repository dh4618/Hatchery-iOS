import Foundation
import Testing
@testable import HatcheryCore

// Rooms (Scenes in Items.swift): the living room and the rooms bought in the store, four
// hatched pets to a room, and an egg that can hatch only into a room with space. The Android
// app's RoomsTests, line for line.

@Suite struct RoomsTests {
    let tiers = ["cloudlet": "common", "pebble": "common", "ember": "common", "sprig": "common", "puddi": "common"]
    var hatchAt: Int { Game.stageAt(.common, species: "puddi")[1] }

    /// `n` hatched pets in the living room, and an egg one meal from hatching, on show.
    func hatchery(_ n: Int, owned: [String] = []) -> Game {
        Game(
            baseline: 0,
            eggs: [Entry(id: "e-puddi", species: "puddi", progress: hatchAt - 1)],
            creatures: (["cloudlet", "pebble", "ember", "sprig"] as [String]).prefix(n).map { name in
                Entry(id: "c-\(name)", species: name, progress: hatchAt)
            },
            activeId: "e-puddi",
            owned: owned
        )
    }

    @Test func everyoneHasTheLivingRoomAndBuysTheRest() throws {
        let g = hatchery(0)
        #expect(g.scenes.map(\.id) == [Scenes.livingRoom])
        #expect(!g.ownsScene("garden"))
        #expect(g.buyingScene("garden", total: 0) == nil, "not enough stars")
        #expect(g.buyingScene(Scenes.livingRoom, total: 100) == nil, "the living room isn't for sale")
        let bought = try #require(g.buyingScene("garden", total: 100))
        #expect(bought.ownsScene("garden"))
        #expect(bought.spent == Scenes.scene("garden")!.price)
        #expect(bought.buyingScene("garden", total: 100) == nil, "bought once")
    }

    @Test func anEggHatchesOnlyIntoARoomWithSpace() throws {
        let room = hatchery(3)
        #expect(room.hatchesWhenFed())
        // With space in the living room, a meal with no room named hatches it there.
        let there = try #require(room.feeding(total: 100, tiers: tiers))
        #expect(there.homeOf("e-puddi") == Scenes.livingRoom)
        #expect(there.homes.isEmpty)

        // Full, with nowhere else: it can't hatch.
        let full = hatchery(4)
        #expect(full.scenesWithSpace.isEmpty)
        #expect(full.feeding(total: 100, tiers: tiers) == nil)
        #expect(full.feeding(total: 100, tiers: tiers, home: Scenes.livingRoom) == nil)

        // A garden bought, it goes there, or wherever it is sent that has space.
        var garden = full
        garden.owned = ["garden"]
        let sent = try #require(garden.feeding(total: 100, tiers: tiers, home: "garden"))
        #expect(sent.homeOf("e-puddi") == "garden")
        #expect(sent.livingIn("garden").map(\.id) == ["e-puddi"])
        #expect(garden.feeding(total: 100, tiers: tiers, home: "attic") == nil, "not a room you have")

        // A meal that doesn't hatch anything needs no room, even with every room full.
        #expect(!full.hatchesWhenFed("c-cloudlet"))
        #expect(full.feeding(total: 100, id: "c-cloudlet", tiers: tiers) != nil)
    }

    @Test func aPetMovesOnlyToARoomWithSpace() throws {
        let g = hatchery(4, owned: ["garden"])
        #expect(g.moving("c-cloudlet", to: "attic") == nil, "not yours")
        #expect(g.moving("c-cloudlet", to: Scenes.livingRoom) == nil, "already there")
        #expect(g.moving("e-puddi", to: "garden") == nil, "an egg stays in the nest")
        let moved = try #require(g.moving("c-cloudlet", to: "garden"))
        #expect(moved.homeOf("c-cloudlet") == "garden")
        #expect(moved.hasSpace(Scenes.livingRoom))
        // Back home, the save forgets it ever left.
        let back = try #require(moved.moving("c-cloudlet", to: Scenes.livingRoom))
        #expect(back.homes.isEmpty)
    }

    @Test func aPetInARoomYouDontHaveLivesInTheLivingRoom() {
        var g = hatchery(1)
        g.homes = ["c-cloudlet": "attic"]
        #expect(g.homeOf("c-cloudlet") == Scenes.livingRoom)
        #expect(g.homeOf("e-puddi") == Scenes.livingRoom)
    }

    @Test func anOverfullRoomTakesTurnsWithThePetOnShowAlwaysThere() {
        // From before rooms: six in the living room.
        let six = Game(baseline: 0, creatures: (1 ... 6).map { Entry(id: "c-\($0)", species: "cloudlet", progress: hatchAt) }, activeId: "c-5")
        for visit in UInt32(0) ... 5 {
            let out = six.showing(Scenes.livingRoom, visit: visit)
            #expect(out.count == Scenes.capacity)
            #expect(out.contains { $0.id == "c-5" })
        }
        let sets = Set((UInt32(0) ... 9).map { Set(six.showing(Scenes.livingRoom, visit: $0).map(\.id)) })
        #expect(sets.count > 1, "they take turns")
    }

    @Test func homesAreSavedAndMergedPerPet() throws {
        var g = hatchery(2, owned: ["garden"])
        g.homes = ["c-cloudlet": "garden"]
        let data = try JSONEncoder().encode(g)
        #expect(try JSONDecoder().decode(Game.self, from: data) == g)
        let plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(hatchery(2))) as! [String: Any]
        #expect(plain["homes"] == nil, "not written until a pet lives elsewhere")

        // Where a pet lives is a choice: the newest copy that says, pet by pet.
        var older = g
        older.homes = ["c-cloudlet": "garden", "c-pebble": "garden"]
        var newer = g
        newer.homes = ["c-cloudlet": Scenes.livingRoom]
        let merged = Game.merging([SavedGame(older, at: Date(timeIntervalSince1970: 1)), SavedGame(newer, at: Date(timeIntervalSince1970: 5))])
        #expect(merged.homes["c-cloudlet"] == Scenes.livingRoom)
        #expect(merged.homes["c-pebble"] == "garden")
    }

    /// `names` hatched pets, all in the living room, and the first on show.
    func crowded(_ names: [String], owned: [String] = []) -> Game {
        Game(
            baseline: 0,
            creatures: names.map { Entry(id: "c-\($0)", species: $0, progress: hatchAt) },
            activeId: "c-\(names[0])",
            owned: owned
        )
    }

    @Test func theExtraPetsMoveToARoomWithSpace() throws {
        let five = ["cloudlet", "pebble", "ember", "sprig", "puddi"]
        #expect(crowded(five).rehoming() == nil, "nowhere to go")
        #expect(crowded(Array(five.prefix(4)), owned: ["garden"]).rehoming() == nil, "nobody over")

        let (moved, moves) = try #require(crowded(five, owned: ["garden"]).rehoming())
        // The last to arrive goes.
        #expect(moves == [Game.Move(id: "c-puddi", to: "garden")])
        #expect(moved.livingIn(Scenes.livingRoom).count == 4)
        #expect(moved.livingIn("garden").map(\.id) == ["c-puddi"])
        #expect(moved.rehoming() == nil, "settled")
    }

    @Test func thePetOnShowStaysAndTheRoomsFillInTheStoresOrder() throws {
        let names = ["cloudlet", "pebble", "ember", "sprig", "puddi", "inky", "lune", "toast", "wobbly", "lumi"]
        // The last on show: it stays, and the next ones back go.
        var game = crowded(names, owned: ["kitchen", "garden"])
        game.activeId = "c-lumi"
        let (moved, moves) = try #require(game.rehoming())
        #expect(moves.count == 6)
        #expect(moves.map(\.to) == ["garden", "garden", "garden", "garden", "kitchen", "kitchen"])
        #expect(moves.map(\.id) == ["c-wobbly", "c-toast", "c-lune", "c-inky", "c-puddi", "c-sprig"])
        #expect(moved.homeOf("c-lumi") == Scenes.livingRoom)
        #expect(moved.livingIn(Scenes.livingRoom).count == 4)
    }
}
