import Foundation
import Testing
@testable import HatcheryCore

// Missions, Someday and deadlines (Missions.swift). The Android app has the same cases
// (core/.../MissionsTests.kt).

private let today: DateKey = "2026-12-05"
private func day(_ n: Int) -> DateKey { Dates.addDays(today, n) }

private let home = Goal(id: "home", name: "Home")
private let move = Goal(id: "move", name: "Move flat", kind: "project", parentId: "home", deadline: day(15))
private let trip = Goal(id: "trip", name: "Japan trip", kind: "project")
private let done = Goal(id: "done", name: "Old mission", kind: "project", achievedDate: day(-30))
private let goals = [home, move, trip, done]

private func log(_ days: [DateKey: Day], today t: DateKey = today) -> TaskLog { TaskLog(days: days, recurring: [], today: t) }

@Suite("Missions: what is stored")
struct MissionRecordTests {
    @Test func aTaskFromBeforeMissionsIsWrittenAsItWas() throws {
        let json = try JSONEncoder().encode(OneOffTask(id: "t", name: "Milk", goalId: "home"))
        let keys = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any]).keys.sorted()
        #expect(keys == ["carryOver", "goalId", "id", "name"])
    }

    @Test func theNewFieldsReadBackAndOnlyWhenTheySaySomething() throws {
        let t = OneOffTask(id: "t", name: "Van", goalId: "move", deadline: day(3), addedOn: day(-9), fromList: true)
        let back = try JSONDecoder().decode(OneOffTask.self, from: JSONEncoder().encode(t))
        #expect(back == t)
        let odd = #"{"id":"t","name":"x","deadline":"","addedOn":5,"fromList":0}"#
        let lenient = try JSONDecoder().decode(OneOffTask.self, from: Data(odd.utf8))
        #expect(lenient.deadline == nil && lenient.addedOn == nil && !lenient.fromList)
    }

    @Test func aMissionKeepsItsCategoryAndDeadline() throws {
        let back = try JSONDecoder().decode(Goal.self, from: JSONEncoder().encode(move))
        #expect(back == move && back.isMission && !home.isMission)
        let old = try JSONDecoder().decode(Goal.self, from: Data(#"{"id":"g","name":"Home"}"#.utf8))
        #expect(old.parentId == nil && old.deadline == nil)
    }

    @Test func anUndatedTaskReadsForgivingly() throws {
        let t = try JSONDecoder().decode(UndatedTask.self, from: Data(#"{"id":"u","name":"Boxes","goalId":"","addedOn":"2026-12-01","missedOn":7}"#.utf8))
        #expect(t == UndatedTask(id: "u", name: "Boxes", addedOn: "2026-12-01"))
        #expect((try? JSONDecoder().decode(UndatedTask.self, from: Data(#"{"name":"no id"}"#.utf8))) == nil)
    }

    @Test func undatedTasksGoThroughTheCloudBackupsAndJoining() throws {
        let u = UndatedTask(id: "u", name: "Boxes", goalId: "move", deadline: day(2), addedOn: day(-4))
        let doc = Documents.undated(Positioned(u, at: 3))
        #expect(Documents.undated(id: "u", doc).map { ($0.value, $0.position) } ?? (u, -1) == (u, 3))

        // A copy left on the list when the task was planned: the day's wins.
        let planned = StoredTask(u.planned(on: today), on: today, at: 0)
        let snap = Snapshot(Records(tasks: [planned], undated: [Positioned(u, at: 0), Positioned(UndatedTask(id: "v", name: "Oven"), at: 1)]))
        #expect(snap.undated.map(\.id) == ["v"])

        let backup = Backup(Snapshot(Records(undated: [Positioned(u, at: 0)])), exportedAt: Date(timeIntervalSince1970: 0))
        let read = try #require(Backup.read(backup.data()))
        #expect(read.undated == [u])
        #expect(Backup(Snapshot.empty, exportedAt: Date()).undated == nil, "an old-shaped backup when there are none")

        let add = Records.joining(Records(undated: [Positioned(u, at: 0)]), into: Records(undated: [Positioned(UndatedTask(id: "w", name: "Bank"), at: 4)]),
                                  device: "d", now: Date())
        #expect(add.undated.map { ($0.value.id, $0.position) } .map { "\($0.0)@\($0.1)" } == ["u@5.0"])
    }

    @Test func planningTickingAndUnplanningKeepTheTask() {
        let u = UndatedTask(id: "u", name: "Boxes", goalId: "move", deadline: day(2), addedOn: day(-4))
        let p = u.planned(on: day(1))
        #expect(p == OneOffTask(id: "u", name: "Boxes", goalId: "move", deadline: day(2), addedOn: day(-4)))
        #expect(u.doneFromList(today: today).fromList)
        #expect(p.unplanned(today: today) == u)
        let fresh = UndatedTask(id: "f", name: "New").planned(on: today)
        #expect(fresh.addedOn == today, "a task never on a list before waits from the day it was planned")
    }
}

@Suite("Missions: the chest and keep-until-complete")
struct MissionChestTests {
    @Test func aCarriedTaskCountsForTheChestOnlyOnItsOwnDay() {
        let parcel = OneOffTask(id: "p", name: "Post the parcel", carryOver: true)
        let days = [day(-2): Day(oneOff: [parcel]), today: Day(oneOff: [OneOffTask(id: "a", name: "A")])]
        let onItsDay = log(days, today: day(-2)).tasks(on: day(-2))
        #expect(Quest.chestTasks(onItsDay).map(\.id) == ["p"])
        let now = log(days).tasks(on: today)
        #expect(now.map(\.id).sorted() == ["a", "p"], "still shown, carried")
        #expect(Quest.chestTasks(now).map(\.id) == ["a"], "but not one of today's for the chest")
    }

    @Test func aTaskTickedFromAListCountsNeitherWay() {
        let ticked = OneOffTask(id: "x", name: "Boxes", fromList: true)
        let tasks = log([today: Day(oneOff: [ticked], completed: ["x": true])]).tasks(on: today)
        #expect(tasks.count == 1 && Quest.chestTasks(tasks).isEmpty)
    }

    @Test func theNudgeComesAfterAWeek() {
        #expect(!Missions.needsNudge(carriedFrom: day(-6), on: today))
        #expect(Missions.needsNudge(carriedFrom: day(-7), on: today))
    }

    @Test func theMissionChestPaysAStarPerThreeTasks() {
        #expect([0, 1, 2, 3, 5, 6, 9, 15, 40].map { Missions.chestStars(tasks: $0) } == [0, 1, 1, 1, 1, 2, 3, 5, 5])
    }
}

@Suite("Missions: what is waiting, and in what order")
struct MissionWaitingTests {
    @Test func aTasksDeadlineIsTheEarlierOfItsOwnAndItsMissions() {
        #expect(Missions.deadline(own: day(3), goalId: "move", goals: goals) == day(3))
        #expect(Missions.deadline(own: day(20), goalId: "move", goals: goals) == day(15))
        #expect(Missions.deadline(own: nil, goalId: "move", goals: goals) == day(15))
        #expect(Missions.deadline(own: nil, goalId: "home", goals: goals) == nil, "a category's has none")
        #expect(Missions.deadline(own: day(1), goalId: nil, goals: goals) == day(1))
    }

    @Test func whatGoesBackToTheListWhenItsDayPasses() {
        let missions = Missions.ids(goals)
        #expect(Missions.returnsWhenMissed(OneOffTask(id: "a", name: "", goalId: "move"), missions: missions))
        #expect(Missions.returnsWhenMissed(OneOffTask(id: "b", name: "", addedOn: day(-3)), missions: missions), "planned from Someday")
        #expect(!Missions.returnsWhenMissed(OneOffTask(id: "c", name: "", goalId: "home"), missions: missions), "a plain task stays on its day")
        #expect(!Missions.returnsWhenMissed(OneOffTask(id: "d", name: "", goalId: "move", carryOver: true), missions: missions),
                "keep-until-complete carries on instead")
    }

    @Test func theListHoldsUndatedTasksAndMissedOnes() {
        let days: [DateKey: Day] = [
            day(-4): Day(oneOff: [OneOffTask(id: "missed", name: "Pack", goalId: "move"),
                                  OneOffTask(id: "plain", name: "Milk", goalId: "home"),
                                  OneOffTask(id: "kept", name: "Parcel", goalId: "move", carryOver: true),
                                  OneOffTask(id: "did", name: "Agent", goalId: "move")],
                          completed: ["did": true]),
            today: Day(oneOff: [OneOffTask(id: "now", name: "Van", goalId: "move")]),
        ]
        let undated = [UndatedTask(id: "u", name: "Boxes", goalId: "move", addedOn: day(-1)),
                       UndatedTask(id: "s", name: "Bike light", addedOn: day(-21)),
                       UndatedTask(id: "old", name: "Left over", goalId: "done")]
        let items = Missions.waiting(undated: undated, log: log(days), goals: goals)
        #expect(Set(items.map(\.id)) == ["u", "s", "missed"], "not done, plain, kept, today's, or an achieved mission's")
        let missed = items.first { $0.id == "missed" }!
        #expect(missed.missedOn == day(-4) && missed.storedOn == day(-4) && missed.missionId == "move" && missed.deadline == day(15))
        let someday = items.first { $0.id == "s" }!
        #expect(someday.missionId == nil && someday.deadline == nil)
    }

    @Test func upNextPutsTheClosestDeadlineFirst() {
        func w(_ id: String, deadline: DateKey? = nil, added: DateKey? = nil, missed: DateKey? = nil, mission: String? = nil) -> Waiting {
            Waiting(id: id, name: id, goalId: mission, missionId: mission, deadline: deadline, addedOn: added, missedOn: missed)
        }
        let items = [
            w("waitedLong", added: day(-30)),
            w("due15", deadline: day(15), missed: day(-3)),
            w("overdue", deadline: day(-2)),
            w("missedNoDeadline", added: day(-2), missed: day(-1)),
            w("due3", deadline: day(3)),
            w("waitedShort", added: day(-2)),
        ]
        #expect(Missions.ordered(items, lastTicked: [:]).map(\.id)
                == ["overdue", "due3", "due15", "missedNoDeadline", "waitedLong", "waitedShort"])
        #expect(Missions.upNext(items, lastTicked: [:]).map(\.id) == ["overdue", "due3", "due15"])
        // A tie goes to the mission ticked least recently.
        let tied = [w("a", deadline: day(2), mission: "move"), w("b", deadline: day(2), mission: "trip")]
        #expect(Missions.ordered(tied, lastTicked: ["move": day(-1), "trip": day(-9)]).map(\.id) == ["b", "a"])
    }

    @Test func theLastTickOfEachMission() {
        let days: [DateKey: Day] = [
            day(-9): Day(oneOff: [OneOffTask(id: "a", name: "", goalId: "move")], completed: ["a": true]),
            day(-2): Day(oneOff: [OneOffTask(id: "b", name: "", goalId: "move"), OneOffTask(id: "c", name: "", goalId: "home")],
                         completed: ["b": true, "c": true]),
        ]
        #expect(Missions.lastTicked(log(days), goals: goals) == ["move": day(-2)])
    }

    @Test func planTodayTicksWhatIsDueSoon() {
        let items = [
            Waiting(id: "due4", name: "", deadline: day(4)), Waiting(id: "due5", name: "", deadline: day(5)),
            Waiting(id: "overdue", name: "", deadline: day(-1)), Waiting(id: "fresh", name: "", addedOn: day(-1)),
        ]
        let plan = Missions.planToday(items, lastTicked: [:], today: today)
        #expect(plan.show && plan.preticked == ["due4", "overdue"])
        #expect(plan.items.map(\.id) == ["overdue", "due4", "due5", "fresh"])
        #expect(!Missions.planToday([Waiting(id: "fresh", name: "", addedOn: day(-1))], lastTicked: [:], today: today).show,
                "nothing missed, due soon or waiting long")
        #expect(Missions.planToday([Waiting(id: "old", name: "", addedOn: day(-8))], lastTicked: [:], today: today).show)
    }
}

