import Foundation
import Testing
@testable import HatcheryCore

// The task form's rules, the repeat summaries, and reading a backup.

private let today = "2026-11-18"
private func newId() -> String { UUID().uuidString }

@Suite("The task form")
struct TaskFormTests {
    @Test func anEmptyNameSavesNothing() {
        var f = TaskForm.adding(date: today, today: today)
        #expect(f.outcome(today: today, newId: newId) == nil && !f.canSave)
        f.name = "   "
        #expect(f.outcome(today: today, newId: newId) == nil)
    }

    @Test func aOneOffGoesOnItsDay() {
        var f = TaskForm.adding(goalId: "g1", date: "2026-11-20", today: today)
        f.name = "  Buy milk "
        f.carryOver = true
        guard case .task(let task, let date, let preset) = f.outcome(today: today, newId: { "t1" }) else { Issue.record(); return }
        #expect(task == OneOffTask(id: "t1", name: "Buy milk", goalId: "g1", carryOver: true))
        #expect(date == "2026-11-20" && preset == nil)
    }

    @Test func aPresetCanBeSavedAlongside() {
        var f = TaskForm.adding(date: today, today: today)
        f.name = "Laundry"; f.hasTime = true; f.time = "08:30"; f.saveAsPreset = true
        var ids = ["t1", "p1"].makeIterator()
        guard case .task(let task, _, let preset) = f.outcome(today: today, newId: { ids.next()! }) else { Issue.record(); return }
        #expect(task.time == "08:30")
        #expect(preset == Preset(id: "p1", name: "Laundry", time: "08:30"))
    }

    @Test func aRepeatStartsTodayAndEndsNeverUnlessToldOtherwise() {
        var f = TaskForm.adding(repeats: true, date: today, today: today)
        f.name = "Gym"; f.days = [1, 3, 5]; f.startDate = ""
        guard case .repeating(let r) = f.outcome(today: today, newId: { "r1" }) else { Issue.record(); return }
        #expect(r == RepeatingTask(id: "r1", name: "Gym", freq: "weekly", days: [1, 3, 5], monthDays: [], createdDate: today, endDate: nil))
    }

    @Test func aRepeatThatEndsBeforeItStartsIsRefused() {
        var f = TaskForm.adding(repeats: true, date: today, today: today)
        f.name = "x"; f.startDate = "2026-11-20"; f.endDate = "2026-11-19"
        #expect(f.outcome(today: today, newId: newId) == nil)
        f.endDate = "2026-11-20"
        #expect(f.outcome(today: today, newId: newId) != nil, "ending the day it starts is fine")
    }

    @Test func monthlyStartsOnTheDayBeingViewedAndSortsItsDates() {
        var f = TaskForm.adding(date: "2026-11-15", today: today)
        #expect(f.monthDays == [15], "switching to monthly on the 15th already means the 15th")
        f.name = "Rent"; f.repeats = true; f.freq = "monthly"; f.monthDays = [31, 1]
        guard case .repeating(let r) = f.outcome(today: today, newId: { "r" }) else { Issue.record(); return }
        #expect(r.isMonthly && r.monthDays == [1, 31])
        f.monthDays = []
        f.startDate = "2026-12-07"
        guard case .repeating(let r2) = f.outcome(today: today, newId: { "r" }) else { Issue.record(); return }
        #expect(r2.monthDays == [7], "an empty grid falls back to the start's own day")
    }

    @Test func editingKeepsTheIdAndOpensOnWhatIsStored() {
        let r = RepeatingTask(id: "r9", name: "Water", time: "07:00", goalId: "g1", freq: "monthly", monthDays: [5], createdDate: "2026-01-01", endDate: "2026-12-31")
        var f = TaskForm.editing(r, date: today)
        #expect(f.mode == .edit && f.presetMode && f.repeats && f.hasTime && f.time == "07:00" && f.freq == "monthly" && f.monthDays == [5])
        #expect(f.startDate == "2026-01-01" && f.endDate == "2026-12-31")
        f.name = "Water plants"
        guard case .repeating(let saved) = f.outcome(today: today, newId: { "new" }) else { Issue.record(); return }
        #expect(saved.id == "r9" && saved.name == "Water plants")

        let p = Preset(id: "p9", name: "Pack", carryOver: true)
        let pf = TaskForm.editing(p, date: today)
        #expect(pf.carryOver, "editing a preset keeps its keep-until-complete")
        guard case .preset(let savedPreset) = pf.outcome(today: today, newId: { "new" }) else { Issue.record(); return }
        #expect(savedPreset == p)
    }

