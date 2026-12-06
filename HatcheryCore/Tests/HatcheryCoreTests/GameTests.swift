import Foundation
import Testing
@testable import HatcheryCore

// The hatchery's rules, said on purpose. Ported from the web app's test/game.test.mjs,
// which they will outlive: the parity tests check the port gives the same answers, and
// these say what the answers are for.
//
// Boundaries come from Game.stageAt, never from literals: "one below a threshold is still
// the earlier stage" stays true at any pacing, and a tuning change should not fail them.

private let eggAt = Game.stageAt[0]
private let kidAt = Game.stageAt[1]
private let youngAt = Game.stageAt[2]
private let adultAt = Game.stageAt[3]
private let fresh = Game(baseline: 0)

private func day(_ ticks: [String: Bool]) -> Day { Day(completed: ticks) }

@Suite("Stars and stages")
struct StarsAndStages {
    @Test func completedTasksAreCountedByValueNotKey() {
        let log = TaskLog(days: [
            "2026-11-01": day(["a": true, "b": true]),
            "2026-11-02": day(["c": true, "d": false]), // d was ticked then unticked
            "2026-11-03": day([:]),
        ], recurring: [], today: "2026-11-03")
        #expect(log.completedTotal == 3)
        #expect(TaskLog(days: [:], recurring: [], today: "2026-11-03").completedTotal == 0)
    }

    @Test func starsAreEarnedAboveTheBaseline() {
        let g = Game(baseline: 100)
        #expect(g.stars(total: 100).balance == 0, "history before the baseline is worth nothing")
        #expect(g.stars(total: 101).balance == 1, "a task after the baseline is one star")
        var spent = g; spent.spent = 10
        #expect(spent.stars(total: 115).balance == 5, "spending reduces the balance")
        var broke = g; broke.spent = 50
        #expect(broke.stars(total: 101).balance == 0, "the balance never goes negative")
        #expect(Game().stars(total: 999).balance == 0, "with no baseline yet, a fresh account starts at zero")
    }

    @Test func stagesBeginAtTheirThresholds() {
        #expect(Game.stage(0) == .egg)
        #expect(Game.stage(eggAt) == .egg)
        #expect(Game.stage(kidAt - 1) == .egg, "one below the hatch threshold is still an egg")
        #expect(Game.stage(kidAt) == .kid)
        #expect(Game.stage(youngAt - 1) == .kid)
        #expect(Game.stage(youngAt) == .young)
        #expect(Game.stage(adultAt - 1) == .young)
        #expect(Game.stage(adultAt) == .adult)
        #expect(Game.stage(adultAt + 99) == .adult, "and stays an adult beyond it")
        #expect(Game.isFullyGrown(adultAt) && !Game.isFullyGrown(adultAt - 1))
    }

    @Test func eachStepAsksForItsOwnCost() {
        #expect(Game.nextStage(eggAt)?.need == Game.stageSteps[0])
        #expect(Game.nextStage(kidAt)?.need == Game.stageSteps[1])
        #expect(Game.nextStage(youngAt)?.need == Game.stageSteps[2])
        #expect(Game.nextStage(kidAt)?.done == 0, "a step starts at zero done")
        #expect(Game.nextStage(adultAt) == nil, "an adult has no next stage")
        #expect(Game.stageAt == Game.stageSteps.reduce(into: [0]) { $0.append($0.last! + $1) })
    }
}

@Suite("Eggs")
struct Eggs {
    @Test func buyingAndOpening() throws {
        #expect(fresh.buyingEgg(total: Game.eggPrice - 1, id: "e1") == nil, "cannot buy below the price")
        let g = try #require(fresh.buyingEgg(total: Game.eggPrice, id: "e1"))
        #expect(g.eggs.count == 1, "buying works at exactly the price")
        #expect(g.stars(total: Game.eggPrice).balance == 0, "buying spends the stars")
        #expect(g.eggs[0].species == nil, "a bought egg has no species yet")

        let opened = try #require(g.openingEgg("e1", pick: 7))
        #expect(opened.eggs[0].species != nil, "opening reveals a species")
        #expect(g.openingEgg("e1", pick: 7)?.eggs[0].species == opened.eggs[0].species, "the same roll gives the same species")
        #expect(opened.openingEgg("e1", pick: 99) == nil, "an already-open egg cannot be re-rolled")
        #expect(g.openingEgg("nope", pick: 1) == nil, "opening an unknown egg is refused")
    }

