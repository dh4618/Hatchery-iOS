import Testing
@testable import HatcheryCore

// Shadows on the room's floor (Shadows.swift). The Android app has the same cases
// (core/.../ShadowsTests.kt).

@Suite("The room: shadows on the floor")
struct ShadowsTests {
    @Test func aPetsShadowIsMostOfItsWidthAtItsFeet() {
        #expect(Shadows.pet(contentWidth: 20, floats: false) == FloorShadow(width: 17, drop: 0, strength: 1))
        #expect(Shadows.pet(contentWidth: 20, floats: false).rows == [13, 17, 13])
    }

    @Test func aFloatersIsNarrowerFainterAndLower() {
        let s = Shadows.pet(contentWidth: 22, floats: true)
        #expect(s.width == 13 && s.drop == 3 && s.strength < 1)
    }

    @Test func aSmallPetStillGetsAnOval() {
        #expect(Shadows.pet(contentWidth: 8, floats: false).width == Shadows.minWidth)
        #expect(Shadows.pet(contentWidth: 8, floats: true).width == Shadows.minWidth)
    }

    @Test func furnitureOnTheFloorHasOneAndTheRugDoesNot() throws {
        let nest = try #require(Catalogue.item("nest-woven"))
        let (shadow, feet) = try #require(Shadows.item(nest))
        #expect(shadow.width == nest.width - 4 && feet == 51 + 15 - 1)
        #expect(Shadows.item(try #require(Catalogue.item("cushion"))) != nil)
        #expect(Shadows.item(try #require(Catalogue.item("carpet-round"))) == nil)
        #expect(Shadows.item(try #require(Catalogue.item("wall-plaster"))) == nil)
    }
}
