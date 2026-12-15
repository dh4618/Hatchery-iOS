// What can be in the room, what each thing costs, and where each thing goes.
//
// The catalogue and nothing else: no art, no views, no save. Adding to the room should be
// a data change — an entry here, an image in the asset catalogue, a name in the strings.
// If a view has to change for a new item, something that belongs here has leaked into it.

public enum Room {
    /// The canvas the room art was drawn on, in base pixels. A whole-number scale turns
    /// them into points, which is what keeps the art crisp.
    public static let baseWidth = 128
    public static let baseHeight = 72
    public static let tileWidth = 32
    public static let floorTopY = 46
    /// How big a creature is, and so the unit the floor is measured in.
    public static let sprite = 24
    /// The two depths pets stand at: the top of the sprite's box. Both
    /// inside the room, walk and hop included.
    public static let backLane = 33
    public static let frontLane = 44

    /// How far a pet's walk sways it sideways, as a percent of its own width.
    public static let walkSwayMin = 8
    public static let walkSwayMax = 16
    /// How far from its spot a pet can be drawn: half itself plus its widest sway.
    static let reach = Double(sprite) / 2 + (Double(sprite * walkSwayMax) / 100).rounded(.up)
}

/// Back to front. One table, because "what is in front of what" is a fact about the room
/// rather than about whichever view draws a piece.
public enum Layer {
    /// A rug, a cushion: flat on the floor, everything walks over it.
    public static let floor = 1
    /// The outside of a thing you can sit in...
    public static let furnitureBack = 2
    /// ...whatever is sitting in it, plus one per egg...
    public static let nested = 3
    /// ...and its near rim, drawn over everything it holds.
    public static let furnitureFront = 7
    /// Pets, plus how far down the room each stands.
    public static let pets = 8

    public static let all = [floor, furnitureBack, nested, furnitureFront, pets]
}

public struct ItemPiece: Hashable, Sendable {
    /// The image's name.
    public var art: String
    public var w: Int
    public var h: Int
    public var y: Int
    public var layer: Int
    /// Drawn only while something sits in the item: an empty nest shows its back half.
    public var overNested = false
}

public struct ItemShadow: Hashable, Sendable {
    public var art: String
    public var w: Int
    public var h: Int
    public var y: Int
}

/// Where an egg sits in a nest: base pixels from the nest's centre and its seat line.
public struct ClutchSpot: Hashable, Sendable {
    public var dx: Int
    public var dy: Int
}

public struct Item: Hashable, Sendable, Identifiable {
    public var id: String
    /// "wallpaper", "nest", "carpet" — or "accessory", which is not a slot: you own any
    /// number of them, each in its own fixed spot.
    public var slot: String
    /// 0 means it is the slot's default and nobody buys it.
    public var price: Int
    /// Where its centre sits, as a share of the room's width — the room is as wide as
    /// the phone, wider than the art was drawn at.
    public var at: Double?
    public var pieces: [ItemPiece] = []
    /// Where a pet stands when it is using the thing.
    public var seatY: Int?
    /// Where eggs sit, for each number of them, back to front.
    public var clutch: [[ClutchSpot]] = []
    /// You cannot stand in it, so pets keep off it.
    public var solid = false
    /// Takes the colour theme: a plain wall has a tile per theme.
    public var themed = false
    public var shadow: ItemShadow?
    /// The room it belongs in, and the only one it shows in.
    public var scene: String = Scenes.livingRoom

    public var isAccessory: Bool { slot == "accessory" }
    /// The widest piece, which is how much floor it covers.
    public var width: Int { pieces.map(\.w).max() ?? 0 }
}

/// A place pets live. The living room has the nest, and its wall and floor come from the
/// wallpaper slot; every other room is bought in the store and has its own fixed scene, a
/// 128-wide wall over a floor, each drawn again for night.
public struct RoomScene: Hashable, Sendable, Identifiable {
    public var id: String
    /// 0 for the living room, which everyone has.
    public var price: Int
    /// The wall and floor pictures' names, without "_night"; nil for the living room.
    public var wall: String?
    public var floor: String?

