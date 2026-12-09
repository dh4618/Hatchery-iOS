// Shadows on the room's floor: a flat pixel oval under each hatched pet and each piece of
// furniture that stands on the floor, so they read as standing in the room rather than
// pasted on it. Three rows, `width - 4`, `width`, `width - 4` base pixels wide, the middle
// one at the thing's feet. A shadow stays on the floor while a pet bobs; under a pet that
// floats it is narrower, fainter and a little lower, so the pet visibly hovers. The Android
// app has the same rules (core/.../Shadows.kt).

public struct FloorShadow: Hashable, Sendable {
    /// Its middle row's width, in base pixels.
    public var width: Int
    /// How far below the feet its middle row is, in base pixels.
    public var drop: Int
    /// How dark, as a share of the theme's shadow colour.
    public var strength: Double

    public init(width: Int, drop: Int, strength: Double) { self.width = width; self.drop = drop; self.strength = strength }

    /// Each row's width, top to bottom.
    public var rows: [Int] { [width - 4, width, width - 4] }
}

public enum Shadows {
    /// Narrower than this and the oval loses its shape.
    public static let minWidth = 12

    /// Under a pet whose drawn pixels are `contentWidth` wide: most of its width, at its feet.
    /// An egg, in the nest, has none of its own.
    public static func pet(contentWidth: Int, floats: Bool) -> FloorShadow {
        floats
            ? FloorShadow(width: max(minWidth, Int((Double(contentWidth) * 0.6).rounded())), drop: 3, strength: 0.7)
            : FloorShadow(width: max(minWidth, Int((Double(contentWidth) * 0.85).rounded())), drop: 0, strength: 1)
    }

    /// Under a piece of furniture that stands on the floor: its width less four, its middle
    /// row on the piece's bottom row. Nil for what lies flat or is not on the floor: a rug,
    /// the wallpaper.
    public static func item(_ item: Item) -> (shadow: FloorShadow, feet: Int)? {
        guard item.slot != "carpet", item.slot != "wallpaper", let bottom = item.pieces.map({ $0.y + $0.h }).max() else { return nil }
        return (FloorShadow(width: item.width - 4, drop: 0, strength: 1), bottom - 1)
    }
}