@Suite("Missions: marks, pace and quiet")
struct MissionMarkTests {
    @Test func howADeadlineReads() {
        #expect(Missions.mark(day(-1), today: today) == .overdue(day(-1)))
        #expect(Missions.mark(today, today: today) == .today)
        #expect(Missions.mark(day(3), today: today) == .soon(days: 3))
        #expect(Missions.mark(day(7), today: today) == .soon(days: 7))
        #expect(Missions.mark(day(8), today: today) == .later(day(8)))
    }

    @Test func waitingShowsAfterAWeek() {
        #expect(Missions.waited(since: day(-7), today: today) == nil)
        #expect(Missions.waited(since: day(-21), today: today) == 21)
        #expect(Missions.waited(since: nil, today: today) == nil)
    }

    @Test func thePaceToMakeIt() {
        #expect(Missions.pace(left: 7, deadline: day(15), today: today) == .everyDays(2), "16 days for 7 tasks")
        #expect(Missions.pace(left: 5, deadline: day(1), today: today) == .perDay(3))
        #expect(Missions.pace(left: 1, deadline: today, today: today) == .everyDays(1))
        #expect(Missions.pace(left: 2, deadline: day(-1), today: today) == .late)
        #expect(Missions.pace(left: 0, deadline: day(3), today: today) == nil)
    }