    @Test func theChipsKeepAtLeastOne() {
        var f = TaskForm.adding(date: today, today: today)
        f.days = [2]
        f.toggle(weekday: 2)
        #expect(f.days == [2])
        f.toggle(weekday: 4)
        f.toggle(weekday: 2)
        #expect(f.days == [4])
        f.monthDays = [3]
        f.toggle(monthDay: 3)
        #expect(f.monthDays == [3])
    }

    @Test func quickAddFillsFromAPreset() {
        var f = TaskForm.adding(date: today, today: today)
        f.use(Preset(id: "p", name: "Laundry", time: "18:00", carryOver: true))
        #expect(f.name == "Laundry" && f.hasTime && f.time == "18:00" && f.carryOver)
    }
}

@Suite("Saying when a repeat happens")
struct SummaryTests {
    let t: Translate = { key, vars in
        if key == "common.listSep" { return ", " }
        return vars.isEmpty ? key : key + "(" + vars.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",") + ")"
    }
    let abbr = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    @Test func weekly() {
        #expect(Summaries.days(Schedule.allDays, t: t, weekdayAbbr: abbr) == "days.everyDay")
        #expect(Summaries.days(nil, t: t, weekdayAbbr: abbr) == "days.everyDay")
        #expect(Summaries.days([1, 2, 3, 4, 5], t: t, weekdayAbbr: abbr) == "days.weekdays")
        #expect(Summaries.days([6, 0], t: t, weekdayAbbr: abbr) == "days.weekends")
        #expect(Summaries.days([5, 1, 3], t: t, weekdayAbbr: abbr) == "Mon, Wed, Fri", "Monday-first")
        #expect(Summaries.days([0, 1], t: t, weekdayAbbr: abbr) == "Mon, Sun")
    }

    @Test func monthly() {
        let r = RepeatingTask(id: "r", name: "x", freq: "monthly", monthDays: [31, 1])
        #expect(Summaries.repeating(r, t: t, weekdayAbbr: abbr, english: true)
                == "days.monthlyOn(days=days.dayOfMonth(day=1st), days.monthEnd)")
        #expect(Summaries.repeating(r, t: t, weekdayAbbr: abbr, english: false)
                == "days.monthlyOn(days=days.dayOfMonth(day=1), days.monthEnd)")
    }

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31, 101, 111].map(Summaries.ordinal)
                == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "31st", "101st", "111th"])
    }
}

@Suite("A backup")
struct BackupTests {
    @Test func whatIsWrittenIsReadBack() throws {
        let s = Snapshot(goals: [Positioned(Goal(id: "g", name: "Home"), at: 0)],
                         recurring: [Positioned(RepeatingTask(id: "r", name: "Water", createdDate: "2026-01-01"), at: 0)],
                         presets: [Positioned(Preset(id: "p", name: "Pack"), at: 0)],
                         tasks: [StoredTask(OneOffTask(id: "t", name: "Read"), on: today, at: 0)],
                         ticks: [Tick(date: today, taskId: "t", done: true, at: Date(timeIntervalSince1970: 0))],
                         skips: [], games: [SavedGame(Game(baseline: 0, spent: 1, eggs: [Entry(id: "e")]), at: Date())])
        let back = try #require(Backup.read(try Backup(s, exportedAt: Date()).data()))
        #expect(back.goals == s.goals && back.recurring == s.recurring && back.presets == s.presets)
        #expect(back.days == s.days && back.game == s.game)
    }

    @Test func aSectionOfTheWrongShapeIsAbsent() throws {
        let json = #"{"goals":[{"id":"g","name":"A"}],"days":[1,2],"game":[],"presets":"nope"}"#
        let b = try #require(Backup.read(Data(json.utf8)))
        #expect(b.goals?.map(\.id) == ["g"])
        #expect(b.days == nil && b.game == nil && b.presets == nil)
    }

    @Test func somethingThatIsNotABackupIsRefused() {
        #expect(Backup.read(Data("not json".utf8)) == nil)
        #expect(Backup.read(Data("{}".utf8)) == nil)
        #expect(Backup.read(Data("[1]".utf8)) == nil)
    }
}
