// What a goal is: its colour, its kind and whether it has been achieved.

public enum Goals {
    /// How many goal colours a palette has. A sixth goal wraps back to the first.
    public static let colorSlots = 5

    /// "Others" — tasks with no goal we can find — is a pseudo-goal wherever goals are
    /// listed. The web app's id for it, kept for anything that crosses between the two.
    public static let noGoalId = "__no_goal__"

    /// Which of the palette's goal colours a goal wears, 0 to 4; nil for no goal, which
    /// is drawn muted. Not stored on the goal: it is the goal's place in the list unless
    /// its colour was cycled by hand, so it follows the theme instead of being frozen.
    public static func colorIndex(of goal: Goal?, in goals: [Goal]) -> Int? {
        guard let goal, !goal.id.isEmpty else { return nil }
        if let slot = goal.colorSlot { return wrap(slot) }
        let index = goals.firstIndex { $0.id == goal.id } ?? 0
        return wrap(index)
    }

    static func wrap(_ slot: Int) -> Int { ((slot % colorSlots) + colorSlots) % colorSlots }

    /// The colour slot the next tap on a goal's badge moves it to.
    public static func nextColorSlot(of goal: Goal, in goals: [Goal]) -> Int {
        let current = goal.colorSlot ?? goals.firstIndex { $0.id == goal.id } ?? -1
        return (current + 1) % colorSlots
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