    @Test func aMissionGoesQuietAfterAWeekOfNothing() {
        let ticked = [day(-8): Day(oneOff: [OneOffTask(id: "a", name: "", goalId: "move")], completed: ["a": true])]
        #expect(Missions.isQuiet("move", log: log(ticked), undated: []))
        #expect(!Missions.isQuiet("move", log: log(ticked), undated: [UndatedTask(id: "u", name: "", goalId: "move", addedOn: day(-2))]),
                "something added lately")
        var planned = ticked
        planned[day(2)] = Day(oneOff: [OneOffTask(id: "b", name: "", goalId: "move")])
        #expect(!Missions.isQuiet("move", log: log(planned), undated: []), "something planned")
        #expect(!Missions.isQuiet("trip", log: log(ticked), undated: []), "nothing in it yet")
    }

    @Test func aMissionsProgressCountsItsWaitingTasks() {
        let days = [day(-3): Day(oneOff: [OneOffTask(id: "a", name: "", goalId: "move"), OneOffTask(id: "b", name: "", goalId: "move")],
                                 completed: ["a": true])]
        let p = Missions.progress("move", log: log(days), undated: [UndatedTask(id: "u", name: "", goalId: "move")])
        #expect(p.done == 1 && p.total == 3)
    }
}

@Suite("Missions: moving people's data over")
struct MissionConversionTests {
    let days: [DateKey: Day] = [
        "2026-11-20": Day(oneOff: [
            OneOffTask(id: "carried", name: "Cancel broadband", goalId: "move", carryOver: true),
            OneOffTask(id: "carriedDone", name: "Measure sofa", goalId: "move", carryOver: true),
            OneOffTask(id: "categoryCarried", name: "Parcel", goalId: "home", carryOver: true),
            OneOffTask(id: "dated", name: "Van", goalId: "move"),
        ]),
        "2026-11-25": Day(completed: ["carriedDone": true]),
    ]
    let presets = [Preset(id: "p1", name: "Order boxes", goalId: "move"), Preset(id: "p2", name: "Laundry", goalId: "home")]
    let repeats = [RepeatingTask(id: "r1", name: "Pack a box", goalId: "move"), RepeatingTask(id: "r2", name: "Run", goalId: "home")]

