// The hatchery's rules. No views, no storage, no randomness it doesn't own.
//
// The game reads the task log and never writes to it. Completing a task is the only thing
// that earns anything, and nothing here can tick a task on your behalf.
//
// Each action returns the new game, or nil when it is not allowed — and the button is off
// for exactly the reasons it refuses.

public enum Stage: String, CaseIterable, Codable, Hashable, Sendable {
    case egg, kid, young, adult
}

/// An egg or a creature: the same thing at different stages. `species` is nil until the
/// egg is opened.
public struct Entry: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var species: String?
    public var progress: Int

    public init(id: String, species: String? = nil, progress: Int = 0) {
        self.id = id; self.species = species; self.progress = progress
    }

    enum CodingKeys: String, CodingKey { case id, species, progress }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.string(.id) ?? ""
        species = c.nonEmptyString(.species)
        progress = c.int(.progress) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(species, forKey: .species)
        try c.encode(progress, forKey: .progress)
    }
}

/// The picture pinned as the app's icon.
public struct Icon: Codable, Hashable, Sendable {
    public var species: String
    public var stage: Stage

    public init(species: String, stage: Stage) { self.species = species; self.stage = stage }
}

public struct NextStage: Hashable, Sendable {
    public var into: Stage
    public var from: Int
    public var to: Int
    /// How far through this step, and how long the step is.
    public var done: Int
    public var need: Int
}

/// What furnishes the room: the item in each slot, and every accessory owned.
public struct Furnishing: Hashable, Sendable {
    public var slots: [String: String]
    /// In catalogue order, not the order bought, so depth does not reshuffle.
    public var accessories: [String]
}

/// One row of the collection: what you own, with its stage worked out.
public struct Owned: Hashable, Sendable, Identifiable {
    public var id: String
    public var species: String?
    public var progress: Int
    public var isCreature: Bool
    public var stage: Stage
    /// Nil for an unopened egg: nobody knows yet.
    public var tier: Tier? = nil
}

/// One species in the album, with every stage you have collected a picture of.
public struct AlbumRow: Hashable, Sendable {
    public var species: String
    public var stages: [Stage]
    public var tier: Tier = .common
}

/// Someone in the room. Opened eggs sit in the nest; hatched creatures walk.
public struct Resident: Hashable, Sendable, Identifiable {
    public var id: String
    public var species: String
    public var stage: Stage
    public var walks: Bool
    public var isActive: Bool
    /// From the id, so a resident keeps its spot and its gait between redraws.
    public var seed: UInt32
}

public struct Game: Codable, Hashable, Sendable {
    // TESTING VALUE. The real price is 10 stars, so the first egg is something you work
    // towards. Turned down so the whole loop can be walked in a handful of taps.
    public static let eggPrice = 1
    /// How many eggs you can hold at once, opened or not. Hatching frees a space.
    public static let maxEggs = 3
    // TESTING VALUE. The real pacing is [5, 10, 15]: to hatch, to young adult, to adult.
    public static let stageSteps = [1, 1, 1]
    /// Where each stage begins: a running total of the steps, never written out twice.
    public static let stageAt = stageSteps.reduce(into: [0]) { $0.append($0.last! + $1) }
    /// What one meal costs. A star buys a step of growth.
    public static let feedCost = 1
    /// The first pet of every new hatchery, from before its egg came in a blind box: still
    /// hatches on a single star whatever its tier's pacing.
    public static let starter = "dumpling"
    /// The starter egg, as written down in `gifts` so it is given only once: every new
    /// hatchery's first blind box, for the first task added (Achievements.swift). Rare pets
    /// being locked until others are adults, it always holds a Common one; and it hatches on a
    /// single star (`openingEgg`), so the first thing a new account learns, a box, an egg and a
    /// task's star hatching it, happens at once.
    public static let starterGift = "starter"