    // The cap is on eggs held, opened or not, and hatching is what frees a space.
    @Test func theShelfHoldsMaxEggs() throws {
        let rich = Game.maxEggs * Game.eggPrice + 10
        var g = fresh
        for i in 0..<Game.maxEggs {
            g = try #require(g.buyingEgg(total: rich, id: "e\(i)"), "buying egg \(i + 1)")
            #expect(g.eggsLeft == Game.maxEggs - i - 1)
        }
        #expect(g.buyingEgg(total: rich, id: "over") == nil, "the shelf refuses one too many")
        #expect(g.eggsLeft == 0)
        #expect(g.stars(total: rich).balance == rich - Game.maxEggs * Game.eggPrice, "a refused purchase costs nothing")

        let openedAll = g.eggs.reduce(g) { acc, e in acc.openingEgg(e.id, pick: 3) ?? acc }
        #expect(openedAll.buyingEgg(total: rich, id: "over") == nil, "an opened egg still takes its space")

        var hatching = try #require(openedAll.selecting(openedAll.eggs[0].id))
        for _ in 0..<kidAt { hatching = hatching.feeding(total: rich) ?? hatching }
        #expect(hatching.eggs.count == Game.maxEggs - 1 && hatching.creatures.count == 1, "hatching moves it off the shelf")
        #expect(hatching.buyingEgg(total: rich, id: "next") != nil, "which makes room for another")
        #expect(hatching.eggsLeft == 1, "and a hatched creature is not counted against the cap")
    }
}

@Suite("Raising a pet")
struct Raising {
    private func twoOpened() throws -> Game {
        var g = try #require(fresh.buyingEgg(total: 100, id: "e1")?.buyingEgg(total: 100, id: "e2"))
        g = try #require(g.openingEgg("e1", pick: 0)?.openingEgg("e2", pick: 1))
        return g
    }

    @Test func choosingWhichIsOnShow() throws {
        let g = try twoOpened()
        var unopened = g; unopened.eggs = [Entry(id: "x")]
        #expect(unopened.selecting("x") == nil, "an unopened egg cannot be chosen")
        #expect(g.selecting("nope") == nil, "nor can something you do not own")
        let one = try #require(g.selecting("e1"))
        #expect(one.activeId == "e1")
        // Nothing accrues to the slot, so swapping costs nothing.
        let swapped = try #require(one.selecting("e2"))
        #expect(swapped.activeId == "e2", "choosing another just moves it")
        #expect(swapped.eggs.first { $0.id == "e1" }?.progress == one.eggs.first { $0.id == "e1" }?.progress)
        #expect(swapped.selecting("e2")?.activeId == "e2", "choosing the one on show is allowed")
    }

