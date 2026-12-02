import Foundation
@testable import HatcheryCore

// The shapes of the parity fixtures, which scripts/make-fixtures.mjs writes from the web
// app's own rules. Decoded strictly, with synthesized Codable: these are the expected
// answers, so nothing about them may be read forgivingly the way stored data is.

enum Fixture {
    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "Fixtures/\(name).json"])
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
}

struct SeedCase: Decodable { let id: String; let seed: UInt32; let at: [UInt32] }

struct DatesFixture: Decodable {
    struct Shift: Decodable {
        let days: Int
        let key: String
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            days = try c.decode(Int.self)
            key = try c.decode(String.self)
        }
    }
    struct Case: Decodable { let key: String; let weekday: Int; let daysInMonth: Int; let startOfWeek: String; let shifted: [Shift] }
    struct RangeCase: Decodable { let start: String; let end: String; let range: [String] }
    let cases: [Case]
    let ranges: [RangeCase]
}

struct ScheduleCase: Decodable { let `repeat`: RepeatingTask; let from: String; let hits: String }

struct TaskShape: Decodable, Equatable {
    let id: String
    let name: String
    let time: String?
    let goalId: String?
    let isRecurring: Bool
    let carryOver: Bool
    let carriedFrom: String?
    let days: [Int]?
    let freq: String?
    let monthDays: [Int]?
    let createdDate: String?
    let endDate: String?

    init(_ t: TaskInstance) {
        id = t.id; name = t.name; time = t.time; goalId = t.goalId
        isRecurring = t.isRecurring; carryOver = t.carryOver; carriedFrom = t.carriedFrom
        if let r = t.repeating {
            days = r.days ?? Schedule.allDays
            freq = r.isMonthly ? "monthly" : "weekly"
            monthDays = r.monthDaysOrFirst
            createdDate = r.createdDate
            endDate = r.endDate
        } else {
            days = nil; freq = nil; monthDays = nil; createdDate = nil; endDate = nil
        }
    }
}

struct HistoryShape: Decodable, Equatable {
    let id: String; let date: String; let sourceDate: String; let completed: Bool
    init(_ r: HistoryRow) { id = r.task.id; date = r.date; sourceDate = r.sourceDate; completed = r.completed }
}

struct CountShape: Decodable, Equatable { let done: Int; let total: Int }

struct ViewShape: Decodable {
    struct Section: Decodable, Equatable { let key: String; let ids: [String] }
    let date: String
    let filter: String?
    let tasks: [String]
    let sections: [Section]
    let done: Int
    let perGoal: [String: CountShape]
}

struct StreakShape: Decodable, Equatable {
    let current: Int; let longest: Int; let includesToday: Bool
    init(_ s: Streak) { current = s.current; longest = s.longest; includesToday = s.includesToday }
}

struct ReportShape: Decodable {
    struct Repeat: Decodable, Equatable { let id: String; let name: String; let time: String?; let dots: [Bool]; let done: Int; let due: Int }
    struct OneOff: Decodable, Equatable { let key: String; let name: String; let count: Int }
    struct Section: Decodable, Equatable {
        let goalId: String?; let done: Int; let due: Int; let repeats: [Repeat]; let oneOffs: [OneOff]
        init(_ s: Report.Section) {
            goalId = s.goal?.id; done = s.done; due = s.due
            repeats = s.repeats.map { Repeat(id: $0.id, name: $0.name, time: $0.time, dots: $0.dots, done: $0.done, due: $0.due) }
            oneOffs = s.oneOffs.map { OneOff(key: $0.key, name: $0.name, count: $0.count) }
        }
    }
    let range: [String]
    let sections: [Section]
    let others: Section?
    let percents: [Int]
}

struct TaskCase: Decodable {
    let today: String
    let goals: [Goal]
    let recurring: [RepeatingTask]
    let days: [String: Day]
    let presets: [Preset]
    let doneOn: [String: String]
    /// Per stored task: the day it is stored on, its home day planned from there, and its
    /// home day with nothing planned.
    let homeDay: [String: [String]]
    let tasksOn: [String: [TaskShape]]
    let stepsComplete: [String: Bool]
    let history: [String: [HistoryShape]]
    let views: [ViewShape]
    let streak: StreakShape
    let total: Int
    let colors: [Int?]
    let report: ReportShape
}

struct StreakCase: Decodable { let today: String; let days: [String: Day]; let streak: StreakShape }

