import Testing
@testable import HatcheryCore

// Pets walking about a room with no nest (Roaming). The Android app has the same cases
// (core/.../RoamingTests.kt).

@Suite("The room: pets walking about a room with no nest")
struct RoamingTests {
    let area = Placement.playArea(nestAt: nil, nestWidth: 0, roomWidth: 160)
    let ids = ["c-cloudlet", "c-ember", "c-moss", "c-inky"]

    @Test func staysOnTheFloorAndInsideTheRoom() {
        for id in ids {
            for step in 0..<2400 {
                let at = Roaming.at(id, t: Double(step) * 0.25, in: area, roomWidth: 160)
                #expect(at.x >= area.lo - 0.5 / 160 && at.x <= area.hi + 0.5 / 160)
                #expect((Roaming.back...Roaming.front).contains(at.top))
            }
        }
    }

    @Test func getsAboutTheWholeFloor() {
        for id in ids {
            let spots = (0..<60).map { Roaming.spot(id, leg: Int64($0), in: area) }
            let xs = spots.map(\.x)
            #expect(xs.min()! < area.lo + 0.2 * (area.hi - area.lo))
            #expect(xs.max()! > area.hi - 0.2 * (area.hi - area.lo))
            #expect(spots.contains { $0.top == Roaming.back } && spots.contains { $0.top == Roaming.front })
        }
    }

    @Test func walksAPixelAtATimeWithNoJumps() {
        for id in ids {
            var last = Roaming.at(id, t: 0, in: area, roomWidth: 160)
            for step in 1..<6000 {
                let at = Roaming.at(id, t: Double(step) * 0.05, in: area, roomWidth: 160)
                // A twentieth of a second at the fastest pace is well under two pixels.
                #expect(abs(at.x - last.x) * 160 <= 2 + 1e-9)
                #expect(abs(at.top - last.top) <= 1)
                #expect(abs(at.x * 160 - (at.x * 160).rounded()) < 1e-9)
                last = at
            }
        }
    }

    @Test func standsAWhileBetweenWalks() {
        var still = 0, moving = 0
        var last = Roaming.at(ids[0], t: 0, in: area, roomWidth: 160)
        for step in 1..<2400 {
            let at = Roaming.at(ids[0], t: Double(step) * 0.5, in: area, roomWidth: 160)
            if at == last { still += 1 } else { moving += 1 }
            last = at
        }
        #expect(still > 0 && moving > 0)
        #expect(still >= (still + moving) / 4)
    }

    /// Pinned, so the iPhone and Android apps put the same pet in the same place: the time,
    /// then where it is across a room 160 wide, and how far back.
    @Test func matchesTheAndroidApp() {
        let pinned: [(t: Double, x: Int, top: Int)] = [(0, 113, 35), (1000, 98, 41), (1003, 100, 41), (1234.5, 134, 34)]
        for p in pinned {
            let at = Roaming.at("c-cloudlet", t: p.t, in: area, roomWidth: 160)
            #expect(Int((at.x * 160).rounded()) == p.x && at.top == p.top)
        }
    }
}
