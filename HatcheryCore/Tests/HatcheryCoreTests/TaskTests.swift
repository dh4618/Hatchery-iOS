import Foundation
import Testing
@testable import HatcheryCore

// When repeating tasks happen, where carried tasks live, and how the day page orders
// what it shows. Ported from the web app's schedule.test.mjs and day.test.mjs, plus the
// carry-over rules, which the web app only tested in a browser.

private func key(_ y: Int, _ m: Int, _ d: Int) -> DateKey { Dates.key(year: y, month: m, day: d) }
/// The first date on or after `from` that falls on weekday `want`.
private func next(_ from: DateKey, _ want: Int) -> DateKey {
    var d = from
    while Dates.weekday(d) != want { d = Dates.addDays(d, 1) }
    return d
}

@Suite("When a repeating task falls")
struct ScheduleTests {
    @Test func weekly() {
        let mwf = RepeatingTask(id: "r", name: "x", freq: "weekly", days: [1, 3, 5], createdDate: "2020-01-01")
        #expect((0...6).allSatisfy { mwf.repeats(on: next("2026-11-01", $0)) == [1, 3, 5].contains($0) })
        let legacy = RepeatingTask(id: "r", name: "x", days: [2], createdDate: "2020-01-01")
        #expect(legacy.repeats(on: next("2026-11-01", 2)) && !legacy.repeats(on: next("2026-11-01", 1)), "an absent freq means weekly")
        let any = RepeatingTask(id: "r", name: "x", freq: "weekly", days: [], createdDate: "2020-01-01")
        #expect((0...6).allSatisfy { any.repeats(on: next("2026-11-01", $0)) }, "no days at all means every day")
    }

    @Test func itsDates() {
        let daily = RepeatingTask(id: "r", name: "x", days: Schedule.allDays, createdDate: "2026-11-10", endDate: "2026-11-20")
        #expect(!daily.repeats(on: "2026-11-09") && daily.repeats(on: "2026-11-10"))
        #expect(daily.repeats(on: "2026-11-20") && !daily.repeats(on: "2026-11-21"), "up to and including its end")
        var open = daily; open.endDate = nil
        #expect(open.repeats(on: "2031-06-01"), "no end date means it keeps going")
    }

    // A date the month does not have falls back to its last day.
    @Test func monthlyAndTheShortMonths() {
        let on = { (n: Int) in RepeatingTask(id: "r", name: "x", freq: "monthly", monthDays: [n], createdDate: "2020-01-01") }
        #expect(on(15).repeats(on: "2026-11-15") && !on(15).repeats(on: "2026-11-14"))
        #expect(on(31).repeats(on: "2026-11-30") && !on(31).repeats(on: "2026-11-29"), "the 31st on the 30th of a thirty-day month")
        #expect(on(31).repeats(on: "2026-02-28") && on(30).repeats(on: "2026-02-28") && on(29).repeats(on: "2026-02-28"))
        #expect(on(29).repeats(on: "2028-02-29") && !on(29).repeats(on: "2028-02-28"), "a leap year has its 29th")
        #expect(!on(31).repeats(on: "2026-12-30") && on(31).repeats(on: "2026-12-31"), "a month that has the date does not clamp")

        var misses: [String] = []
        for n in Schedule.monthDays {
            for m in 1...12 {
                let last = Dates.daysInMonth(key(2026, m, 1))
                let hits = (1...last).filter { on(n).repeats(on: key(2026, m, $0)) }.count
                if hits != 1 { misses.append("\(n) in \(m): \(hits)") }
            }
        }
        #expect(misses.isEmpty, "every date of the month happens exactly once in every month: \(misses)")
        let none = RepeatingTask(id: "r", name: "x", freq: "monthly", monthDays: [], createdDate: "2020-01-01")
        #expect(none.repeats(on: "2026-11-01") && none.monthDaysOrFirst == [1], "an empty date list means the 1st")
    }