    @Test func growingIsFedNotEarned() throws {
        let stock = 100
        var g = try #require(fresh.buyingEgg(total: stock, id: "e1")?.openingEgg("e1", pick: 0))
        let species = g.eggs[0].species
        #expect(g.collection[0].progress == 0, "completing tasks does not grow anything")
        #expect(g.feeding(total: stock) == nil, "feeding with nothing on show is refused")

        g = try #require(g.selecting("e1"))
        #expect(g.activeEntry?.progress == 0, "putting it on show does not grow it either")
        var broke = g; broke.spent = stock
        #expect(broke.feeding(total: stock) == nil, "feeding with no stars left is refused")

        let afterOne = try #require(g.feeding(total: stock))
        #expect(afterOne.activeEntry?.progress == 1, "one meal is one step of progress")
        #expect(afterOne.stars(total: stock).balance == g.stars(total: stock).balance - Game.feedCost)
        #expect(afterOne.eggs.count + afterOne.creatures.count == 1, "feeding touches nothing else")

        func eat(_ game: Game, _ n: Int) -> Game { (0..<n).reduce(game) { x, _ in x.feeding(total: stock) ?? x } }
        var fed = eat(g, kidAt - 1)
        #expect(fed.eggs.count == 1 && fed.creatures.isEmpty, "one short of the threshold it is still an egg")
        fed = try #require(fed.feeding(total: stock))
        #expect(fed.creatures.count == 1 && fed.eggs.isEmpty, "the meal that reaches the threshold hatches it")
        #expect(fed.creatures[0].species == species, "it keeps its species")
        #expect(fed.activeId == "e1", "and stays on show")
        #expect(fed.activeEntry?.progress == kidAt, "its progress carries across the hatch")

        fed = eat(fed, youngAt - kidAt)
        #expect(fed.activeEntry.map { Game.stage($0.progress) } == .young)
        fed = eat(fed, adultAt - youngAt)
        #expect(fed.creatures[0].progress == adultAt, "the last meal makes it an adult")
        #expect(fed.activeId == "e1", "a grown creature stays on show")
        #expect(fed.feeding(total: stock, id: "e1") == nil, "and cannot be fed")
        #expect(fed.stars(total: stock).balance == stock - Game.eggPrice - adultAt * Game.feedCost,
                "the whole creature cost its stages in stars")
    }

    @Test func swappingAwayKeepsWhatItAte() throws {
        let stock = 100
        let g = try #require(try twoOpened().selecting("e1")?.feeding(total: stock))
        let find = { (x: Game, id: String) in x.eggs.first { $0.id == id } ?? x.creatures.first { $0.id == id } }
        let away = try #require(g.selecting("e2"))
        #expect(find(away, "e1")?.progress == 1, "progress survives being swapped away from")
        let back = try #require(away.selecting("e1"))
        #expect(back.activeEntry?.progress == 1, "coming back resumes from there")
        let fedBack = try #require(back.feeding(total: stock))
        #expect(fedBack.activeEntry?.progress == 2, "feeding reaches the one on show")
        #expect(find(fedBack, "e2")?.progress == 0, "and not the other one")
    }

    @Test func settlingWithNothingToDoChangesNothing() {
        let g = Game(baseline: 0, creatures: [Entry(id: "c1", species: "fox", progress: kidAt)], activeId: "c1")
        #expect(g.settled() == g)
    }

    // Saves written while growth came from completing tasks: what the old rules had
    // accrued is banked, once.
    @Test func theOneTimeFoldForOldSaves() throws {
        let old = Game(baseline: 0, eggs: [Entry(id: "e1", species: "fox")], activeId: "e1", activeFrom: 10)
        let now = old.migrated(total: 10 + kidAt - 1)
        #expect(now.eggs.first?.progress == kidAt - 1, "what the old rules had accrued is banked")
        #expect(now.activeFrom == nil, "the marker is gone")
        #expect(now.migrated(total: 9999) == now, "running it again does nothing")
        #expect(now.spent == old.spent, "it does not touch stars")

        let ripe = Game(baseline: 0, eggs: [Entry(id: "e1", species: "frog")], activeId: "e1", activeFrom: 0).migrated(total: adultAt)
        #expect(ripe.creatures.count == 1 && ripe.eggs.isEmpty, "a fold that crosses the hatch threshold hatches it")
        #expect(ripe.activeId == "e1")

        let idle = Game(baseline: 0, creatures: [Entry(id: "c1", species: "cat", progress: kidAt)], activeFrom: 0).migrated(total: 500)
        #expect(idle.creatures[0].progress == kidAt, "an old save with nothing on show gains nothing")
        #expect(fresh.migrated(total: 500) == fresh, "a new save passes through untouched")
    }
}