    @Test func achievableGoalsBecomeMissionsWithTheirTasksOnTheirLists() {
        let c = Missions.converting(days: days, recurring: repeats, presets: presets, goals: goals, today: today)
        #expect(c.removedTasks == [Missions.Removed(date: "2026-11-20", taskId: "carried")])
        #expect(c.undated == [UndatedTask(id: "carried", name: "Cancel broadband", goalId: "move", addedOn: "2026-11-20"),
                              UndatedTask(id: "p1", name: "Order boxes", goalId: "move", addedOn: today)])
        #expect(c.removedPresets == ["p1"])
        #expect(c.repeats.map(\.id) == ["r1"] && c.repeats[0].goalId == nil)
    }

    @Test func convertingTwiceChangesNothingMore() {
        let c = Missions.converting(days: days, recurring: repeats, presets: presets, goals: goals, today: today)
        var after = days
        for r in c.removedTasks { after[r.date]!.oneOff.removeAll { $0.id == r.taskId } }
        let presetsAfter = presets.filter { !c.removedPresets.contains($0.id) }
        let repeatsAfter = repeats.map { r in c.repeats.first { $0.id == r.id } ?? r }
        #expect(Missions.converting(days: after, recurring: repeatsAfter, presets: presetsAfter, goals: goals, today: today).isEmpty)
    }

    @Test func withNoMissionsNothingChanges() {
        #expect(Missions.converting(days: days, recurring: repeats, presets: presets, goals: [home], today: today).isEmpty)
    }
}

