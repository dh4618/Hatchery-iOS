// Rarity, as the web app's game.js has it.
//
// Every pet is Common, Rare or Legendary — set beside its drawings, in art/creatures/
// animations.json, and generated into `Sprites.tiers`. A pet with none is Common. Rarer
// pets are earned rather than lucky:
//
//   - an egg only ever holds a pet you don't have yet, so there are no repeats;
//   - Rare pets can only come out of an egg once `Game.rareAfterAdults` pets are adults,
//     and Legendary ones once a Rare (or rarer) one is;
//   - within what is unlocked, each pet is weighted on its own — `Tier.weight` — so commons
//     usually come first, and adding pets to a tier never makes each one more likely;
//   - rarer pets take more meals to grow (`Tier.steps`).
//
// `tiers` is species → tier name, the art's unless a test says otherwise.

public enum Tier: String, CaseIterable, Codable, Hashable, Sendable {
    case common, rare, legendary

    /// How likely each pet of this tier is to come out of an egg, against the others.
    public var weight: Int {
        switch self { case .common: 6; case .rare: 3; case .legendary: 1 }
    }

    /// Meals per stage. TESTING VALUES, like `Game.stageSteps`: one meal a stage for every
    /// tier. The real pacing: common [5, 10, 15], rare [8, 15, 22], legendary [10, 20, 30].
    public var steps: [Int] {
        switch self { case .common: Game.stageSteps; case .rare: [1, 1, 1]; case .legendary: [1, 1, 1] }
    }

    /// Where each stage begins for this tier.
    public var stageAt: [Int] { steps.reduce(into: [0]) { $0.append($0.last! + $1) } }

    /// How many sparkles its badge has: one, two or three.
    public var sparkles: Int { (Tier.allCases.firstIndex(of: self) ?? 0) + 1 }

    /// A species' tier; Common when it has none, or one this version doesn't know.
    public static func of(_ species: String?, tiers: [String: String] = Sprites.tiers) -> Tier {
        guard let species, let name = tiers[species] else { return .common }
        return Tier(rawValue: name) ?? .common
    }
}

/// What can come out of an egg.
public struct Unlocks: Hashable, Sendable {
    public var common: Bool
    public var rare: Bool
    public var legendary: Bool
    /// How many pets are adults.
    public var adults: Int

    public func has(_ tier: Tier) -> Bool {
        switch tier { case .common: common; case .rare: rare; case .legendary: legendary }
    }
}

/// Why no egg can be bought for a new pet, for the store to say what comes next.
public enum EggBlock: Hashable, Sendable {
    /// The eggs you have already hold every pet you can find.
    case held
    /// Rare pets wait on `need` more adults.
    case rare(need: Int)
    /// Legendary pets wait on a Rare adult.
    case legendary
    /// There is nothing left to find.
    case all

    public var reason: String {
        switch self { case .held: "held"; case .rare: "rare"; case .legendary: "legendary"; case .all: "all" }
    }
}

extension Game {
    public static let rareAfterAdults = 2

    private var hadSpecies: Set<String> { Set((eggs + creatures).compactMap(\.species)) }

    /// Common always; Rare once `rareAfterAdults` pets are adults; Legendary once a Rare or
    /// rarer one is. Adults stay adults, so nothing locks again.
    public func unlocks(tiers: [String: String] = Sprites.tiers) -> Unlocks {
        let adults = collection(tiers: tiers).filter { $0.species != nil && $0.stage == .adult }
        return Unlocks(common: true, rare: adults.count >= Game.rareAfterAdults,
                       legendary: adults.contains { $0.tier != .common }, adults: adults.count)
    }

    /// The pets an egg could hold: unlocked, and not one you have, counting opened eggs.
    /// Only the store's pets: one that comes from a hidden achievement (Achievements.swift)
    /// never comes out of an egg you buy, and nor does one archived — found no more, though
    /// one already had stays.
    public static func storePets(from: [String: String] = Sprites.from, archived: [String] = Sprites.archived) -> [String] {
        Sprites.speciesIds.filter { from[$0] == nil && !archived.contains($0) }
    }

    public func eggPool(tiers: [String: String] = Sprites.tiers, from: [String: String] = Sprites.from) -> [String] {
        let had = hadSpecies
        let open = unlocks(tiers: tiers)
        return Game.storePets(from: from).filter { !had.contains($0) && open.has(Tier.of($0, tiers: tiers)) }
    }

    /// How many more eggs there are new pets for: the pool, less the unopened eggs already
    /// waiting for one. An egg is only sold while this is above zero.
    public func eggsWaiting(tiers: [String: String] = Sprites.tiers, from: [String: String] = Sprites.from) -> Int {
        eggPool(tiers: tiers, from: from).count - eggs.filter { $0.species == nil }.count
    }

    /// Nil when an egg can be bought for a new pet; otherwise why not.
    public func eggBlock(tiers: [String: String] = Sprites.tiers, from: [String: String] = Sprites.from) -> EggBlock? {
        if eggsWaiting(tiers: tiers, from: from) > 0 { return nil }
        if !eggPool(tiers: tiers, from: from).isEmpty { return .held }
        let had = hadSpecies
        let missing = Game.storePets(from: from).filter { !had.contains($0) }.map { Tier.of($0, tiers: tiers) }
        let open = unlocks(tiers: tiers)
        if !open.rare && missing.contains(.rare) { return .rare(need: Game.rareAfterAdults - open.adults) }
        if !open.legendary && missing.contains(.legendary) { return .legendary }
        return .all
    }

    /// Which pet a roll opens: from the pool, each weighted by its tier. An egg bought
    /// before rarity — more eggs waiting than new pets — still opens: into any pet you
    /// don't have, or, with nothing new left at all, any pet.
    func rolled(_ pick: Int, tiers: [String: String], from: [String: String]) -> String {
        let had = hadSpecies
        let store = Game.storePets(from: from).isEmpty ? Sprites.speciesIds : Game.storePets(from: from)
        var pool = eggPool(tiers: tiers, from: from)
        if pool.isEmpty { pool = store.filter { !had.contains($0) } }
        if pool.isEmpty { pool = store }
        let weights = pool.map { Tier.of($0, tiers: tiers).weight }
        var r = pick.magnitude % UInt(weights.reduce(0, +))
        var i = 0
        while r >= UInt(weights[i]) { r -= UInt(weights[i]); i += 1 }
        return pool[i]
    }
}
