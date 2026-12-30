import Foundation
import Testing
@testable import HatcheryCore

// What the pet on the Progress tab reports (Recap.swift). The Android app has the same cases
// (core/.../RecapTests.kt).

private let today: DateKey = "2026-12-24" // a Thursday
private func day(_ n: Int) -> DateKey { Dates.addDays(today, n) }

private func recap(_ days: [DateKey: Day], _ kind: Period.Kind = .week, offset: Int = 0, recurring: [RepeatingTask] = [],
                   goals: [Goal] = [], undated: [UndatedTask] = [], game: Game = Game()) -> Recap {
    Recap(period: Period(kind, offset: offset, today: today), log: TaskLog(days: days, recurring: recurring, today: today),
          goals: goals, presets: [], undated: undated, game: game)
}

/// A day with `n` one-off tasks ticked on it.
private func ticked(_ date: DateKey, _ n: Int, goal: String? = nil) -> (DateKey, Day) {
    let tasks = (0 ..< n).map { OneOffTask(id: "\(date)-\($0)", name: "Task \($0)", goalId: goal) }
    return (date, Day(oneOff: tasks, completed: Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, true) })))
}

private func log(_ days: (DateKey, Day)...) -> [DateKey: Day] { Dictionary(uniqueKeysWithValues: days) }

@Suite("Progress: the period")
struct PeriodTests {
    @Test func aWeekRunsFromMondayAndStopsAtToday() {
        let p = Period(.week, offset: 0, today: today)
        #expect([p.start, p.last, p.end] == ["2026-12-21", today, "2026-12-27"])
        #expect(p.isCurrent)
        #expect(p.before == ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17"], "as far as this one has got")
        let past = Period(.week, offset: -1, today: today)
        #expect([past.start, past.last, past.end] == ["2026-12-14", "2026-12-20", "2026-12-20"])
        #expect(!past.isCurrent)
        #expect(past.before.count == 7)
    }

    @Test func aMonthCrossesTheYear() {
        let p = Period(.month, offset: -12, today: "2026-01-31")
        #expect([p.start, p.end] == ["2025-01-01", "2025-01-31"])
        #expect(p.before.first == "2024-12-01")
        let march = Period(.month, offset: 0, today: "2026-03-31")
        #expect(march.before.count == 28, "February has no 31st")
    }
}

@Suite("Progress: what the pet reports")
struct RecapTests {
    @Test func moreIsOnlySaidWhenItIs() {
        #expect(recap(log(ticked(day(-1), 5), ticked(day(-8), 2))).more == 3)
        #expect(recap(log(ticked(day(-1), 2), ticked(day(-8), 5))).more == nil, "fewer is not mentioned")
        #expect(recap(log(ticked(day(-1), 2))).more == nil, "nothing to compare with")
        #expect(recap(log(ticked(day(-1), 2), ticked(day(-5), 9))).more == nil, "last Saturday is later than this week has got")
    }

    @Test func theBusiestDayIsOneDay() {
        #expect(recap(log(ticked(day(-2), 4), ticked(day(-1), 3))).busiest == Recap.Busiest(date: day(-2), count: 4))
        #expect(recap(log(ticked(day(-2), 4), ticked(day(-1), 4))).busiest == nil)
        #expect(recap(log(ticked(day(-2), 2), ticked(day(-1), 1))).busiest == nil)
    }

    @Test func missionsFinishedInThePeriodAreCelebrated() {
        let goals = [Goal(id: "b", name: "Renew passport", kind: "project", achievedDate: day(0)),
                     Goal(id: "a", name: "Plant the bulbs", kind: "project", achievedDate: day(-1)),
                     Goal(id: "c", name: "Old", kind: "project", achievedDate: day(-10)),
                     Goal(id: "d", name: "Repaint the hall", kind: "project"),
                     Goal(id: "e", name: "Empty", kind: "project")]
        let days = log(ticked(day(-10), 2, goal: "c"), ticked(day(-1), 4, goal: "a"), ticked(day(0), 1, goal: "b"),
                       ticked(day(-9), 1, goal: "d"))
        let undated = [UndatedTask(id: "u", name: "Buy paint", goalId: "d")]
        let week = recap(days, goals: goals, undated: undated)
        #expect(week.finished.map(\.goal.id) == ["a", "b"])
        #expect(week.finished.first?.done == 4)
        #expect(week.missions.map(\.goal.id) == ["b", "a", "d"], "worked on, or still open; nothing in it, nothing to show")
        #expect(week.missions.last.map { [$0.done, $0.total] } == [1, 2])

        let earlier = recap(days, offset: -1, goals: goals, undated: undated)
        #expect(earlier.finished.map(\.goal.id) == ["c"])
        #expect(earlier.missions.map(\.goal.id) == ["c", "d"], "as things stood then")
    }