@Suite("The album, the icon and who is in the room")
struct AlbumAndRoom {
    @Test func theAlbumIsImpliedByProgress() {
        #expect(fresh.album.isEmpty)
        #expect(Game(baseline: 0, eggs: [Entry(id: "e1")]).album.isEmpty, "an unopened egg contributes no picture")
        let opened = Game(baseline: 0, eggs: [Entry(id: "e1", species: "fox")]).album
        #expect(opened == [AlbumRow(species: "fox", stages: [.egg])], "an opened egg contributes only its egg")
        let young = Game(baseline: 0, creatures: [Entry(id: "c1", species: "frog", progress: youngAt)])
        #expect(young.album.first?.stages == [.egg, .kid, .young], "a young adult carries every stage it passed")
        #expect(Game(baseline: 0, creatures: [Entry(id: "c1", species: "cat", progress: adultAt)]).album.first?.stages.count == 4)
        let twins = Game(baseline: 0, creatures: [Entry(id: "c1", species: "fox", progress: adultAt), Entry(id: "c2", species: "fox")])
        #expect(twins.album.count == 1 && twins.album[0].stages.count == 4, "two of a species share a row at the furthest reach")
        let mixed = Game(baseline: 0, creatures: [Entry(id: "c1", species: "inky", progress: kidAt), Entry(id: "c2", species: "fox")])
        #expect(mixed.album.map(\.species) == ["inky", "fox"], "sprite-sheet order, not creature order")
        #expect(young.hasPicture("frog", .kid) && !young.hasPicture("frog", .adult) && !young.hasPicture("cat", .egg))
    }

    @Test func pinningAndTheFace() throws {
        let owned = Game(baseline: 0, creatures: [Entry(id: "c1", species: "frog", progress: adultAt)])
        #expect(owned.pinning("cat", .adult) == nil, "you cannot pin a picture you do not own")
        let pinned = try #require(owned.pinning("frog", .kid))
        #expect(pinned.isPinned("frog", .kid) && !pinned.isPinned("frog", .adult))
        #expect(pinned.unpinned().icon == nil)
        #expect(pinned.creatures == owned.creatures, "pinning does not disturb the creatures")

        #expect(fresh.face == nil, "nothing pinned means the generic egg")
        let raising = Game(baseline: 0, creatures: [Entry(id: "c1", species: "fox", progress: kidAt), Entry(id: "c2", species: "cat", progress: adultAt)], activeId: "c1")
        #expect(raising.face == nil, "owning creatures alone does not set the icon")
        let chosen = try #require(raising.pinning("cat", .egg))
        #expect(chosen.face == Icon(species: "cat", stage: .egg), "pinning is the only thing that sets it")
        var grown = chosen; grown.creatures[0].progress = adultAt
        #expect(grown.face == chosen.face, "and it does not drift when the pet grows")
        var bogus = raising; bogus.icon = Icon(species: "inky", stage: .adult)
        #expect(bogus.face == nil, "a pin naming a picture you do not own gives the generic egg")
    }

    @Test func whoLivesInTheRoom() {
        #expect(fresh.residents.isEmpty)
        let g = Game(baseline: 0, eggs: [Entry(id: "e1"), Entry(id: "e2", species: "frog")],
                     creatures: [Entry(id: "c1", species: "fox", progress: adultAt)], activeId: "e2")
        let who = g.residents
        #expect(!who.contains { $0.id == "e1" }, "an unopened egg is not a resident")
        #expect(who.first { $0.id == "e2" }?.walks == false, "an opened egg is, sitting still")
        #expect(who.first { $0.id == "c1" }?.walks == true, "a hatched creature walks")
        #expect(who.first { $0.id == "e2" }?.isActive == true && who.first { $0.id == "c1" }?.isActive == false)
        #expect(g.residents.map(\.seed) == who.map(\.seed), "seeds are stable")
        #expect(Set(who.map(\.seed)).count == who.count, "and differ between pets")
    }

