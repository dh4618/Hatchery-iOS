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
    /// Everything waiting on a list with no day — in Someday and in missions not yet
    /// achieved — and when each mission was last ticked, which breaks Up next's ties.
    let waiting: [Waiting]
    let lastTicked: [String: DateKey]
    /// Missions achieved whose chest is waiting to be collected (MissionExtras.swift).
    let chests: [MissionChest]

    init(snapshot: Snapshot, today: DateKey) {
        self.snapshot = snapshot
        self.today = today
        log = snapshot.log(today: today)
        streak = Streak(days: snapshot.days, today: today)
        game = snapshot.game.migrated(total: log.completedTotal)
        total = DailyStars.counted(snapshot.days, game: game, today: today)
        quest = Quest.day(snapshot.days, game: game, date: today)
        pending = Quest.pending(snapshot.days, game: game, today: today)
        // The chest counts the day's own tasks: not keep-until-complete ones carried from
        // earlier days, nor ones ticked straight from a list (Missions.swift).
        let todays = Quest.chestTasks(log.tasks(on: today))
        let done = log.day(today).completed
        allDone = Quest.earnsBonus(tasks: todays.count, done: todays.filter { done[$0.id] == true }.count)
        waiting = Missions.waiting(undated: snapshot.undated, log: log, goals: snapshot.goals)
        lastTicked = Missions.lastTicked(log, goals: snapshot.goals)
        chests = Missions.chestsWaiting(goals: snapshot.goals, log: log, undated: snapshot.undated, game: game)
        bonus = game.bonusState(today: today, allDone: allDone)
        facts = Achievements.facts(days: snapshot.days, recurring: snapshot.recurring, goals: snapshot.goals, today: today,
                                   undated: snapshot.undated.count)
        gift = game.giftsWaiting(facts).first
        dex = game.undiscovered()
    }

    static let empty = World(snapshot: .empty, today: Dates.key(for: Date()))

    var goals: [Goal] { snapshot.goals }
    /// Goals that never finish: Fitness, Home. What the pills, sections and pickers list.
    var categories: [Goal] { goals.filter { !$0.isMission } }
    /// Missions, in the order they were made.
    var missions: [Goal] { goals.filter(\.isMission) }
    var undated: [UndatedTask] { snapshot.undated }

    /// Up next, on today's page: the few waiting tasks with the closest deadlines.
    var upNext: [Waiting] { Missions.upNext(waiting, lastTicked: lastTicked) }
    /// Everything waiting, in Up next's order.
    var waitingInOrder: [Waiting] { Missions.ordered(waiting, lastTicked: lastTicked) }
    /// What is waiting in one mission, or in Someday for nil.
    func waiting(in missionId: String?) -> [Waiting] {
        waitingInOrder.filter { $0.missionId == missionId }
    }
    /// Something on the Missions tab wants a look: a task missed, or a mission gone quiet.
    /// A dot on the tab says so.
    var missionsNeedLook: Bool {
        waiting.contains { $0.missedOn != nil }
            || missions.contains { !$0.isAchieved && Missions.isQuiet($0.id, log: log, undated: undated) }
    }
    /// Plan today's list and which are ticked to start with.
    var planToday: (show: Bool, items: [Waiting], preticked: Set<String>) {
        Missions.planToday(waiting, lastTicked: lastTicked, today: today)
    }
    /// The pet that remembers, on the Pet tab: one whose name you know (the one on show if
    /// so), else the one on show if it has hatched, else the first hatched. Nil with none
    /// hatched: an egg remembers nothing.
    var rememberingPet: (species: String, stage: Stage)? {
        let known = game.knownSpecies
        let all = game.creatures.filter { $0.species != nil }
        let hatched = all.first { $0.id == game.activeId && known.contains($0.species!) }
            ?? all.first { known.contains($0.species!) }
            ?? all.first { $0.id == game.activeId } ?? all.first
        guard let pet = hatched, let species = pet.species else { return nil }
        let stage = Game.stage(pet.progress, tier: Tier.of(species), species: species)
        return stage == .egg ? nil : (species, stage)
    }
    /// A task's deadline as it reads: the earlier of its own and its mission's.
    func deadline(_ own: DateKey?, goalId: String?) -> DateKey? { Missions.deadline(own: own, goalId: goalId, goals: goals) }
    /// A mission's tasks planned for today or later and not yet done, soonest first.
    func plannedTasks(_ missionId: String) -> [(task: OneOffTask, date: DateKey)] {
        log.dates.filter { $0 >= today }.flatMap { date in
            log.day(date).oneOff.filter { $0.goalId == missionId && log.doneOn[$0.id] == nil }.map { (task: $0, date: date) }
        }
    }
    /// A mission's tasks done, newest first, with the day each was done.
    func doneTasks(_ missionId: String) -> [(task: OneOffTask, date: DateKey)] {
        log.dates.flatMap { date in
            log.day(date).oneOff.compactMap { t in
                t.goalId == missionId ? log.doneOn[t.id].map { (task: t, date: $0) } : nil
            }
        }
        .sorted { $0.date > $1.date }
    }
    /// A mission's tasks done, of all of them.
    func progress(_ missionId: String) -> (done: Int, total: Int) { Missions.progress(missionId, log: log, undated: undated) }
    /// The category a goal or mission sits under: a mission's parent, a category itself.
    func category(of goalId: String?) -> Goal? {
        guard let g = goal(goalId) else { return nil }
        return g.isMission ? goal(g.parentId) : g
    }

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

    /// A new hatchery: no task yet, no pet, no starter given. The Day page asks for a task.
    var awaitingFirstTask: Bool {
        facts.tasks == 0 && game.eggs.isEmpty && game.creatures.isEmpty && !game.gifts.contains(Game.starterGift)
    }

    /// The starter egg waits and there is a star to hatch it: the Pet tab's dot.
    var starterReady: Bool { game.starterEgg != nil && balance >= Game.feedCost }

    func dayView(_ date: DateKey, filter: GoalFilter?) -> DayView {
        DayView(tasks: log.tasks(on: date), completed: log.day(date).completed, goals: goals, filter: filter, missions: true)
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