struct ItemsFixture: Decodable {
    struct Area: Decodable { let width: Int; let area: [Double]; let bare: [Double] }
    struct Spread: Decodable { let count: Int; let lo: Double; let hi: Double; let fixed: Double?; let xs: [Double]; let lanes: [String] }
    struct Tie: Decodable { let xs: [Double]; let fixed: Double?; let lanes: [String] }
    struct Clutch: Decodable { let n: Int; let spots: [[Int]] }
    let areas: [Area]
    let spreads: [Spread]
    let ties: [Tie]
    let clutch: [Clutch]
}

struct GameShape: Decodable, Equatable {
    struct EntryShape: Decodable, Equatable { let id: String; let species: String?; let progress: Int }
    struct IconShape: Decodable, Equatable { let species: String; let stage: String }
    let baseline: Int?
    let spent: Int
    let eggs: [EntryShape]
    let creatures: [EntryShape]
    let activeId: String?
    let icon: IconShape?
    let owned: [String]
    let room: [String: String]
    let activeFrom: Int?

    init(_ g: Game) {
        let entry = { (e: Entry) in EntryShape(id: e.id, species: e.species, progress: e.progress) }
        baseline = g.baseline; spent = g.spent
        eggs = g.eggs.map(entry); creatures = g.creatures.map(entry)
        activeId = g.activeId
        icon = g.icon.map { IconShape(species: $0.species, stage: $0.stage.rawValue) }
        owned = g.owned; room = g.room; activeFrom = g.activeFrom
    }
}

struct DerivedShape: Decodable, Equatable {
    struct Stars: Decodable, Equatable { let earned: Int; let spent: Int; let balance: Int }
    struct Row: Decodable, Equatable { let id: String; let species: String?; let progress: Int; let isCreature: Bool; let stage: String; let tier: String? }
    struct AlbumRow: Decodable, Equatable { let species: String; let tier: String; let stages: [String] }
    struct Resident: Decodable, Equatable { let id: String; let species: String; let stage: String; let walks: Bool; let isActive: Bool; let seed: UInt32 }
    struct Room: Decodable, Equatable { let wallpaper: String?; let nest: String?; let carpet: String?; let accessories: [String] }
    struct Face: Decodable, Equatable { let species: String; let stage: String }
    struct Next: Decodable, Equatable { let into: String; let from: Int; let to: Int; let done: Int; let need: Int }
    let stars: Stars
    let collection: [Row]
    let album: [AlbumRow]
    let known: [String]
    let residents: [Resident]
    let room: Room
    let face: Face?
    let eggsLeft: Int
    let eggsWaiting: Int
    let eggBlock: BlockShape?
    let active: String?
    let next: Next?

    init(_ g: Game, total: Int) {
        let s = g.stars(total: total)
        stars = Stars(earned: s.earned, spent: s.spent, balance: s.balance)
        collection = g.collection.map { Row(id: $0.id, species: $0.species, progress: $0.progress, isCreature: $0.isCreature, stage: $0.stage.rawValue, tier: $0.tier?.rawValue) }
        album = g.album.map { AlbumRow(species: $0.species, tier: $0.tier.rawValue, stages: $0.stages.map(\.rawValue)) }
        known = g.knownSpecies.sorted()
        residents = g.residents.map { Resident(id: $0.id, species: $0.species, stage: $0.stage.rawValue, walks: $0.walks, isActive: $0.isActive, seed: $0.seed) }
        let f = g.furnishing
        room = Room(wallpaper: f.slots["wallpaper"], nest: f.slots["nest"], carpet: f.slots["carpet"], accessories: f.accessories)
        face = g.face.map { Face(species: $0.species, stage: $0.stage.rawValue) }
        eggsLeft = g.eggsLeft
        eggsWaiting = g.eggsWaiting()
        eggBlock = g.eggBlock().map(BlockShape.init)
        active = g.activeEntry?.id
        next = g.activeEntry.flatMap { Game.nextStage($0.progress, tier: Tier.of($0.species)) }
            .map { Next(into: $0.into.rawValue, from: $0.from, to: $0.to, done: $0.done, need: $0.need) }
    }
}

/// An egg block as the web writes one: `{ reason, need? }`.
struct BlockShape: Decodable, Equatable {
    let reason: String
    let need: Int?
    init(_ b: EggBlock) {
        reason = b.reason
        if case .rare(let n) = b { need = n } else { need = nil }
    }
}