    @Test func aLongestStreakIsNewsTheWeekItIsReached() {
        // Three days in early December, then every day from the 19th.
        var days = log(ticked("2026-12-01", 1), ticked("2026-12-02", 1), ticked("2026-12-03", 1))
        for n in -5 ... 0 { days[day(n)] = ticked(day(n), 1).1 }
        #expect(recap(days).record == Recap.Record(days: 6, was: 3))
        #expect(recap(days, offset: -1).record == nil, "two days in, last week")

        // Passed the week before: this week only carries it on.
        for n in -9 ... -6 { days[day(n)] = ticked(day(n), 1).1 }
        #expect(recap(days).record == nil)
        #expect(recap(days, offset: -1).record == Recap.Record(days: 6, was: 3))
        #expect(recap(days, .month).record == Recap.Record(days: 10, was: 3))
    }

    @Test func aFirstStreakIsNoRecord() {
        #expect(recap(log(ticked(day(-2), 1), ticked(day(-1), 1), ticked(day(0), 1))).record == nil)
    }

    @Test func aDayFillsWithWhatWasDoneOnIt() {
        let all = Schedule.allDays
        let run = RepeatingTask(id: "run", name: "Run", freq: "weekly", days: [1, 3], createdDate: day(-20))
        let water = RepeatingTask(id: "water", name: "Water", freq: "weekly", days: all, createdDate: day(-20))
        let read = RepeatingTask(id: "read", name: "Read", freq: "weekly", days: [4], createdDate: day(-20))
        let days = [day(-3): Day(completed: ["run": true, "water": true]), day(-2): Day(completed: ["water": true]),
                    day(-1): Day(completed: ["run": true, "water": true]), day(0): Day(completed: ["read": true])]
        let r = recap(days, recurring: [run, water, read])
        #expect(r.days == [Recap.DayFill(date: day(-3), done: 2, total: 2), Recap.DayFill(date: day(-2), done: 1, total: 1),
                           Recap.DayFill(date: day(-1), done: 2, total: 2), Recap.DayFill(date: day(0), done: 1, total: 2)],
                "today has water to go; days to come have not come")
        #expect(r.days.map(\.isFull) == [true, true, true, false])
        let oneOffs = recap(log(ticked(day(-2), 3)), recurring: [water]).days
        #expect(oneOffs[1] == Recap.DayFill(date: day(-2), done: 3, total: 4), "a one-off adds, and a missed repeat is still missed")
        #expect(recap([:]).days.map(\.isFull) == [false, false, false, false], "nothing to do is not everything done")
        #expect(r.percent == 86, "6 of 7")
        #expect(r.ticked == 6)
        #expect(r.report.others?.repeats.first { $0.id == "run" }?.dates == [day(-3), day(-1)])
        #expect(!r.offersToday)
    }

    @Test func aSlowWeekOffersToday() {
        let water = RepeatingTask(id: "water", name: "Water", freq: "weekly", days: Schedule.allDays, createdDate: day(-20))
        #expect(recap([:], recurring: [water]).offersToday)
        #expect(!recap([:], .month, recurring: [water]).offersToday, "a month is not turned round today")
        #expect(!recap([:], offset: -1, recurring: [water]).offersToday, "last week is over")
        #expect(!recap([:]).offersToday, "nothing left today to offer")
        #expect(!recap([day(0): Day(completed: ["water": true])], recurring: [water]).offersToday, "today is done")
    }

    @Test func starsAreCountedOnTheirDays() {
        let game = Game(claims: [day(-1): [1, 3], day(0): [1], day(-9): [1, 3, 5]], bonus: [day(-1), day(-8)],
                        missionChests: ["m": 2, "old": 5])
        let goals = [Goal(id: "m", name: "M", kind: "project", achievedDate: day(-1)),
                     Goal(id: "old", name: "Old", kind: "project", achievedDate: day(-40))]
        #expect(recap([:], goals: goals, game: game).stars == 1 + 2 + 1 + 1 + 2)
        #expect(recap([:], .month, goals: goals, game: game).stars == 7 + 5 + 1)
    }
}