    // The name is the payoff for raising a pet, so it waits until one is fully grown.
    @Test func whatYouCanPutANameTo() throws {
        #expect(Game(baseline: 0, eggs: [Entry(id: "e1")]).knownSpecies.isEmpty)
        #expect(Game(baseline: 0, eggs: [Entry(id: "e1", species: "fox")]).knownSpecies.isEmpty, "an opened egg names nothing")
        let nearly = Game(baseline: 0, eggs: [Entry(id: "e1", species: "fox", progress: kidAt - 1)], activeId: "e1")
        #expect(try #require(nearly.feeding(total: 99)).knownSpecies.isEmpty, "nor does hatching")
        let young = Game(baseline: 0, creatures: [Entry(id: "c1", species: "fox", progress: adultAt - 1)], activeId: "c1")
        #expect(young.knownSpecies.isEmpty, "nor a young adult")
        #expect(try #require(young.feeding(total: 99)).knownSpecies.contains("fox"), "the meal that grows it up names it")
        let both = Game(baseline: 0, eggs: [Entry(id: "e1", species: "frog"), Entry(id: "e2")],
                        creatures: [Entry(id: "c1", species: "fox", progress: adultAt), Entry(id: "c2", species: "cat", progress: adultAt),
                                    Entry(id: "c3", species: "inky", progress: kidAt)])
        #expect(both.knownSpecies == ["fox", "cat"], "exactly the grown ones are named")
        #expect(both.album.contains { $0.species == "frog" }, "the album still lists the unhatched egg")
    }
}

@Suite("The room's catalogue")
struct CatalogueTests {
    // Adding furniture needs no code, so nothing compiles a mistake away: these are what
    // catch a bad entry when the room gets more art.
    @Test func everyEntryIsWellFormed() {
        let items = Catalogue.items
        #expect(Set(items.map(\.id)).count == items.count, "ids are unique")
        #expect(items.allSatisfy { $0.isAccessory || Catalogue.slots.contains($0.slot) })
        #expect(Catalogue.slots.allSatisfy { Catalogue.items(in: $0).filter { $0.price == 0 }.count == 1 }, "one free default per slot")
        #expect(items.allSatisfy { $0.price >= 0 })
        #expect(Catalogue.forSale.allSatisfy { $0.price > 0 } && !Catalogue.forSale.isEmpty)

        let drawn = items.filter { !$0.pieces.isEmpty }
        #expect(drawn.allSatisfy { ($0.at ?? 0) > 0 && ($0.at ?? 1) < 1 }, "everything drawn has a position")
        let pieces = drawn.flatMap(\.pieces)
        #expect(pieces.allSatisfy { $0.w > 0 && $0.h > 0 && !$0.art.isEmpty && Layer.all.contains($0.layer) })
        #expect(pieces.allSatisfy { $0.y + $0.h <= Room.baseHeight }, "nothing hangs off the bottom of the room")
        #expect(pieces.filter { $0.layer == Layer.floor }.allSatisfy { $0.y >= Room.floorTopY })
        #expect(pieces.allSatisfy { $0.layer < Layer.pets }, "furniture is behind the pets")
        #expect(Layer.furnitureBack < Layer.nested && Layer.nested < Layer.furnitureFront, "a nest holds what sits in it")
        #expect(["nest", "carpet"].allSatisfy { Catalogue.defaultItem(in: $0)?.seatY != nil })
    }

    @Test func theNestSeatsEveryClutch() throws {
        let nest = try #require(Catalogue.defaultItem(in: "nest"))
        #expect(nest.clutch.count >= Game.maxEggs, "a clutch of every size up to the shelf")
        #expect(nest.clutch.enumerated().allSatisfy { $0.element.count == $0.offset + 1 })
        #expect(nest.clutch.allSatisfy { Set($0).count == $0.count }, "no two eggs share a spot")
        // An egg is 12 base pixels of drawing, so a spot may sit up to 6 off the nest.
        #expect(nest.clutch.allSatisfy { $0.allSatisfy { abs($0.dx) + 6 <= nest.pieces[0].w / 2 } })
        #expect([0, 1, 2, 3, 4, 7].allSatisfy { Placement.clutchSpots(nest, $0).count == $0 })
        #expect(Placement.clutchSpots(Catalogue.defaultItem(in: "carpet"), 3).isEmpty)
    }