struct RarityFixture: Decodable {
    struct UnlocksShape: Decodable, Equatable { let common: Bool; let rare: Bool; let legendary: Bool; let adults: Int }
    struct Open: Decodable { let id: String; let species: [String] }
    struct Row: Decodable, Equatable { let id: String; let tier: String?; let stage: String }
    struct Case: Decodable {
        let tiers: [String: String]
        let game: GameShape
        let tierOf: [String: String]
        let unlocks: UnlocksShape
        let pool: [String]
        let waiting: Int
        let block: BlockShape?
        let buys: Bool
        let opens: [Open]
        let picks: [Int]
        let collection: [Row]
        let fed: [GameShape?]
    }
    struct At: Decodable { let stage: String; let grown: Bool; let next: DerivedShape.Next? }
    struct Stages: Decodable { let tier: String; let steps: [Int]; let at: [At] }
    let cases: [Case]
    let stages: [Stages]
    let weights: [String: Int]
    let rareAfterAdults: Int
}

extension GameShape {
    /// The game a rarity case describes. Its pets are all there is to it: no icon, no room.
    var game: Game {
        let entry = { (e: EntryShape) in Entry(id: e.id, species: e.species, progress: e.progress) }
        return Game(baseline: baseline, spent: spent, eggs: eggs.map(entry), creatures: creatures.map(entry), activeId: activeId)
    }
}

struct GameWalk: Decodable {
    struct Args: Decodable {
        let total: Int?; let id: String?; let pick: Int?; let item: String?; let species: String?; let stage: String?
    }
    /// `total` is the completed-task count when the step was taken, which what follows
    /// from it is worked out at.
    struct Step: Decodable { let action: String; let args: Args; let total: Int; let result: GameShape?; let after: DerivedShape }
    /// The raw save, read the way the app reads one — which is part of what is tested.
    let start: Game
    let normalized: GameShape
    let steps: [Step]
}

struct StarsCase: Decodable {
    struct Counts: Decodable { let untimed: Int; let byDay: [String: Int] }
    struct Stars: Decodable { let earned: Int; let spent: Int; let balance: Int }
    struct Settled: Decodable, Equatable { let forgiven: Int }
    struct QuestShape: Decodable, Equatable {
        struct M: Decodable, Equatable { let at: Int; let stars: Int; let reached: Bool; let claimed: Bool }
        let date: String; let ticked: Int; let milestones: [M]; let collected: Int; let max: Int
        init(_ q: Quest.Day) {
            date = q.date; ticked = q.ticked; collected = q.collected; max = q.max
            milestones = q.steps.map { M(at: $0.at, stars: $0.stars, reached: $0.reached, claimed: $0.claimed) }
        }
    }
    struct RewardShape: Decodable, Equatable { let date: String; let at: Int; let stars: Int }
    struct Claim: Decodable { let date: String; let at: Int; let claims: [String: [Int]]? }
    struct Started: Decodable, Equatable { let questFrom: String; let baseline: Int }
    struct Bonus: Decodable { let allDone: Bool; let state: String; let bonus: [String]? }
    let today: String
    let days: [String: Day]
    let game: Game
    let counts: Counts
    let total: Int
    let limits: [String: Int]
    let stars: Stars
    let settled: Settled?
    let quests: [String: QuestShape]
    let pending: [RewardShape]
    let claims: [Claim]
    let started: Started?
    let bonus: [Bonus]
    let questStars: Int
}

struct SpriteCase: Decodable {
    struct Box: Decodable, Equatable { let x: Int; let y: Int; let w: Int; let h: Int }
    struct Head: Decodable, Equatable { let x: Int; let y: Int }
    let species: String
    let stage: String
    let box: Box
    let head: Head
}

struct GiftsFixture: Decodable {
    struct FactsShape: Decodable, Equatable { let streak: Int; let project: Int; let daily: Int }
    struct GiftShape: Decodable, Equatable { let id: String; let species: String }
    struct Accepted: Decodable { let id: String; let eggs: [GameShape.EntryShape]?; let gifts: [String]? }
    struct Unmet: Decodable, Equatable { let species: String; let from: String? }
    struct A: Decodable { let id: String; let kind: String; let at: Int }
    struct Case: Decodable {
        let today: String
        let days: [String: Day]
        let recurring: [RepeatingTask]
        let goals: [Goal]
        let from: [String: String]
        let game: GameShape
        let gifts: [String]
        let facts: FactsShape
        let earned: [String]
        let waiting: [GiftShape]
        let accepted: [Accepted]
        let undiscovered: [Unmet]
        let store: [String]
        let pool: [String]
        let block: BlockShape?
    }
    let cases: [Case]
    let achievements: [A]
}
