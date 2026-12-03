import SwiftUI
import HatcheryStore

/// Everything the screens show, worked out once per change from what is saved: the
/// snapshot, the task log for today, the streak and the stars.
///
/// A value, rebuilt whenever a record changes, so no screen holds a copy of anything —
/// each reads this and changes things through the app model.
struct World: Sendable {
    let snapshot: Snapshot
    let today: DateKey
    let log: TaskLog
    /// What ticks from before the daily quest earned, under the old daily limit.
    let total: Int
    let streak: Streak
    /// The hatchery as the rules read it, brought up to date with any old save's rules.
    let game: Game
    /// Today's quest, every reward reached and not yet collected (oldest first), and
    /// today's all-done bonus.
    let quest: Quest.Day
    let pending: [Quest.Reward]
    /// Every task on today's page ticked — the whole day, not a goal filter's view of it —
    /// and enough of them for the bonus (`Quest.earnsBonus`).
    let allDone: Bool
    let bonus: BonusState
    /// The hidden achievements' standing, the first egg earned and not yet taken in (it waits
    /// on the doorstep while the shelf is full), and the pets not yet met.
    let facts: Achievements.Facts
    let gift: Achievements.Gift?
    let dex: [Achievements.Unmet]

    init(snapshot: Snapshot, today: DateKey) {
        self.snapshot = snapshot
        self.today = today
        log = snapshot.log(today: today)
        streak = Streak(days: snapshot.days, today: today)
        game = snapshot.game.migrated(total: log.completedTotal)
        total = DailyStars.counted(snapshot.days, game: game, today: today)
        quest = Quest.day(snapshot.days, game: game, date: today)
        pending = Quest.pending(snapshot.days, game: game, today: today)
        let todays = log.tasks(on: today)
        let done = log.day(today).completed
        allDone = Quest.earnsBonus(tasks: todays.count, done: todays.filter { done[$0.id] == true }.count)
        bonus = game.bonusState(today: today, allDone: allDone)
        facts = Achievements.facts(days: snapshot.days, recurring: snapshot.recurring, goals: snapshot.goals, today: today)
        gift = game.giftsWaiting(facts).first
        dex = game.undiscovered()
    }

    static let empty = World(snapshot: .empty, today: Dates.key(for: Date()))

    var goals: [Goal] { snapshot.goals }
    var recurring: [RepeatingTask] { snapshot.recurring }
    var presets: [Preset] { snapshot.presets }

    func goal(_ id: String?) -> Goal? {
        guard let id else { return nil }
        return goals.first { $0.id == id }
    }

    /// Which of the theme's goal colours a goal wears.
    func colorSlot(_ goal: Goal?) -> Int? { Goals.colorIndex(of: goal, in: goals) }

    /// Newest first: the most recent achievement is the one you want to see.
    var achievedGoals: [Goal] {
        goals.filter(\.isAchieved).stableSorted { ($0.achievedDate ?? "") > ($1.achievedDate ?? "") }
    }

    var balance: Int { game.stars(total: total).balance }

    /// Whether the shelf has a space for an earned egg.
    var giftFits: Bool { game.eggs.count < Game.maxEggs }

    func dayView(_ date: DateKey, filter: GoalFilter?) -> DayView {
        DayView(tasks: log.tasks(on: date), completed: log.day(date).completed, goals: goals, filter: filter)
    }

    /// The preset a task was made from, if one matches it exactly.
    func matchingPreset(_ task: OneOffTask) -> Preset? {
        presets.first { $0.name == task.name && $0.time == task.time && $0.goalId == task.goalId }
    }

    /// Whether a preset is already on today — by name alone, which is the safer way to be
    /// wrong: you can always add a second from the day page on purpose.
    func presetIsOnToday(_ preset: Preset) -> Bool {
        log.tasks(on: today).contains { !$0.isRecurring && Schedule.sameTaskName($0.name, preset.name) }
    }

    /// What the app draws as its face: the pinned picture, or the plain egg.
    var faceSprite: Sprite {
        game.face.map { Sprites.sprite($0.species, $0.stage) } ?? Sprites.mysteryEgg
    }

    /// The name of a species, once one of them has hatched; until then, ???.
    func creatureName(_ species: String?, _ lang: Lang) -> String {
        guard let species, game.knownSpecies.contains(species) else { return lang.t("game.unknownName") }
        return lang.t("species.\(species)")
    }
}

private struct WorldKey: EnvironmentKey {
    static let defaultValue = World.empty
}

extension EnvironmentValues {
    var world: World {
        get { self[WorldKey.self] }
        set { self[WorldKey.self] = newValue }
    }
}
