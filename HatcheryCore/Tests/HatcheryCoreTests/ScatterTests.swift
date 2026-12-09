import Testing
@testable import HatcheryCore

// Pets in new places on each visit to the room (Placement.scattered). The Android app has the
// same cases (core/.../ScatterTests.kt).

@Suite("The room: pets in new places on each visit")
struct ScatterTests {
    let ids = ["c", "a", "d", "b", "e"]
    let area = (lo: 0.3, hi: 0.9)

    @Test func visitZeroIsTheEvenLayoutInIdOrder() {
        let placed = Placement.scattered(ids, in: area, visit: 0)
        #expect(placed.map(\.id) == ["a", "b", "c", "d", "e"])
        #expect(placed.map(\.x) == Placement.spreadOut(5, in: area))
    }

    @Test func anotherVisitMovesThemButKeepsThemApartAndInside() {
        let even = Placement.spreadOut(5, in: area)
        let gap = even[1] - even[0]
        var orders = Set<[String]>()
        for visit: UInt32 in 1 ... 40 {
            let placed = Placement.scattered(ids, in: area, visit: visit)
            #expect(Set(placed.map(\.id)) == Set(ids))
            #expect(placed.allSatisfy { $0.x >= area.lo && $0.x <= area.hi })
            let xs = placed.map(\.x)
            for i in 1 ..< xs.count { #expect(xs[i] - xs[i - 1] >= gap / 2 - 1e-9) }
            orders.insert(placed.map(\.id))
        }
        #expect(orders.count > 10, "a different order most visits")
    }

    @Test func theSameVisitIsTheSamePlaces() {
        let a = Placement.scattered(ids, in: area, visit: 7), b = Placement.scattered(ids, in: area, visit: 7)
        #expect(a.map(\.id) == b.map(\.id) && a.map(\.x) == b.map(\.x))
    }

    @Test func oneAloneWandersAroundTheMiddle() {
        let xs = (1 ... 20).map { Placement.scattered(["a"], in: area, visit: UInt32($0)).first!.x }
        #expect(xs.allSatisfy { abs($0 - 0.6) <= 0.15 + 1e-9 })
        #expect(Set(xs).count > 5)
    }

    @Test func aSleepingPetStaysWhereItWasAndTheOthersMoveAroundIt() {
        let first = Placement.scattered(ids, in: area, visit: 3)
        let b = first.first { $0.id == "b" }!
        let gap = Placement.spreadOut(5, in: area)[1] - Placement.spreadOut(5, in: area)[0]
        var moved = false
        for visit: UInt32 in 4 ... 30 {
            let next = Placement.scattered(ids, in: area, visit: visit, keep: ["b": b.x])
            #expect(next.first { $0.id == "b" }!.x == b.x)
            #expect(Set(next.map(\.id)) == Set(ids))
            let xs = next.map(\.x)
            for i in 1 ..< xs.count { #expect(xs[i] - xs[i - 1] >= gap / 2 - 1e-9) }
            // In the same place in the order too, so it stays in its lane.
            #expect(next.firstIndex { $0.id == "b" } == first.firstIndex { $0.id == "b" })
            if next.map(\.id) != first.map(\.id) { moved = true }
        }
        #expect(moved, "the awake ones still move")
    }
}