    @Test func theSmallThings() {
        #expect(Schedule.sameTaskName("  Laundry ", "laundry") && !Schedule.sameTaskName("Laundry", "Laundry day"))
        #expect(Schedule.sameTaskName(nil, nil) && Schedule.sameTaskName("", nil))
        #expect(Schedule.weekdayOrder.first == 1 && Schedule.weekdayOrder.last == 0, "the week starts on Monday")
        #expect(Dates.startOfWeek("2026-11-29") == "2026-11-23", "a Sunday belongs to the week before")
        // The week strip's arrows: on to a Monday, back to a Sunday, or today in today's week.
        #expect(Dates.weekJump("2026-12-13", by: 1, today: "2026-12-13") == "2026-12-14", "Sunday on: the next Monday")
        #expect(Dates.weekJump("2026-12-16", by: 1, today: "2026-12-13") == "2026-12-21")
        #expect(Dates.weekJump("2026-12-16", by: -1, today: "2026-12-13") == "2026-12-13", "back into today's week: today")
        #expect(Dates.weekJump("2026-12-02", by: -1, today: "2026-12-13") == "2026-11-29", "back: that week's Sunday")
        #expect(Dates.weekJump("2026-12-28", by: -1, today: "2026-12-28") == "2026-12-27", "Monday back: the day before")
        #expect(Dates.weekJump("2026-12-09", by: 1, today: "2026-12-28") == "2026-12-14")
    }

    // A pet's spot, gait and blink all come from its id. Ids a character apart, as two
    // bought in the same minute are, must not give seeds a few bits apart.
    @Test func seedsAreStableAndSpread() {
        #expect(Seeds.fromId("m3k9x2abc") == Seeds.fromId("m3k9x2abc"))
        let neighbours = "abcdefghij".map { Seeds.fromId("mi4k2x1\($0)") }
        var closest = 32
        for (i, a) in neighbours.enumerated() { for b in neighbours[(i + 1)...] { closest = min(closest, (a ^ b).nonzeroBitCount) } }
        #expect(closest >= 6, "closest pair differs in \(closest) bits")
        let s = Seeds.fromId("pet")
        #expect(Set((0...8).map { Seeds.at(s, $0) }).count == 9, "each quantity re-mixes on its own")
    }
}

@Suite("Where a task lives")
struct TaskLogTests {
    let today = "2026-11-18"

    // A keep-until-complete task moves forward until it is done, then stays where it was done.
    @Test func aCarriedTaskLivesOnOneDay() {
        let yesterday = Dates.addDays(today, -1)
        let carried = OneOffTask(id: "c1", name: "Return book", carryOver: true)
        var log = TaskLog(days: [yesterday: Day(oneOff: [carried])], recurring: [], today: today)
        #expect(log.tasks(on: today).map(\.id) == ["c1"], "unfinished, it is on today")
        #expect(log.tasks(on: today).first?.carriedFrom == yesterday, "saying where it came from")
        #expect(log.tasks(on: yesterday).isEmpty, "and not on the day it was stored on")

        log = TaskLog(days: [yesterday: Day(oneOff: [carried]), today: Day(completed: ["c1": true])], recurring: [], today: today)
        let tomorrow = Dates.addDays(today, 1)
        let after = TaskLog(days: log.days, recurring: [], today: tomorrow)
        #expect(after.tasks(on: today).map(\.id) == ["c1"], "done, it stays on the day it was done")
        #expect(after.tasks(on: tomorrow).isEmpty, "rather than following you")
    }

    @Test func aTaskPlannedAheadWaitsForItsDay() {
        let tuesday = Dates.addDays(today, 6)
        let log = TaskLog(days: [tuesday: Day(oneOff: [OneOffTask(id: "p", name: "Pack", carryOver: true)])], recurring: [], today: today)
        #expect(log.tasks(on: today).isEmpty, "it is not dragged onto today")
        #expect(log.tasks(on: tuesday).map(\.id) == ["p"])
    }

    @Test func aSkippedRepeatIsGoneForThatDayOnly() {
        let r = RepeatingTask(id: "r1", name: "Water", createdDate: "2026-01-01")
        let log = TaskLog(days: [today: Day(removedRecurring: ["r1"])], recurring: [r], today: today)
        #expect(log.tasks(on: today).isEmpty)
        #expect(log.tasks(on: Dates.addDays(today, 1)).map(\.id) == ["r1"])
    }

    // A goal is achievable once nothing under it is outstanding — and a carried task is
    // ticked on its home day, not where it is stored.
    @Test func stepsCompleteReadsCarriedTasksAtHome() {
        let yesterday = Dates.addDays(today, -1)
        let goal = Goal(id: "g1", name: "Move", kind: "project")
        let carried = OneOffTask(id: "c1", name: "Book van", goalId: "g1", carryOver: true)
        let open = TaskLog(days: [yesterday: Day(oneOff: [carried])], recurring: [], today: today)
        #expect(!open.canAchieve(goal))
        let done = TaskLog(days: [yesterday: Day(oneOff: [carried]), today: Day(completed: ["c1": true])], recurring: [], today: today)
        #expect(done.canAchieve(goal), "ticked on its home day, the goal is ready")
        let running = TaskLog(days: done.days, recurring: [RepeatingTask(id: "r", name: "x", goalId: "g1")], today: today)
        #expect(!running.canAchieve(goal), "a repeat still running is outstanding")
        #expect(TaskLog(days: [:], recurring: [], today: today).canAchieve(goal), "a goal with no tasks is complete")
        var achieved = goal; achieved.achievedDate = today
        #expect(!done.canAchieve(achieved) && !done.canAchieve(Goal(id: "g1", name: "Move")), "only an unachieved project")
    }
}

