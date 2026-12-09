import Foundation
import Testing
@testable import HatcheryCore

// The don't-forget extras (MissionExtras.swift). The Android app has the same cases
// (core/.../MissionExtrasTests.kt).

private let today: DateKey = "2026-12-05" // a Saturday
private func day(_ n: Int) -> DateKey { Dates.addDays(today, n) }
private func log(_ days: [DateKey: Day]) -> TaskLog { TaskLog(days: days, recurring: [], today: today) }

@Suite("Missions: the mission chest")
struct MissionChestRewardTests {
    let game = Game(missionsFrom: day(-10))

    func days(doneOf mission: String, _ n: Int) -> [DateKey: Day] {
        let tasks = (0 ..< n).map { OneOffTask(id: "\(mission)-\($0)", name: "Step \($0)", goalId: mission, addedOn: day(-8)) }
        return [day(-2): Day(oneOff: tasks, completed: Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, true) }))]
    }

    @Test func anAchievedMissionHasAChestScaledByItsTasks() {
        let m = Goal(id: "m", name: "Move flat", kind: "project", achievedDate: day(-1))
        let chests = Missions.chestsWaiting(goals: [m], log: log(days(doneOf: "m", 7)), undated: [], game: game)
        #expect(chests == [MissionChest(missionId: "m", name: "Move flat", tasks: 7, stars: 2, started: day(-8))])
    }

    @Test func noChestBeforeItIsAchievedOrWithNothingDone() {
        let open = Goal(id: "m", name: "M", kind: "project")
        #expect(Missions.chestsWaiting(goals: [open], log: log(days(doneOf: "m", 3)), undated: [], game: game).isEmpty)
        let empty = Goal(id: "m", name: "M", kind: "project", achievedDate: day(-1))
        #expect(Missions.chestsWaiting(goals: [empty], log: log([:]), undated: [], game: game).isEmpty)
    }

    @Test func goalsAchievedBeforeMissionsPayNothingMore() {
        let old = Goal(id: "m", name: "M", kind: "project", achievedDate: day(-20))
        #expect(Missions.chestsWaiting(goals: [old], log: log(days(doneOf: "m", 3)), undated: [], game: game).isEmpty)
        #expect(Missions.chestsWaiting(goals: [old], log: log(days(doneOf: "m", 3)), undated: [], game: Game()).isEmpty)
    }

    @Test func collectingPaysOnceAndAddsToTheStars() throws {
        let m = Goal(id: "m", name: "M", kind: "project", achievedDate: day(-1))
        let chest = try #require(Missions.chestsWaiting(goals: [m], log: log(days(doneOf: "m", 20)), undated: [], game: game).first)
        #expect(chest.stars == Missions.chestMax)
        let paid = try #require(game.claimingMissionChest(chest))
        #expect(paid.questStars == game.questStars + 5)
        #expect(paid.claimingMissionChest(chest) == nil)
        #expect(Missions.chestsWaiting(goals: [m], log: log(days(doneOf: "m", 20)), undated: [], game: paid).isEmpty)
    }

    @Test func aCollectedChestIsKeptAndMergedByTheMost() throws {
        var a = game; a.missionChests = ["m": 2]
        var b = game; b.missionChests = ["m": 3, "n": 1]
        let back = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(b))
        #expect(back.missionChests == ["m": 3, "n": 1])
        let odd = try JSONDecoder().decode(Game.self, from: Data(#"{"missionChests":{"m":9,"n":"x","o":2,"":1}}"#.utf8))
        #expect(odd.missionChests == ["o": 2])
        #expect(a.combining(b).missionChests == ["m": 3, "n": 1])
    }
}

@Suite("Missions: reminders")
struct MissionReminderTests {
    let mission = Goal(id: "m", name: "Move flat", kind: "project", deadline: day(5))