    public var isLivingRoom: Bool { id == Scenes.livingRoom }
    public func wallArt(night: Bool) -> String? { wall.map { night ? "\($0)_night" : $0 } }
    public func floorArt(night: Bool) -> String? { floor.map { night ? "\($0)_night" : $0 } }
}

public enum Scenes {
    public static let livingRoom = "room"
    /// How many hatched pets a room has space for. Eggs sit in the living room's nest and
    /// take none.
    public static let capacity = 4
    /// The scene art's size, in base pixels: the wall's height is the floor's top.
    public static let wallHeight = 46
    public static let floorHeight = 26

    // TESTING VALUES, like the egg's price: a room should be something you save up for.
    public static let all: [RoomScene] = [
        RoomScene(id: livingRoom, price: 0),
        RoomScene(id: "garden", price: 3, wall: "garden_wall", floor: "garden_floor"),
        RoomScene(id: "attic", price: 3, wall: "attic_wall", floor: "attic_floor"),
        RoomScene(id: "kitchen", price: 3, wall: "kitchen_wall", floor: "kitchen_floor"),
    ]

    public static func scene(_ id: String?) -> RoomScene? { all.first { $0.id == id } }
}

public enum Catalogue {
    public static let slots = ["wallpaper", "nest", "carpet"]

    public static let items: [Item] = [
        Item(id: "wall-plaster", slot: "wallpaper", price: 0, themed: true),
        Item(
            id: "nest-woven", slot: "nest", price: 0, at: 0.25,
            pieces: [
                ItemPiece(art: "nest_back", w: 38, h: 15, y: 51, layer: Layer.furnitureBack),
                ItemPiece(art: "nest_front", w: 38, h: 15, y: 51, layer: Layer.furnitureFront, overNested: true),
            ],
            seatY: 37,
            // The opening in the near rim is 22 base pixels across and an egg is 12, so
            // two just fit and three overlap. Back to front, the order they are drawn in.
            clutch: [
                [ClutchSpot(dx: 0, dy: 0)],
                [ClutchSpot(dx: -6, dy: 1), ClutchSpot(dx: 6, dy: 1)],
                [ClutchSpot(dx: -7, dy: 0), ClutchSpot(dx: 7, dy: 0), ClutchSpot(dx: 0, dy: 3)],
            ],
            solid: true
        ),
        Item(
            id: "carpet-round", slot: "carpet", price: 0, at: 0.70,
            pieces: [ItemPiece(art: "carpet", w: 48, h: 14, y: 55, layer: Layer.floor)],
            seatY: 41,
            shadow: ItemShadow(art: "shadow", w: 14, h: 3, y: 63)
        ),
        // TESTING VALUE, like eggPrice and stageSteps in Game. What furniture should
        // cost is a decision for when there is a catalogue of it.
        Item(
            id: "cushion", slot: "accessory", price: 3, at: 0.52,
            pieces: [ItemPiece(art: "cushion", w: 16, h: 9, y: 46, layer: Layer.floor)]
        ),
        // One for each room you can buy, in its own room only. TESTING VALUES, like the
        // cushion's.
        Item(
            id: "planter-tulips", slot: "accessory", price: 3, at: 0.925,
            pieces: [ItemPiece(art: "planter_tulips", w: 18, h: 16, y: 36, layer: Layer.furnitureBack)],
            scene: "garden"
        ),
        Item(
            id: "rocking-horse", slot: "accessory", price: 3, at: 0.46,
            pieces: [ItemPiece(art: "rocking_horse", w: 20, h: 22, y: 30, layer: Layer.furnitureBack)],
            scene: "attic"
        ),
        Item(
            id: "kitchen-shelf", slot: "accessory", price: 3, at: 0.83,
            pieces: [ItemPiece(art: "kitchen_shelf", w: 24, h: 24, y: 12, layer: Layer.furnitureBack)],
            scene: "kitchen"
        ),
    ]

    public static func item(_ id: String?) -> Item? { items.first { $0.id == id } }
    public static func items(in slot: String) -> [Item] { items.filter { $0.slot == slot } }
    public static func defaultItem(in slot: String) -> Item? { items(in: slot).first { $0.price == 0 } }
    public static let accessories = items(in: "accessory")
    /// What the store has rows for: everything with a price. The egg is not in here.
    public static let forSale = items.filter { $0.price > 0 }
}