    /// The completed-task count when the hatchery first ran. Stars are earned above it,
    /// which is how "start from zero now" works with no backfill.
    public var baseline: Int?
    public var spent: Int
    public var eggs: [Entry]
    public var creatures: [Entry]
    /// The one on show, and the one food goes to.
    public var activeId: String?
    public var icon: Icon?
    /// Bought items. Free ones are everyone's and never listed.
    public var owned: [String]
    /// The item in each slot, when it is not the default.
    public var room: [String: String]
    /// Only in saves written while growth still came from completing tasks; its presence
    /// is how `migrated` tells an old save from a new one.
    public var activeFrom: Int?
    /// The daily limit's ledger (DailyStars.swift): stars owed, by the day they start being
    /// taken off the limit, and how many stars those debts stood in for. Written only once
    /// there is something in them, so a save that never owed a star is written as before.
    public var debts: [DateKey: Int]
    public var forgiven: Int
    /// The daily quest (Quest.swift): the day it began for this save, the rewards collected
    /// by day (milestones, in order), and the days whose all-done bonus was collected. Each
    /// written only once there is something in it.
    public var questFrom: DateKey?
    public var claims: [DateKey: [Int]]
    public var bonus: [DateKey]
    /// The hidden achievements whose egg has arrived (Achievements.swift). Any string is kept:
    /// an achievement from a later version is still one already paid.
    public var gifts: [String]
    /// The day this account's achievable goals became missions (Missions.swift): set by the
    /// one-off conversion, so it runs once per account, whichever phone gets there first.
    public var missionsFrom: DateKey?
    /// The mission chests collected (Missions.swift): what each mission's paid, by its id.
    /// Kept as paid, so deleting a mission's tasks afterwards doesn't change it.
    public var missionChests: [String: Int]
    /// Which room each hatched pet lives in, by its id (Scenes in Items.swift). A pet not
    /// listed lives in the living room. Written only once a pet lives elsewhere.
    public var homes: [String: String]

    public init(baseline: Int? = nil, spent: Int = 0, eggs: [Entry] = [], creatures: [Entry] = [],
                activeId: String? = nil, icon: Icon? = nil, owned: [String] = [], room: [String: String] = [:],
                activeFrom: Int? = nil, debts: [DateKey: Int] = [:], forgiven: Int = 0,
                questFrom: DateKey? = nil, claims: [DateKey: [Int]] = [:], bonus: [DateKey] = [], gifts: [String] = [],
                missionsFrom: DateKey? = nil, missionChests: [String: Int] = [:], homes: [String: String] = [:]) {
        self.baseline = baseline; self.spent = spent; self.eggs = eggs; self.creatures = creatures
        self.activeId = activeId; self.icon = icon; self.owned = owned; self.room = room
        self.activeFrom = activeFrom; self.debts = debts; self.forgiven = forgiven
        self.questFrom = questFrom; self.claims = claims; self.bonus = bonus; self.gifts = gifts
        self.missionsFrom = missionsFrom; self.missionChests = missionChests; self.homes = homes
    }

    enum CodingKeys: String, CodingKey {
        case baseline, spent, eggs, creatures, activeId, icon, owned, room, activeFrom, debts, forgiven
        case questFrom, claims, bonus, gifts, missionsFrom, missionChests, homes
    }