@Suite("The day page")
struct DayViewTests {
    let home = Goal(id: "g1", name: "Home")
    let work = Goal(id: "g2", name: "Work")
    func task(_ id: String, time: String? = nil, goal: String? = nil) -> TaskInstance {
        TaskLog(days: ["d": Day(oneOff: [OneOffTask(id: id, name: id, time: time, goalId: goal)])], recurring: [], today: "d").tasks(on: "d")[0]
    }

    @Test func timedFirstThenEachGoalThenOthers() {
        let tasks = [task("late", time: "18:00", goal: "g2"), task("w1", goal: "g2"), task("h1", goal: "g1"),
                     task("early", time: "07:00"), task("h2", goal: "g1"), task("loose"), task("orphan", goal: "deleted")]
        let v = DayView(tasks: tasks, completed: [:], goals: [home, work], filter: nil)
        #expect(v.sections.map(\.kind) == [.timed, .goal(home), .goal(work), .others])
        #expect(v.sections[0].tasks.map(\.id) == ["early", "late"], "in time order whatever the goal")
        #expect(v.sections[1].tasks.map(\.id) == ["h1", "h2"], "in the order they were added")
        #expect(v.sections[3].tasks.map(\.id) == ["loose", "orphan"], "others holds a task whose goal was deleted")
    }