@Suite("Missions: the Day page, the form and the conversion marker")
struct MissionScreenRuleTests {
    @Test func theDayPageGroupsByCategoryWithEarlierFirst() {
        let days: [DateKey: Day] = [
            day(-2): Day(oneOff: [OneOffTask(id: "parcel", name: "Parcel", goalId: "home", carryOver: true)]),
            today: Day(oneOff: [OneOffTask(id: "van", name: "Van", goalId: "move"),
                                OneOffTask(id: "plants", name: "Plants", goalId: "home"),
                                OneOffTask(id: "passport", name: "Passport", goalId: "trip")]),
        ]
        let l = log(days)
        let view = DayView(tasks: l.tasks(on: today), completed: [:], goals: goals, filter: nil, missions: true)
        let shape = view.sections.map { s -> String in
            switch s.kind {
            case .earlier: "earlier:" + s.tasks.map(\.id).joined(separator: ",")
            case .timed: "timed"
            case .goal(let g): g.id + ":" + s.tasks.map(\.id).joined(separator: ",")
            case .others: "others:" + s.tasks.map(\.id).joined(separator: ",")
            }
        }
        #expect(shape == ["earlier:parcel", "home:van,plants", "others:passport"], "a mission's task under its category")
        #expect(view.perGoal["home"]?.total == 3 && view.perGoal["move"] == nil, "pills are categories")
        let home = DayView(tasks: l.tasks(on: today), completed: [:], goals: goals, filter: .goal("home"), missions: true)
        #expect(home.tasks.map(\.id).sorted() == ["parcel", "plants", "van"])
        let old = DayView(tasks: l.tasks(on: today), completed: [:], goals: goals, filter: nil)
        #expect(!old.sections.contains { $0.kind == .earlier }, "the prototype's layout without missions")
    }

    @Test func theFormSavesATaskWithNoDayOrADeadline() {
        var form = TaskForm.adding(goalId: "move", date: today, today: today, noDay: true)
        form.name = " Boxes "
        form.deadline = day(4)
        #expect(form.outcome(today: today, newId: { "n" }) == .undated(UndatedTask(id: "n", name: "Boxes", goalId: "move", deadline: day(4), addedOn: today)))
        form.noDay = false
        form.carryOver = true
        #expect(form.outcome(today: today, newId: { "n" })
                == .task(OneOffTask(id: "n", name: "Boxes", goalId: "move", carryOver: true, deadline: day(4)), on: today, alsoPreset: nil))

        let u = UndatedTask(id: "u", name: "Oven", goalId: "move", deadline: day(9), addedOn: day(-3))
        var edit = TaskForm.editing(u, today: today)
        #expect(edit.outcome(today: today, newId: { "x" }) == .undated(u), "editing keeps the id and when it was added")
        edit.noDay = false
        edit.date = day(1)
        #expect(edit.outcome(today: today, newId: { "x" }) == .task(u.planned(on: day(1)), on: day(1), alsoPreset: nil))
    }

    @Test func theConversionMarkerIsKeptByMergingAndJoining() throws {
        let a = SavedGame(Game(baseline: 0, missionsFrom: day(-1)), at: Date(timeIntervalSince1970: 1))
        let b = SavedGame(Game(baseline: 0, missionsFrom: day(-3)), at: Date(timeIntervalSince1970: 2))
        let c = SavedGame(Game(baseline: 0), at: Date(timeIntervalSince1970: 3))
        #expect(Game.merging([a, b, c]).missionsFrom == day(-3))
        #expect(Game(baseline: 0).combining(Game(baseline: 0, missionsFrom: today)).missionsFrom == today)
        let back = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(Game(baseline: 0, missionsFrom: today)))
        #expect(back.missionsFrom == today)
        let json = String(decoding: try JSONEncoder().encode(Game(baseline: 0)), as: UTF8.self)
        #expect(!json.contains("missionsFrom"), "written only once set")
    }
}