    @Test func nothingOverlapsSolidFurnitureInTheNarrowestRoom() {
        let drawn = Catalogue.items.filter { !$0.pieces.isEmpty }
        let span = { (it: Item) -> (Double, Double) in
            let c = it.at! * Double(Room.baseWidth); let half = Double(it.width) / 2
            return (c - half, c + half)
        }
        var clashes: [String] = []
        for (i, a) in drawn.enumerated() {
            for b in drawn[(i + 1)...] where a.solid || b.solid || (a.isAccessory && b.isAccessory) {
                let (a0, a1) = span(a), (b0, b1) = span(b)
                if a0 < b1 && b0 < a1 { clashes.append("\(a.id)/\(b.id)") }
            }
        }
        #expect(clashes.isEmpty, "\(clashes)")
        #expect(drawn.allSatisfy { span($0).0 >= 0 && span($0).1 <= Double(Room.baseWidth) })
    }

    @Test func owningBuyingAndEquipping() throws {
        let cushion = try #require(Catalogue.item("cushion"))
        let wall = try #require(Catalogue.defaultItem(in: "wallpaper"))
        #expect(fresh.isOwned(wall.id) && !fresh.isOwned(cushion.id) && !fresh.isOwned("no-such-thing"))
        let asItComes = fresh.furnishing
        #expect(Catalogue.slots.allSatisfy { asItComes.slots[$0] == Catalogue.defaultItem(in: $0)?.id }, "an untouched save is fully furnished")
        #expect(asItComes.accessories.isEmpty)

        #expect(fresh.buyingItem(cushion.id, total: cushion.price - 1) == nil, "cannot buy below the price")
        let bought = try #require(fresh.buyingItem(cushion.id, total: cushion.price))
        #expect(bought.stars(total: cushion.price).balance == 0)
        #expect(bought.furnishing.accessories == [cushion.id] && bought.isOwned(cushion.id))
        #expect(bought.buyingItem(cushion.id, total: 999) == nil, "buying the same thing twice is refused")
        #expect(fresh.buyingItem(wall.id, total: 999) == nil, "a free item cannot be bought")
        #expect(fresh.buyingItem("no-such-thing", total: 999) == nil)
        #expect(bought.equipping(cushion.id) == nil, "an accessory cannot be equipped")
        #expect(fresh.equipping(wall.id) == nil, "the default is already in its slot")

        let both = try #require(fresh.buyingItem(cushion.id, total: 99)?.buyingEgg(total: 99, id: "e1"))
        #expect(both.stars(total: 99).balance == 99 - cushion.price - Game.eggPrice, "one pot of stars")
    }

    // A hand-edited save, or art that has left the app: the room still draws.
    @Test func aStrangeSaveStillFurnishesTheRoom() throws {
        let json = #"{"baseline":0,"spent":3,"owned":["cushion","from-a-later-version",7,null],"room":{"wallpaper":"gone","nest":"cushion","carpet":42}}"#
        let g = try JSONDecoder().decode(Game.self, from: Data(json.utf8))
        #expect(g.owned == ["cushion", "from-a-later-version"], "a dead id survives, a non-string does not")
        let room = g.furnishing
        #expect(room.slots["wallpaper"] == "wall-plaster", "something unknown falls back to the default")
        #expect(room.slots["nest"] == "nest-woven", "something from another slot does too, even when owned")
        #expect(room.slots["carpet"] == "carpet-round", "and so does something that is not a string")
        #expect(room.accessories == ["cushion"], "a dead id furnishes nothing")
    }
}

@Suite("Where the pets stand")
struct PlacementTests {
    let nest = Catalogue.defaultItem(in: "nest")!
    var carpetAt: Double { Catalogue.defaultItem(in: "carpet")!.at! }

    private func resident(_ id: String, _ stage: Stage, shown: Bool = false) -> Resident {
        Resident(id: id, species: "dumpling", stage: stage, walks: stage != .egg, isActive: shown, seed: 0)
    }

    @Test func theFirstPetToHatchSitsOnTheCarpet() {
        // In the room by how grown they are; on the carpet by when they hatched.
        let room = [resident("b", .adult), resident("a", .kid), resident("e", .egg)]
        #expect(Placement.onCarpet(room, hatched: ["a", "b"]) == "a")
        #expect(Placement.onCarpet([resident("b", .adult), resident("a", .kid)], hatched: ["a", "b"]) == "a")
        #expect(Placement.onCarpet([resident("e", .egg)], hatched: []) == nil)
        #expect(Placement.onCarpet([], hatched: ["a"]) == nil, "nobody in the room")
    }