    @Test func doneSinksWithinItsSection() {
        let tasks = [task("a", goal: "g1"), task("b", goal: "g1"), task("c", goal: "g1")]
        #expect(DayView(tasks: tasks, completed: ["a": true], goals: [home], filter: nil).sections[0].tasks.map(\.id) == ["b", "c", "a"])
        #expect(DayView(tasks: tasks, completed: ["a": false], goals: [home], filter: nil).sections[0].tasks.map(\.id) == ["a", "b", "c"],
                "an untick written as false is not done")
        let timed = [task("x", time: "08:00"), task("y", time: "09:00")]
        #expect(DayView(tasks: timed, completed: ["x": true], goals: [], filter: nil).sections[0].tasks.map(\.id) == ["y", "x"])
    }

    @Test func aTaskJustTickedOrUntickedHoldsItsPlaceForAMoment() {
        let tasks = [task("a", goal: "g1"), task("b", goal: "g1"), task("c", goal: "g1")]
        let ticked = DayView(tasks: tasks, completed: ["a": true], goals: [home], filter: nil, holding: ["a": false])
        #expect(ticked.sections[0].tasks.map(\.id) == ["a", "b", "c"], "still where it was")
        #expect(ticked.done == 1, "but counted as done")
        let unticked = DayView(tasks: tasks, completed: ["c": true], goals: [home], filter: nil, holding: ["a": true])
        #expect(unticked.sections[0].tasks.map(\.id) == ["b", "a", "c"], "an untick waits down with the done ones")
        let timed = [task("x", time: "08:00"), task("y", time: "09:00")]
        #expect(DayView(tasks: timed, completed: ["x": true], goals: [], filter: nil, holding: ["x": false]).sections[0].tasks.map(\.id) == ["x", "y"])
    }

    @Test func theFilterAndTheCounts() {
        let tasks = [task("h1", goal: "g1"), task("h2", goal: "g1"), task("w1", goal: "g2"), task("loose"), task("orphan", goal: "deleted")]
        let done: [String: Bool] = ["h1": true, "loose": true]
        let all = DayView(tasks: tasks, completed: done, goals: [home, work], filter: nil)
        #expect(all.tasks.count == 5 && all.done == 2)
        let homeOnly = DayView(tasks: tasks, completed: done, goals: [home, work], filter: .goal("g1"))
        #expect(homeOnly.tasks.map(\.id) == ["h1", "h2"] && homeOnly.done == 1, "the bar follows the filter")
        #expect(homeOnly.perGoal["g1"] == .init(done: 1, total: 2) && homeOnly.perGoal["g2"]?.total == 1, "the pills count the whole day")
        // Narrower than the Others section: a task naming a deleted goal still has an id.
        #expect(DayView(tasks: tasks, completed: done, goals: [home, work], filter: .noGoal).tasks.map(\.id) == ["loose"])
        #expect(all.perGoal["deleted"]?.total == 1, "a deleted goal's task counts under its own id")
        #expect(!all.isFinished && DayView(tasks: [task("a")], completed: ["a": true], goals: [], filter: nil).isFinished)
    }

    @Test func goalColours() {
        let goals = [Goal(id: "a", name: ""), Goal(id: "b", name: ""), Goal(id: "c", name: "", colorSlot: 0)]
        #expect(Goals.colorIndex(of: goals[1], in: goals) == 1, "a goal's colour is its place in the list")
        #expect(Goals.colorIndex(of: goals[2], in: goals) == 0, "unless it was cycled by hand")
        #expect(Goals.colorIndex(of: nil, in: goals) == nil, "no goal is muted")
        #expect(Goals.colorIndex(of: Goal(id: "x", name: "", colorSlot: 5), in: goals) == 0, "a sixth wraps round")
        #expect(Goals.colorIndex(of: Goal(id: "x", name: "", colorSlot: -1), in: goals) == 4)
        #expect(Goals.nextColorSlot(of: goals[1], in: goals) == 2)
    }

    @Test func aNewCategoryGetsTheLeastUsedOfEightColoursAndOldOnesAreWrittenDown() throws {
        // A colour written as `color` counts in eights; an old one keeps counting in fives.
        #expect(Goals.colorIndex(of: Goal(id: "x", name: "", color: 7), in: []) == 7)
        #expect(Goals.colorIndex(of: Goal(id: "x", name: "", colorSlot: 7), in: []) == 2, "an old slot still wraps in fives")
        #expect(Goals.colorIndex(of: Goal(id: "x", name: "", colorSlot: 2, color: 5), in: []) == 5, "color wins")
        let goals = [Goal(id: "a", name: "", color: 0), Goal(id: "b", name: "", color: 2), Goal(id: "m", name: "", kind: "project", color: 1)]
        #expect(Goals.freshColor(goals) == 1, "missions don't count; the first free one")
        let eight = (0..<8).map { Goal(id: "c\($0)", name: "", color: $0) }
        #expect(Goals.freshColor(eight) == 0, "all used once: the first again")
        #expect(Goals.freshColor(eight + [Goal(id: "c8", name: "", color: 0)]) == 1, "then the next least used")
        #expect(Goals.freshColor([Goal(id: "old", name: "", achievedDate: "2026-01-01", color: 0)]) == 0, "an achieved category frees its colour")
        let old = [Goal(id: "a", name: ""), Goal(id: "m", name: "", kind: "project"), Goal(id: "b", name: "", colorSlot: 6), Goal(id: "c", name: "", color: 4)]
        let written = Goals.unwritten(old)
        #expect(written == [Goal(id: "a", name: "", color: 0), Goal(id: "b", name: "", colorSlot: 6, color: 1)])
        let after = [written[0], old[1], written[1], old[3]]
        #expect(old.map { Goals.colorIndex(of: $0, in: old) } == after.map { Goals.colorIndex(of: $0, in: after) }, "nobody's colour changes")
        #expect(Goals.unwritten(after).isEmpty, "once")
        let round = try JSONDecoder().decode(Goal.self, from: JSONEncoder().encode(Goal(id: "a", name: "", color: 3)))
        #expect(round == Goal(id: "a", name: "", color: 3))
    }
}

@Suite("Reading stored data forgivingly")
struct ForgivingReadTests {
    // A field of the wrong type costs that field, not the whole record.
    @Test func oddFieldsAreReadForgivingly() throws {
        let json = #"""
        {"2026-11-01": {"oneOff": [{"id": "a", "name": "Read", "time": "", "goalId": null, "carryOver": 1},
                                    {"name": "no id"}, 7],
                        "completed": {"a": true, "b": "yes", "c": 0, "d": null},
                        "removedRecurring": ["r1", 5]},
         "2026-11-02": {"completed": {"x": true}}}
        """#
        let days = try JSONDecoder().decode([String: Day].self, from: Data(json.utf8))
        let d = try #require(days["2026-11-01"])
        #expect(d.oneOff.map(\.id) == ["a"], "a task with no id, and a non-task, are dropped")
        #expect(d.oneOff[0].time == nil && d.oneOff[0].carryOver, "an empty time is no time; a truthy flag is set")
        #expect(d.completed == ["a": true, "b": true, "c": false, "d": false], "ticks read as the prototype read them")
        #expect(d.removedRecurring == ["r1"])
        #expect(days["2026-11-02"]?.oneOff.isEmpty == true, "a day with only ticks still reads")
    }
}