    @Test func aTaskDueTodayIsRemindedThisMorningOrNotAtAll() {
        let u = UndatedTask(id: "u", name: "Cancel broadband", deadline: today)
        #expect(Reminders.nextDeadline(log: log([:]), undated: [u], goals: [], hour: 8)
            == Reminders.Deadline(day: today, tasks: ["Cancel broadband"], missions: []))
        #expect(Reminders.nextDeadline(log: log([:]), undated: [u], goals: [], hour: 10) == nil)
    }

    @Test func aTaskTakesItsMissionsDeadlineAndADoneOneIsLeftOut() {
        let waiting = UndatedTask(id: "u", name: "Book van", goalId: "m")
        let planned = OneOffTask(id: "t", name: "Pack books", goalId: "m")
        let ticked = OneOffTask(id: "d", name: "Find flat", goalId: "m")
        let days = [day(1): Day(oneOff: [planned]), day(-1): Day(oneOff: [ticked], completed: ["d": true])]
        let next = Reminders.nextDeadline(log: log(days), undated: [waiting], goals: [mission], hour: 12)
        // Three days before the mission's, it is mentioned with what is left; on the day, its tasks.
        #expect(next == Reminders.Deadline(day: day(2), tasks: [], missions: [Reminders.DueMission(name: "Move flat", deadline: day(5), left: 2)]))
    }

    @Test func anAchievedOrFinishedMissionIsNotMentioned() {
        var achieved = mission; achieved.achievedDate = today
        #expect(Reminders.nextDeadline(log: log([:]), undated: [UndatedTask(id: "u", name: "x", goalId: "m", deadline: day(4))],
                                       goals: [achieved], hour: 12)?.day == day(4))
        #expect(Reminders.nextDeadline(log: log([:]), undated: [], goals: [mission], hour: 12) == nil)
    }

    @Test func sundayEveningIsTheNextOne() {
        #expect(Reminders.nextSunday(today: today, hour: 9) == day(1))
        #expect(Reminders.nextSunday(today: day(1), hour: 17) == day(1))
        #expect(Reminders.nextSunday(today: day(1), hour: 18) == day(8))
    }
}

@Suite("Missions: the soonest-due badge")
struct MissionSoonestDueTests {
    let mission = Goal(id: "m", name: "Move flat", kind: "project", deadline: day(20))

    @Test func countsTheTasksDueSoonestWithinAWeek() {
        let undated = [
            UndatedTask(id: "a", name: "Van", goalId: "m", deadline: day(4)),
            UndatedTask(id: "b", name: "Keys", goalId: "m", deadline: day(4)),
            UndatedTask(id: "c", name: "Boxes", goalId: "m", deadline: day(6)),
        ]
        let r = Missions.soonestDue("m", log: log([:]), undated: undated, goals: [mission])
        #expect(r?.count == 2 && r?.deadline == day(4))
    }

    @Test func nothingFarOffDoneOrOnlyTheMissionsOwnDeadline() {
        #expect(Missions.soonestDue("m", log: log([:]), undated: [UndatedTask(id: "a", name: "x", goalId: "m", deadline: day(9))], goals: [mission]) == nil)
        let ticked = [day(-1): Day(oneOff: [OneOffTask(id: "t", name: "x", goalId: "m", deadline: day(2))], completed: ["t": true])]
        #expect(Missions.soonestDue("m", log: log(ticked), undated: [], goals: [mission]) == nil)
        var close = mission; close.deadline = day(3)
        #expect(Missions.soonestDue("m", log: log([:]), undated: [UndatedTask(id: "a", name: "x", goalId: "m")], goals: [close]) == nil)
    }

    @Test func anOverdueTaskCountsToo() {
        let r = Missions.soonestDue("m", log: log([:]), undated: [UndatedTask(id: "a", name: "x", goalId: "m", deadline: day(-2))], goals: [mission])
        #expect(r?.count == 1 && r?.deadline == day(-2))
    }
}