    @Test func choosingAPetMovesNobody() {
        let hatched = ["a", "b"]
        let choices = [
            [resident("a", .kid, shown: true), resident("b", .adult), resident("e", .egg)],
            [resident("a", .kid), resident("b", .adult, shown: true), resident("e", .egg)],
            [resident("a", .kid), resident("b", .adult), resident("e", .egg, shown: true)],
        ]
        #expect(choices.allSatisfy { Placement.onCarpet($0, hatched: hatched) == "a" })
    }

    @Test func theCarpetPassesOnOnlyWhenItsPetLeaves() {
        #expect(Placement.onCarpet([resident("b", .adult), resident("c", .kid)], hatched: ["a", "b", "c"]) == "b")
    }

    @Test(arguments: [128.0, 134, 160, 187])
    func thePlayAreaKeepsEveryWalkInsideTheRoom(width: Double) {
        let (lo, hi) = Placement.playArea(nestAt: nest.at, nestWidth: nest.width, roomWidth: width)
        #expect(abs(lo * width - (nest.at! * width + Double(nest.width) / 2 + Double(Room.sprite) / 3)) < 1e-9, "starts just past the nest")
        #expect(lo * width - Room.reach >= 0 && hi * width + Room.reach <= width + 1e-9)
    }

    @Test func oneOtherPetGoesAsFarAsTheFloorAllows() {
        let area = Placement.playArea(nestAt: nest.at, nestWidth: nest.width, roomWidth: 134)
        let one = Placement.spreadOut(1, in: area, around: carpetAt)[0]
        #expect(abs(one - carpetAt) == max(carpetAt - area.lo, area.hi - carpetAt))
        #expect(abs(one - carpetAt) * 134 >= Double(Room.sprite), "the two sprites are wholly apart")
    }

    @Test(arguments: 1...6)
    func nobodyIsNearerAnyoneThanTheyHaveToBe(count: Int) {
        let area = Placement.playArea(nestAt: nest.at, nestWidth: nest.width, roomWidth: 134)
        let xs = Placement.spreadOut(count, in: area, around: carpetAt)
        #expect(xs.count == count && xs == xs.sorted() && xs.allSatisfy { $0 >= area.lo - 1e-9 && $0 <= area.hi + 1e-9 })
        let all = (xs + [carpetAt]).sorted()
        let closest = zip(all.dropFirst(), all).map { $0 - $1 }.min()!
        let best = (0...count).map { left in
            min(left > 0 ? (carpetAt - area.lo) / Double(left) : .infinity,
                count - left > 0 ? (area.hi - carpetAt) / Double(count - left) : .infinity)
        }.max()!
        #expect(abs(closest - best) < 1e-9)
    }

    @Test func neighboursNeverShareADepth() {
        let area = Placement.playArea(nestAt: nest.at, nestWidth: nest.width, roomWidth: 134)
        let xs = Placement.spreadOut(5, in: area, around: carpetAt)
        let byX = zip(xs, Placement.lanes(for: xs, around: carpetAt)).sorted { $0.0 < $1.0 }
        let sameSide = { (a: Double, b: Double) in (a < self.carpetAt) == (b < self.carpetAt) }
        #expect(zip(byX.dropFirst(), byX).allSatisfy { !sameSide($0.0, $1.0) || $0.1 != $1.1 })
        let nextToShow = [byX.last { $0.0 < carpetAt }, byX.first { $0.0 >= carpetAt }].compactMap { $0 }
        #expect(nextToShow.allSatisfy { $0.1 == .back }, "whoever stands next to the one on show stands behind it")
        #expect(Placement.spreadOut(3, in: (0.2, 0.8)) == [0.2, 0.5, 0.8], "with nobody on show, wall to wall")
        #expect(Placement.spreadOut(1, in: (0.2, 0.8)) == [0.5])
        #expect(Placement.spreadOut(0, in: area, around: carpetAt).isEmpty)
    }