// ---- where a pet stands ----
//
// Every hatched pet has the run of the play area — the floor that is not the nest's end of
// the room, the carpet included — spread as far from each other as that floor allows. No pet
// is tied to a piece of furniture, so choosing one moves nobody. Everything takes the room's
// real width in base pixels.
//
// `fixed` below is a spot already taken, which the others spread around. The apps pass none
// now that nobody sits on the carpet; the rule stays as the web prototype has it, which the
// parity cases hold it to.

public enum Placement {
    public enum Lane: String, Hashable, Sendable { case back, front }

    /// The play area, as shares of the room's width: from just past the nest to the far
    /// wall, never so near a wall that a pet's walk takes it through it.
    public static func playArea(nestAt: Double?, nestWidth: Int, roomWidth: Double = Double(Room.baseWidth)) -> (lo: Double, hi: Double) {
        let wall = Room.reach / roomWidth
        let fromNest = nestAt.map { $0 + (Double(nestWidth) / 2 + Double(Room.sprite) / 3) / roomWidth } ?? 0
        return (max(wall, fromNest), 1 - wall)
    }

    /// Who stands where on one visit to the room. Visit 0 is the even layout in id order;
    /// any other shuffles the order and moves each pet up to a quarter of the spacing off its
    /// even place, so every look into the room finds them moved, and no two ever meet.
    ///
    /// `keep`: pets that stay exactly where they were (asleep, they haven't moved), each at
    /// its remembered spot. Each takes the even place nearest it, and the others share out the
    /// places left. Returned in place order, left to right.
    public static func scattered(_ ids: [String], in area: (lo: Double, hi: Double), visit: UInt32,
                                 keep: [String: Double] = [:]) -> [(id: String, x: Double)] {
        let sorted = ids.sorted()
        let xs = spreadOut(sorted.count, in: area)
        let gap = xs.count > 1 ? xs[1] - xs[0] : area.hi - area.lo
        var free = Array(xs.indices)
        var placed: [(slot: Int, id: String, x: Double)] = []
        for id in sorted {
            guard let x = keep[id], let nearest = free.min(by: { abs(xs[$0] - x) < abs(xs[$1] - x) }) else { continue }
            free.removeAll { $0 == nearest }
            placed.append((nearest, id, min(area.hi, max(area.lo, x))))
        }
        let seed = { (id: String) in Seeds.fromId("\(id)#\(visit)") }
        let moving = sorted.filter { keep[$0] == nil }
        let order = visit == 0 ? moving : moving.sorted { (seed($0), $0) < (seed($1), $1) }
        for (k, id) in order.enumerated() {
            let slot = free[k]
            if visit == 0 { placed.append((slot, id, xs[slot])); continue }
            let r = Double(Seeds.at(seed(id), 1) % 1001) / 1000 - 0.5
            placed.append((slot, id, min(area.hi, max(area.lo, xs[slot] + r * gap / 2))))
        }
        return placed.sorted { $0.slot < $1.slot }.map { ($0.id, $0.x) }
    }

    /// Where `count` pets stand in [lo, hi], ascending: as far apart as it allows. With
    /// a spot taken at `fixed`, every split of the others between its two sides is
    /// tried, and the one whose closest pair is furthest apart wins.
    public static func spreadOut(_ count: Int, in area: (lo: Double, hi: Double), around fixed: Double? = nil) -> [Double] {
        let (lo, hi) = area
        if count <= 0 { return [] }
        guard let fixed, fixed >= lo, fixed <= hi else {
            if count == 1 { return [(lo + hi) / 2] }
            return (0..<count).map { lo + (Double($0) * (hi - lo)) / Double(count - 1) }
        }
        var best: (gap: Double, left: Int, right: Int, dl: Double, dr: Double)?
        for left in 0...count {
            let right = count - left
            let dl = left > 0 ? (fixed - lo) / Double(left) : .infinity
            let dr = right > 0 ? (hi - fixed) / Double(right) : .infinity
            let gap = min(dl, dr)
            if best == nil || gap > best!.gap { best = (gap, left, right, dl, dr) }
        }
        let b = best!
        var xs: [Double] = []
        for j in 0..<b.left { xs.append(lo + Double(j) * b.dl) }
        if b.right > 0 { for j in 1...b.right { xs.append(fixed + Double(j) * b.dr) } }
        return xs
    }

