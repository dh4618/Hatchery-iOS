// Consecutive days you did something.
//
// A day is active if you ticked anything at all — doing one thing counts. What breaks
// the streak is strict: a day with nothing ticked ends it, whatever the reason, so the
// rule can be stated in one sentence and not argued with after the fact.

public struct Streak: Hashable, Sendable {
    /// Consecutive active days ending today, or ending yesterday if today has nothing
    /// ticked yet — an unfinished today is not a broken streak.
    public var current: Int
    /// The best run ever recorded.
    public var longest: Int
    /// Whether today already counts: "you're on 3" against "today is still open".
    public var includesToday: Bool

    public init(days: [DateKey: Day], today: DateKey) {
        let active = Set(days.filter { $0.value.completed.values.contains(true) }.keys)
        includesToday = active.contains(today)
        var cursor = includesToday ? today : Dates.addDays(today, -1)
        var run = 0
        while active.contains(cursor) {
            run += 1
            cursor = Dates.addDays(cursor, -1)
        }
        current = run

        // Calendar-adjacent days only: the log holds just the days you touched, so two
        // keys next to each other in order can be weeks apart.
        var best = 0
        var length = 0
        var previous: DateKey?
        for ds in active.sorted() {
            length = (previous != nil && Dates.addDays(ds, -1) == previous) ? length + 1 : 1
            previous = ds
            best = max(best, length)
        }
        longest = best
    }
}