    @Test func theLanesAreOnTheFloorAndInsideTheRoom() {
        #expect(Room.backLane + Room.sprite > Room.floorTopY && Room.frontLane + Room.sprite + 1 <= Room.baseHeight && Room.backLane - 2 >= 0)
        let seat = Catalogue.defaultItem(in: "carpet")!.seatY!
        #expect(Room.backLane < seat && Room.frontLane > seat)
    }
}

@Suite("The art, as data")
struct ArtTests {
    // Cheap to check, and easy to get wrong when the art is regenerated from the drawings.
    @Test func everySpriteIsWhole() {
        #expect(Sprites.speciesIds == ["dumpling", "cloudlet", "pebble", "ember", "sprig", "moonmoth", "puddi", "inky", "starling", "duo", "wobbly", "cap", "lotl", "pip", "toast", "blip", "puff", "lumi", "lune", "eggo", "fox", "frog", "cat"])
        #expect(Set(Sprites.creatures.keys) == Set(Sprites.speciesIds), "drawings for every species, and no more")
        for species in Sprites.speciesIds {
            for stage in Stage.allCases {
                let s = Sprites.sprite(species, stage)
                let label = "\(species)/\(stage)"
                let names = stage == .egg ? ["idle", "wobble"] : ["idle", "blink", "pet"]
                #expect(names.allSatisfy { !s.frames($0).isEmpty }, "\(label): every animation the app shows")
                let frames = s.animations.values.flatMap { $0 }
                #expect(s.w == 24 && s.h == 24, "\(label): one canvas")
                #expect(frames.allSatisfy { $0.count == s.h && $0.allSatisfy { $0.count == s.w } }, "\(label): every frame the same shape")
                // No two frames the same — except a blink, which a pet drawn with eyes too small
                // to shut (the newer pets as kids) may draw just like its open face.
                let distinct = s.animations.filter { $0.key != "blink" }.values.flatMap { $0 }
                #expect(Set(distinct.map { $0.joined() }).count == distinct.count, "\(label): no two frames the same")
                let used = Set(frames.joined().joined()).subtracting(["."])
                #expect(used.allSatisfy { ch in Sprites.alphabet.firstIndex(of: ch).map { $0 < s.palette.count } ?? false },
                        "\(label): every palette index resolves")
                #expect(s.palette.allSatisfy { $0.range(of: "^#[0-9A-F]{6}$", options: .regularExpression) != nil }, "\(label): plain hex")
                // Except a pet the art says floats (Cloudlet, Puff…), drawn a pixel or so up on purpose.
                #expect(Sprites.floating.contains(species) || s.rows.last!.contains { $0 != "." }, "\(label): stands on the last row")
                let head = Sprites.headAnchor(s)
                #expect(s.rows[head.y].contains { $0 != "." } && s.rows[..<head.y].allSatisfy { $0.allSatisfy { $0 == "." } },
                        "\(label): the heart is on the top row it draws")
            }
        }
        #expect(Sprites.sprite("nope", .adult) == Sprites.mysteryEgg, "an unknown species is the mystery egg")
        #expect(!Sprites.star.hasAltFrame)
    }

    // The sixteen pairs that were measured by hand before the anchor was derived.
    @Test func theHeadAnchorReproducesTheHandMeasuredTable() {
        let was: [String: [Stage: (y: Int, x: Int)]] = [
            "fox": [.egg: (8, 12), .kid: (8, 11), .young: (3, 11), .adult: (1, 11)],
            "frog": [.egg: (8, 12), .kid: (13, 11), .young: (11, 11), .adult: (3, 12)],
            "cat": [.egg: (8, 12), .kid: (6, 11), .young: (4, 11), .adult: (0, 12)],
            "inky": [.egg: (8, 12), .kid: (11, 12), .young: (8, 12), .adult: (5, 12)],
        ]
        for (species, stages) in was {
            for (stage, pair) in stages {
                let a = Sprites.headAnchor(Sprites.sprite(species, stage))
                #expect(a.x == pair.x && a.y == pair.y, "\(species)/\(stage)")
            }
        }
    }
}