    /// Reading a save is normalising it: a field of the wrong shape takes its default, an
    /// id in `owned` that is not in the catalogue is kept (art can leave a release and
    /// come back), and a slot naming something that is not a string is dropped.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseline = c.int(.baseline)
        spent = c.int(.spent) ?? 0
        eggs = c.lossy([Entry].self, .eggs) ?? []
        creatures = c.lossy([Entry].self, .creatures) ?? []
        activeId = c.nonEmptyString(.activeId)
        icon = (try? c.decodeIfPresent(Icon.self, forKey: .icon)) ?? nil
        owned = c.lossy([String].self, .owned) ?? []
        if let raw = (try? c.decodeIfPresent([String: Lossy<String>].self, forKey: .room)) ?? nil {
            room = raw.compactMapValues(\.value)
        } else {
            room = [:]
        }
        activeFrom = c.int(.activeFrom)
        let owed = (try? c.decodeIfPresent([String: Lossy<Int>].self, forKey: .debts)) ?? nil
        debts = (owed ?? [:]).compactMapValues { $0.value.flatMap { $0 > 0 ? $0 : nil } }
            .filter { Game.isDateKey($0.key) }
        forgiven = max(0, c.int(.forgiven) ?? 0)
        questFrom = c.nonEmptyString(.questFrom).flatMap { Game.isDateKey($0) ? $0 : nil }
        let rawClaims = (try? c.decodeIfPresent([String: Lossy<[Lossy<Int>]>].self, forKey: .claims)) ?? nil
        claims = (rawClaims ?? [:]).reduce(into: [:]) { out, entry in
            let ats = (entry.value.value ?? []).compactMap(\.value)
            let kept = Quest.milestones.map(\.at).filter { ats.contains($0) }
            if Game.isDateKey(entry.key) && !kept.isEmpty { out[entry.key] = kept }
        }
        let rawBonus = c.lossy([String].self, .bonus) ?? []
        bonus = Array(Set(rawBonus.filter(Game.isDateKey))).sorted()
        var seen = Set<String>()
        gifts = (c.lossy([String].self, .gifts) ?? []).filter { !$0.isEmpty && seen.insert($0).inserted }
        missionsFrom = c.nonEmptyString(.missionsFrom).flatMap { Game.isDateKey($0) ? $0 : nil }
        let chests = (try? c.decodeIfPresent([String: Lossy<Int>].self, forKey: .missionChests)) ?? nil
        missionChests = (chests ?? [:]).compactMapValues { $0.value.flatMap { (1 ... Missions.chestMax).contains($0) ? $0 : nil } }
            .filter { !$0.key.isEmpty }
        let rawHomes = (try? c.decodeIfPresent([String: Lossy<String>].self, forKey: .homes)) ?? nil
        homes = (rawHomes ?? [:]).compactMapValues { $0.value.flatMap { $0.isEmpty ? nil : $0 } }.filter { !$0.key.isEmpty }
    }

    static func isDateKey(_ s: String) -> Bool {
        let c = Array(s.utf8)
        guard c.count == 10, c[4] == 45, c[7] == 45 else { return false }
        return [0, 1, 2, 3, 5, 6, 8, 9].allSatisfy { c[$0] >= 48 && c[$0] <= 57 }
    }

    /// Written in the shape it is read in, so a save round-trips exactly.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(baseline, forKey: .baseline)
        try c.encode(spent, forKey: .spent)
        try c.encode(eggs, forKey: .eggs)
        try c.encode(creatures, forKey: .creatures)
        try c.encode(activeId, forKey: .activeId)
        try c.encode(icon, forKey: .icon)
        try c.encode(owned, forKey: .owned)
        try c.encode(room, forKey: .room)
        try c.encodeIfPresent(activeFrom, forKey: .activeFrom)
        if !debts.isEmpty { try c.encode(debts, forKey: .debts) }
        if forgiven > 0 { try c.encode(forgiven, forKey: .forgiven) }
        try c.encodeIfPresent(questFrom, forKey: .questFrom)
        if !claims.isEmpty { try c.encode(claims, forKey: .claims) }
        if !bonus.isEmpty { try c.encode(bonus, forKey: .bonus) }
        if !gifts.isEmpty { try c.encode(gifts, forKey: .gifts) }
        try c.encodeIfPresent(missionsFrom, forKey: .missionsFrom)
        if !missionChests.isEmpty { try c.encode(missionChests, forKey: .missionChests) }
        if !homes.isEmpty { try c.encode(homes, forKey: .homes) }
    }

    // ---- stars ----

    public struct Stars: Hashable, Sendable {
        public var earned: Int
        public var spent: Int
        public var balance: Int
    }

    /// Derived, never banked: anything recomputable from the log is not state. `total` is
    /// what ticks from before the quest earned (`DailyStars.counted`), above the baseline;
    /// the quest's collected rewards are added to it (`questStars`). `forgiven` is what was
    /// let off when an untick had no star to take back (`settlingDebt`).
    public func stars(total: Int) -> Stars {
        let earned = max(0, total - (baseline ?? total)) + questStars
        return Stars(earned: earned, spent: spent, balance: max(0, earned - spent + forgiven))
    }

    // ---- stages ----

    // By tier: a Rare pet takes more meals to reach each stage.

    /// Where each stage begins for a pet of this tier: the tier's own steps, except the
    /// starter's egg, which always hatches on its first meal.
    public static func stageAt(_ tier: Tier, species: String? = nil) -> [Int] {
        let steps = species == starter ? [1] + tier.steps.dropFirst() : tier.steps
        return steps.reduce(into: [0]) { $0.append($0.last! + $1) }
    }

    public static func stage(_ progress: Int, tier: Tier = .common, species: String? = nil) -> Stage {
        let stageAt = stageAt(tier, species: species)
        var i = 0
        while i + 1 < stageAt.count && progress >= stageAt[i + 1] { i += 1 }
        return Stage.allCases[i]
    }

    public static func isFullyGrown(_ progress: Int, tier: Tier = .common, species: String? = nil) -> Bool {
        progress >= stageAt(tier, species: species).last!
    }

    /// What the next stage costs and how far along this one is; nil once grown.
    public static func nextStage(_ progress: Int, tier: Tier = .common, species: String? = nil) -> NextStage? {
        let stageAt = stageAt(tier, species: species)
        for i in 0..<(stageAt.count - 1) where progress < stageAt[i + 1] {
            return NextStage(into: Stage.allCases[i + 1], from: stageAt[i], to: stageAt[i + 1],
                             done: progress - stageAt[i], need: stageAt[i + 1] - stageAt[i])
        }
        return nil
    }

    public var activeEntry: Entry? {
        guard let activeId else { return nil }
        return creatures.first { $0.id == activeId } ?? eggs.first { $0.id == activeId }
    }

    /// How many spaces are left on the egg shelf.
    public var eggsLeft: Int { max(0, Game.maxEggs - eggs.count) }

    // ---- actions ----

    /// Only while there is a new pet for the egg to hold (see Rarity.swift).
    public func buyingEgg(total: Int, id: String, tiers: [String: String] = Sprites.tiers, from: [String: String] = Sprites.from) -> Game? {
        guard eggs.count < Game.maxEggs, eggsWaiting(tiers: tiers, from: from) > 0,
              stars(total: total).balance >= Game.eggPrice else { return nil }
        var next = self
        next.spent += Game.eggPrice
        next.eggs.append(Entry(id: id))
        return next
    }

    /// Rolled once and written down: `pick` is the roll, and the species is stored, never
    /// re-derived. A pet you don't have, weighted by tier (see Rarity.swift).
    public func openingEgg(_ id: String, pick: Int, tiers: [String: String] = Sprites.tiers, from: [String: String] = Sprites.from) -> Game? {
        guard let i = eggs.firstIndex(where: { $0.id == id }), eggs[i].species == nil else { return nil }
        var next = self
        let species = rolled(pick, tiers: tiers, from: from)
        next.eggs[i].species = species
        // The starter's box, a new hatchery's first, holds an egg one star from hatching.
        if gifts.contains(Game.starterGift), creatures.isEmpty, eggs.allSatisfy({ $0.species == nil }) {
            next.eggs[i].progress = Game.stageAt(Tier.of(species, tiers: tiers), species: species)[1] - 1
        }
        return next
    }

    /// Put one on show. Anything you own that has a species can be; an unopened egg
    /// cannot, because there is nothing to show yet.
    public func selecting(_ id: String) -> Game? {
        let target = eggs.first { $0.id == id } ?? creatures.first { $0.id == id }
        guard let target, target.species != nil else { return nil }
        var next = self
        next.activeId = id
        return next
    }

    /// Feed the one on show (or `id`): one star, one step of growth. The only way
    /// anything grows.
    public func feeding(total: Int, id: String? = nil, tiers: [String: String] = Sprites.tiers, home: String? = nil) -> Game? {
        guard let target = (id.flatMap { $0.isEmpty ? nil : $0 }) ?? activeId else { return nil }
        let entry = creatures.first { $0.id == target } ?? eggs.first { $0.id == target }
        guard let entry, entry.species != nil, !Game.isFullyGrown(entry.progress, tier: Tier.of(entry.species, tiers: tiers), species: entry.species),
              stars(total: total).balance >= Game.feedCost else { return nil }
        // An egg this meal hatches needs a room with space to live in: the one asked for, or
        // the first with space. With none, it can't hatch until a room is bought or freed.
        var livesIn: String?
        if hatchesWhenFed(target, tiers: tiers) {
            if let home {
                guard hasSpace(home) else { return nil }
                livesIn = home
            } else {
                guard let first = scenesWithSpace.first?.id else { return nil }
                livesIn = first
            }
        }
        var next = self
        next.spent += Game.feedCost
        for i in next.eggs.indices where next.eggs[i].id == target { next.eggs[i].progress += 1 }
        for i in next.creatures.indices where next.creatures[i].id == target { next.creatures[i].progress += 1 }
        next = next.settled(tiers: tiers)
        if let livesIn, livesIn != Scenes.livingRoom { next.homes[target] = livesIn }
        return next
    }

    /// Whether one more meal hatches it: an opened egg one step short of its first stage.
    public func hatchesWhenFed(_ id: String? = nil, tiers: [String: String] = Sprites.tiers) -> Bool {
        guard let target = id ?? activeId, let egg = eggs.first(where: { $0.id == target }), let species = egg.species
        else { return false }
        return egg.progress + 1 >= Game.stageAt(Tier.of(species, tiers: tiers), species: species)[1]
    }

    // ---- rooms ----

    /// The living room is everyone's; the others are bought (Scenes in Items.swift).
    public func ownsScene(_ id: String) -> Bool {
        id == Scenes.livingRoom || (Scenes.scene(id) != nil && owned.contains(id))
    }

    /// The rooms you have, in the store's order.
    public var scenes: [RoomScene] { Scenes.all.filter { ownsScene($0.id) } }

    /// Where a pet lives: the room it was sent to, or the living room — always for an egg,
    /// in the nest, and for a pet whose room is not yours.
    public func homeOf(_ id: String) -> String {
        if let home = homes[id], ownsScene(home), creatures.contains(where: { $0.id == id }) { return home }
        return Scenes.livingRoom
    }

    /// The hatched pets living in a room.
    public func livingIn(_ scene: String) -> [Entry] { creatures.filter { homeOf($0.id) == scene } }

    public func hasSpace(_ scene: String) -> Bool { ownsScene(scene) && livingIn(scene).count < Scenes.capacity }

    public var scenesWithSpace: [RoomScene] { scenes.filter { hasSpace($0.id) } }

    /// Who is out on the floor on one visit. A room never takes more than it has space for,
    /// but a hatchery from before rooms, or two joined, can have more in the living room:
    /// then they take turns, the pet on show always among them. The rest are waiting for a
    /// room.
    public func showing(_ scene: String, visit: UInt32) -> [Entry] {
        let all = livingIn(scene)
        if all.count <= Scenes.capacity { return all }
        let shown = all.filter { $0.id == activeId }
        let others = all.filter { $0.id != activeId }.sorted {
            let a = Seeds.fromId("\($0.id)#\(visit)"), b = Seeds.fromId("\($1.id)#\(visit)")
            return a != b ? a < b : $0.id < $1.id
        }
        return shown + others.prefix(Scenes.capacity - shown.count)
    }

    /// Buy a room. Nil when it does not exist, is free, is already yours, or costs more than
    /// you have.
    public func buyingScene(_ id: String, total: Int) -> Game? {
        guard let scene = Scenes.scene(id), scene.price > 0, !owned.contains(id),
              stars(total: total).balance >= scene.price else { return nil }
        var next = self
        next.spent += scene.price
        next.owned.append(id)
        return next
    }

    /// Send a hatched pet to live in another room with space.
    public func moving(_ id: String, to: String) -> Game? {
        guard creatures.contains(where: { $0.id == id }), homeOf(id) != to, hasSpace(to) else { return nil }
        var next = self
        if to == Scenes.livingRoom { next.homes[id] = nil } else { next.homes[id] = to }
        return next
    }

    /// A pet moved to another room by `rehoming()`.
    public struct Move: Equatable, Sendable {
        public var id: String
        public var to: String
        public init(id: String, to: String) { self.id = id; self.to = to }
    }

    /// Pets beyond a room's space moved to rooms with space, in the store's order. The pet on
    /// show stays where it is, and the last to arrive go first. A hatchery from before rooms,
    /// or two joined, can have more than fit in the living room; once another room has space,
    /// they move there. Nil when nobody needs to move or there is nowhere to go.
    public func rehoming() -> (game: Game, moves: [Move])? {
        var game = self
        var moves: [Move] = []
        for scene in scenes {
            let living = game.livingIn(scene.id)
            let extra = living.count - Scenes.capacity
            guard extra > 0 else { continue }
            for who in living.filter({ $0.id != activeId }).reversed().prefix(extra) {
                guard let to = game.scenesWithSpace.first(where: { $0.id != scene.id }),
                      let next = game.moving(who.id, to: to.id) else { break }
                game = next
                moves.append(Move(id: who.id, to: to.id))
            }
        }
        return moves.isEmpty ? nil : (game, moves)
    }

    /// An egg that reaches its first threshold — its tier's — becomes a creature, keeping
    /// its id and so its place on show. Unchanged when there is nothing to do.
    public func settled(tiers: [String: String] = Sprites.tiers) -> Game {
        let hatches = { (e: Entry) in
            e.species != nil && e.progress >= Game.stageAt(Tier.of(e.species, tiers: tiers), species: e.species)[1]
        }
        let hatched = eggs.filter(hatches)
        if hatched.isEmpty { return self }
        var next = self
        next.eggs = eggs.filter { !hatches($0) }
        next.creatures += hatched
        return next
    }

    /// One-time, for saves written while growth came from completing tasks: what the old
    /// rules had accrued is banked as progress. Unchanged for every other save.
    public func migrated(total: Int) -> Game {
        guard let from = activeFrom else { return self }
        let gained = activeId != nil ? max(0, total - from) : 0
        var next = self
        for i in next.eggs.indices where next.eggs[i].id == activeId { next.eggs[i].progress += gained }
        for i in next.creatures.indices where next.creatures[i].id == activeId { next.creatures[i].progress += gained }
        next.activeFrom = nil
        return next.settled()
    }

    // ---- what you own ----

    /// Everything, most advanced first; ties keep creatures before eggs, each in the order
    /// you got them.
    public var collection: [Owned] { collection(tiers: Sprites.tiers) }

    public func collection(tiers: [String: String]) -> [Owned] {
        let rows = creatures.map { Owned(id: $0.id, species: $0.species, progress: $0.progress, isCreature: true, stage: .egg) }
            + eggs.map { Owned(id: $0.id, species: $0.species, progress: $0.progress, isCreature: false, stage: .egg) }
        return rows
            .map { row in
                var r = row
                r.tier = row.species != nil ? Tier.of(row.species, tiers: tiers) : nil
                r.stage = r.tier.map { Game.stage(row.progress, tier: $0, species: row.species) } ?? .egg
                return r
            }
            .stableSorted { $0.progress > $1.progress }
    }

    /// Which species you can put a name to: one of them is fully grown. The name is the
    /// payoff for raising it, so until then — egg, kid, young adult — the app shows ???.
    public var knownSpecies: Set<String> {
        Set(collection.compactMap { $0.stage == .adult ? $0.species : nil })
    }

    /// Every picture collected, by species in sprite order, stages in growth order. Needs
    /// no state of its own: progress only goes up, so the stages a creature has been
    /// through are implied by where it is now.
    public var album: [AlbumRow] {
        var reached: [String: Int] = [:]
        for row in collection {
            guard let species = row.species, let i = Stage.allCases.firstIndex(of: row.stage) else { continue }
            reached[species] = max(reached[species] ?? 0, i)
        }
        return Sprites.speciesIds.compactMap { species in
            reached[species].map { AlbumRow(species: species, stages: Array(Stage.allCases[0...$0]), tier: Tier.of(species)) }
        }
    }

    public func hasPicture(_ species: String, _ stage: Stage) -> Bool {
        album.contains { $0.species == species && $0.stages.contains(stage) }
    }

    public func pinning(_ species: String, _ stage: Stage) -> Game? {
        guard hasPicture(species, stage) else { return nil }
        var next = self
        next.icon = Icon(species: species, stage: stage)
        return next
    }

    public func unpinned() -> Game {
        var next = self
        next.icon = nil
        return next
    }

    public func isPinned(_ species: String, _ stage: Stage) -> Bool {
        icon?.species == species && icon?.stage == stage
    }

    /// What the app draws as its face: the pinned picture, or nil for the generic egg.
    /// Checked against the album rather than trusted, so a hand-edited pin cannot put a
    /// creature you never raised on screen.
    public var face: Icon? {
        guard let icon, hasPicture(icon.species, icon.stage) else { return nil }
        return icon
    }

    // ---- the room ----

    /// Free items need no buying; everything else is in `owned` or it is not yours.
    public func isOwned(_ itemId: String) -> Bool {
        guard let item = Catalogue.item(itemId) else { return false }
        return item.price == 0 || owned.contains(itemId)
    }

    /// One item per slot, plus every accessory owned. A slot never chosen — or naming
    /// something not owned, from another slot, or no longer in the catalogue — falls back
    /// to its free default, so the room always draws.
    public var furnishing: Furnishing {
        var slots: [String: String] = [:]
        for slot in Catalogue.slots {
            let chosen = Catalogue.item(room[slot])
            if let chosen, chosen.slot == slot, isOwned(chosen.id) {
                slots[slot] = chosen.id
            } else if let fallback = Catalogue.defaultItem(in: slot) {
                slots[slot] = fallback.id
            }
        }
        return Furnishing(slots: slots, accessories: Catalogue.accessories.filter { owned.contains($0.id) }.map(\.id))
    }

    /// Buy a piece of furniture; a slot item goes into its slot by the same act. Nil when
    /// it does not exist, is free, is already yours, or is more than you have.
    public func buyingItem(_ itemId: String, total: Int) -> Game? {
        guard let item = Catalogue.item(itemId), item.price > 0, !owned.contains(itemId),
              stars(total: total).balance >= item.price else { return nil }
        var next = self
        next.spent += item.price
        next.owned.append(itemId)
        if !item.isAccessory { next.room[item.slot] = itemId }
        return next
    }

    /// Put an owned item in its slot. Nil for an accessory, something not owned, or what
    /// is already there.
    public func equipping(_ itemId: String) -> Game? {
        guard let item = Catalogue.item(itemId), !item.isAccessory, isOwned(itemId),
              furnishing.slots[item.slot] != itemId else { return nil }
        var next = self
        next.room[item.slot] = itemId
        return next
    }

    /// Who is in the room: everything opened, eggs in the nest and creatures walking.
    /// Unopened eggs stay out — you don't know what is in them yet.
    public var residents: [Resident] {
        collection.compactMap { row in
            guard let species = row.species else { return nil }
            return Resident(id: row.id, species: species, stage: row.stage, walks: row.isCreature,
                            isActive: activeId == row.id, seed: Seeds.fromId(row.id))
        }
    }
}