    /// Which depth each pet stands at, alternating outward from `fixed` if there is one, nearest
    /// first and starting at the back — so neighbours never share a depth, and where they
    /// overlap one is clearly behind the other.
    public static func lanes(for xs: [Double], around fixed: Double? = nil) -> [Lane] {
        var lane = [Lane](repeating: .back, count: xs.count)
        func alternate(_ side: [Int]) {
            for (k, i) in side.enumerated() { lane[i] = k % 2 == 1 ? .front : .back }
        }
        let ids = Array(xs.indices)
        if let fixed {
            alternate(ids.filter { xs[$0] < fixed }.stableSorted { xs[$0] > xs[$1] })
            alternate(ids.filter { xs[$0] >= fixed }.stableSorted { xs[$0] < xs[$1] })
        } else {
            alternate(ids.stableSorted { xs[$0] < xs[$1] })
        }
        return lane
    }

    /// Where the eggs sit in a nest, for however many there are. Past what the nest was
    /// drawn for, the last arrangement is reused and the extras share its final spot.
    public static func clutchSpots(_ item: Item?, _ n: Int) -> [ClutchSpot] {
        guard let rows = item?.clutch, !rows.isEmpty, n > 0 else { return [] }
        let row = rows[min(n, rows.count) - 1]
        return (0..<n).map { row[min($0, row.count - 1)] }
    }
}

/// How pets get about a room with no nest in it (the garden, the attic, the kitchen): the
/// whole floor is theirs, so each one stands a while, then walks to a new spot anywhere on it,
/// across and front to back, and stands there. Worked out from the clock alone, so every look
/// at the room agrees and nothing needs remembering. The Android app has the same rule.
public enum Roaming {
    /// One leg: stand, then walk to the next spot, in seconds.
    public static let leg = 12.0
    /// The longest walk in a leg; a longer way is walked faster.
    public static let maxWalk = 9.0
    /// Walking pace, in base pixels a second.
    public static let speed = 12.0
    /// How far back and how far forward a pet can stand: the top of its sprite's box.
    public static let back = Room.backLane - 3
    public static let front = Room.frontLane + 1

    /// Where a pet is: `x` is the centre of its sprite as a fraction of the room's width,
    /// `top` the top of its box in base pixels.
    public struct At: Equatable, Sendable {
        public var x: Double
        public var top: Int
    }

    /// The spot a pet walks to at the end of leg `leg`.
    public static func spot(_ id: String, leg: Int64, in area: (lo: Double, hi: Double)) -> At {
        let h = Seeds.fromId("\(id)~\(leg)")
        let x = area.lo + Double(h % 1001) / 1000 * (area.hi - area.lo)
        let top = back + Int((h / 1001) % UInt32(front - back + 1))
        return At(x: x, top: top)
    }

    /// Where it is at `t` seconds, in a room `roomWidth` base pixels wide. It moves a whole
    /// base pixel at a time, like everything else in the room.
    public static func at(_ id: String, t: Double, in area: (lo: Double, hi: Double), roomWidth: Double) -> At {
        // So pets don't all set off together.
        let s = t + Double(Seeds.fromId(id) % 120) / 10
        let n = Int64((s / leg).rounded(.down))
        let into = s - Double(n) * leg
        let a = spot(id, leg: n, in: area)
        let b = spot(id, leg: n + 1, in: area)
        let dx = (b.x - a.x) * roomWidth
        let dy = Double(b.top - a.top)
        let walk = min(maxWalk, (dx * dx + dy * dy).squareRoot() / speed)
        let start = leg - walk
        let f = walk <= 0 || into <= start ? 0 : (into - start) / walk
        let px = (a.x * roomWidth + dx * f + 0.5).rounded(.down)
        return At(x: px / roomWidth, top: Int((Double(a.top) + dy * f + 0.5).rounded(.down)))
    }
}
