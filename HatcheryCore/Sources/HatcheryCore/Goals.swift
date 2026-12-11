// What a goal is: its colour, its kind and whether it has been achieved.

public enum Goals {
    /// How many goal colours a palette has. A ninth category wears the first again.
    public static let colorSlots = 8
    /// How many there were before eight. A goal from before `color` wears its `colorSlot`,
    /// or its place in the list, among these, as it always did.
    public static let legacySlots = 5

    /// "Others" — tasks with no goal we can find — is a pseudo-goal wherever goals are
    /// listed; this is its id wherever one is needed.
    public static let noGoalId = "__no_goal__"

    /// Which of the palette's goal colours a goal wears; nil for no goal, which is drawn
    /// muted. Its `color`; for one from before that, its place in the list unless its
    /// colour was cycled by hand, among the first five.
    public static func colorIndex(of goal: Goal?, in goals: [Goal]) -> Int? {
        guard let goal, !goal.id.isEmpty else { return nil }
        if let color = goal.color { return wrap(color, colorSlots) }
        if let slot = goal.colorSlot { return wrap(slot) }
        let index = goals.firstIndex { $0.id == goal.id } ?? 0
        return wrap(index)
    }

    static func wrap(_ slot: Int, _ slots: Int = legacySlots) -> Int { ((slot % slots) + slots) % slots }

    /// The colour a new category gets, since none is chosen by hand: the one the fewest
    /// categories in use wear, the first of those on a tie. So the first eight all differ,
    /// and after that repeats spread out evenly.
    public static func freshColor(_ goals: [Goal]) -> Int {
        var used = Array(repeating: 0, count: colorSlots)
        for g in goals where !g.isMission && !g.isAchieved {
            if let i = colorIndex(of: g, in: goals) { used[i] += 1 }
        }
        return used.indices.min { used[$0] < used[$1] } ?? 0
    }

    /// Categories with no `color` yet, each given the one it wears now, to be saved: once
    /// written, adding or deleting a category moves nobody else's.
    public static func unwritten(_ goals: [Goal]) -> [Goal] {
        goals.filter { !$0.isMission && $0.color == nil }.map { g in
            var next = g
            next.color = colorIndex(of: g, in: goals)
            return next
        }
    }

    /// The colour slot the next tap on a goal's badge moves it to.
    public static func nextColorSlot(of goal: Goal, in goals: [Goal]) -> Int {
        let current = goal.colorSlot ?? goals.firstIndex { $0.id == goal.id } ?? -1
        return (current + 1) % legacySlots
    }
}

extension Goal {
    /// Durable: the date is what drives the achieved badge, so an achievement survives
    /// tasks added under the goal later.
    public var isAchieved: Bool { achievedDate != nil }
    /// Only a project can be achieved. Absent means ongoing, so goals stored before kinds
    /// existed keep behaving as categories.
    public var isProject: Bool { kind == "project" }
}

extension TaskLog {
    /// Only a project can be achieved, and only once nothing under it is outstanding.
    public func canAchieve(_ goal: Goal?) -> Bool {
        guard let goal, goal.isProject, !goal.isAchieved else { return false }
        return stepsComplete(goalId: goal.id)
    }
}
