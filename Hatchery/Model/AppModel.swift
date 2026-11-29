import Foundation
import Observation
import SwiftUI
import UIKit
import HatcheryStore

enum AppTab: Hashable, Sendable {
    case day, pet, store, progress
}

/// The task form, open: what it was opened with, and an identity of its own so opening it
/// twice on the same task starts afresh.
struct TaskDraft: Identifiable {
    let id = UUID()
    var form: TaskForm
}

enum BackupSheet: String, Identifiable {
    case export, restore
    var id: String { rawValue }
}

/// "Are you sure?" — the hooks ask through this, and the screen shows it.
struct Confirmation {
    var message: String
    var label: String
    var destructive: Bool
    var action: @MainActor () -> Void
}

/// A star on its way from a checkbox to the counter.
struct StarFlight: Identifiable {
    let id = UUID()
    let from: CGPoint
    let to: CGPoint
    let start: Date
    /// Whole-point hops, about one per 14 travelled: pixel art moved smoothly reads as an
    /// effect laid over the game rather than part of it.
    let steps: Int
    /// How high it is thrown: a flick for a tick near the counter, a lob from the bottom.
    let lift: CGFloat

    static let duration: TimeInterval = 0.58
}

/// What is on screen, and every change a person can make.
///
/// The screens read the world, which is rebuilt from the saved records whenever one
/// changes; they never hold a copy. Every change goes through here to the ledger, and
/// each one reads what is saved at that moment rather than what the screen last showed.
@MainActor
@Observable
final class AppModel {
    let ledger: Ledger

    var today: DateKey
    var tab: AppTab = .day
    var selectedDate: DateKey
    var goalFilter: GoalFilter?
    var showCalendar = false
    private var settingsOpen = false
    var showSettings: Bool {
        get { settingsOpen }
        // Settings opens on its list each time, with nothing half-done in it.
        set {
            settingsOpen = newValue
            if !newValue { settingsPath = [] }
        }
    }
    /// The goals open in Settings, by id; Goals.noGoalId for "Others".
    var settingsPath: [String] = []
    var taskDraft: TaskDraft?
    var confirm: Confirmation?
    var backup: BackupSheet?
    /// Why the last change was not saved, until one is.
    var saveError: String?

    private var themeChoice: ThemeId
    private var languageChoice: Language

    var theme: ThemeId {
        get { themeChoice }
        set {
            themeChoice = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.themeKey)
        }
    }

    var language: Language {
        get { languageChoice }
        set {
            languageChoice = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.languageKey)
        }
    }

    var flights: [StarFlight] = []
    /// Where the star counter is on screen, which is where every star is aimed.
    var counterFrame: CGRect = .zero
    /// Bumped as each star lands, so the counter can squeeze.
    var landings = 0

    static let themeKey = "theme"
    static let languageKey = "language"

    init(ledger: Ledger, now: Date = Date()) {
        self.ledger = ledger
        let today = Dates.key(for: now)
        self.today = today
        selectedDate = today
        let defaults = UserDefaults.standard
        themeChoice = defaults.string(forKey: Self.themeKey).flatMap(ThemeId.init(rawValue:)) ?? .fallback
        languageChoice = defaults.string(forKey: Self.languageKey).flatMap(Language.init(rawValue:)) ?? .fallback
    }

    var lang: Lang { Lang(language: language) }
    var palette: Palette { theme.palette }

    /// What is saved right now.
    func world() throws -> World { World(snapshot: try ledger.snapshot(), today: today) }

    /// Midnight, or coming back to the app on another day. If you were looking at today,
    /// you still are.
    func refreshToday(_ now: Date = Date()) {
        let key = Dates.key(for: now)
        guard key != today else { return }
        if selectedDate == today { selectedDate = key }
        today = key
    }

    /// Writes down anything the rules brought up to date on reading — an old save's
    /// growth, folded in once.
    func settle() {
        perform {
            let w = try world()
            if w.game != w.snapshot.game { try ledger.save(w.game) }
        }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            saveError = nil
        } catch {
            saveError = lang.t("error.saveFailedApp", ["detail": error.localizedDescription])
        }
    }

    private func ask(_ message: String, label: String? = nil, destructive: Bool = true, then action: @escaping @MainActor () -> Void) {
        confirm = Confirmation(message: message, label: label ?? lang.t("common.delete"), destructive: destructive, action: action)
    }

    private func newId() -> String { UUID().uuidString.lowercased() }

    // ---- the task form ----

    func openAddTask(goalId: String? = nil, repeats: Bool = false, presetMode: Bool = false, date: DateKey? = nil) {
        taskDraft = TaskDraft(form: .adding(goalId: goalId, repeats: repeats, presetMode: presetMode,
                                            date: date ?? selectedDate, today: today))
    }

    func openEdit(_ task: TaskInstance, presetMode: Bool = false, date: DateKey? = nil) {
        taskDraft = TaskDraft(form: .editing(task, presetMode: presetMode, date: date ?? selectedDate))
    }

    func openEdit(_ repeating: RepeatingTask) {
        taskDraft = TaskDraft(form: .editing(repeating, date: today))
    }

    func openEdit(_ preset: Preset) {
        taskDraft = TaskDraft(form: .editing(preset, date: today))
    }

    /// Saves what the form says. False when it is not fit to save, so the form stays open.
    @discardableResult
    func save(_ form: TaskForm) -> Bool {
        guard let outcome = form.outcome(today: today, newId: newId) else { return false }
        var saved = false
        perform {
            switch outcome {
            case .repeating(let r): try ledger.save(r)
            case .preset(let p): try ledger.save(p)
            case .task(let task, let date, let preset):
                try ledger.save(task, on: date)
                if let preset { try ledger.save(preset) }
            }
            saved = true
        }
        return saved
    }

    // ---- tasks ----

    /// Ticks or unticks. Only a completion flies a star: unticking is a correction, and
    /// animating an undo would celebrate the wrong thing.
    func toggle(_ taskId: String, on date: DateKey, from origin: CGRect? = nil) {
        perform {
            let w = try world()
            let wasDone = w.log.isDone(date, taskId)
            // Unticking a step of an achieved goal means it was not achieved after all.
            // The date is a record, so it never disappears without asking.
            if wasDone,
               let task = w.log.tasks(on: date).first(where: { $0.id == taskId }) ?? w.log.day(date).oneOff.first(where: { $0.id == taskId }).map(TaskInstance.init(oneOff:)),
               let goal = w.goal(task.goalId), let achieved = goal.achievedDate {
                var reopened = goal
                reopened.achievedDate = nil
                let change = reopened
                ask(lang.t("goal.reopenConfirm", ["goal": goal.name, "date": lang.shortDate(achieved)]),
                    label: lang.t("goal.reopen"), destructive: false) { [weak self] in
                    self?.perform {
                        try self?.ledger.save(change)
                        try self?.ledger.setDone(false, task: taskId, on: date)
                    }
                }
                return
            }
            try ledger.setDone(!wasDone, task: taskId, on: date)
            if !wasDone, let origin { launchStar(from: origin) }
        }
    }

    func skip(_ repeatId: String, on date: DateKey) {
        perform { try ledger.skip(repeatId, on: date) }
    }

    /// Ends the repeat the day before, so it is gone from the day you stopped it on and
    /// stays in the history of every day before.
    func stopRepeating(_ repeatId: String, on date: DateKey) {
        perform {
            guard var r = try world().recurring.first(where: { $0.id == repeatId }) else { return }
            r.endDate = Dates.addDays(date, -1)
            try ledger.save(r)
        }
    }

    func deleteRepeat(_ repeatId: String) {
        ask(lang.t("task.deleteRepeatingConfirm")) { [weak self] in
            self?.perform { try self?.ledger.deleteRepeat(repeatId) }
        }
    }

    /// From the day it is stored on, which for a carried task is not the day it is shown.
    func deleteTask(_ taskId: String) {
        perform { try ledger.deleteTask(taskId) }
    }

    func deletePreset(_ presetId: String) {
        perform { try ledger.deletePreset(presetId) }
    }

    func togglePreset(for task: OneOffTask) {
        perform {
            if let match = try world().matchingPreset(task) {
                try ledger.deletePreset(match.id)
            } else {
                try ledger.save(Preset(id: newId(), name: task.name, time: task.time, goalId: task.goalId))
            }
        }
    }

    /// The whole workflow for a template with no schedule, so it gets one tap.
    func addToToday(_ preset: Preset) {
        perform {
            try ledger.save(OneOffTask(id: newId(), name: preset.name, time: preset.time, goalId: preset.goalId,
                                       carryOver: preset.carryOver), on: today)
        }
    }

    // ---- goals ----

    private func changeGoal(_ id: String, _ change: (inout Goal) -> Void) {
        perform {
            guard var goal = try world().goal(id) else { return }
            change(&goal)
            try ledger.save(goal)
        }
    }

    /// False when there is no name, so the field stays open.
    @discardableResult
    func addGoal(name: String, kind: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        perform { try ledger.save(Goal(id: newId(), name: trimmed, kind: kind)) }
        return true
    }

    func rename(_ goalId: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        changeGoal(goalId) { $0.name = trimmed }
    }

    func cycleColor(_ goalId: String) {
        perform {
            let w = try world()
            guard var goal = w.goal(goalId) else { return }
            goal.colorSlot = Goals.nextColorSlot(of: goal, in: w.goals)
            try ledger.save(goal)
        }
    }

    /// The same icon again clears it, so a goal can always go back to its dot.
    func setIcon(_ goalId: String, _ icon: String) {
        changeGoal(goalId) { $0.icon = $0.icon == icon ? nil : icon }
    }

    /// Dropping back to ongoing clears the achievement: there is nothing to achieve.
    func setKind(_ goalId: String, _ kind: String) {
        changeGoal(goalId) {
            $0.kind = kind
            if kind != "project" { $0.achievedDate = nil }
        }
    }

    func achieve(_ goalId: String) { changeGoal(goalId) { [today] in $0.achievedDate = today } }
    func reopen(_ goalId: String) { changeGoal(goalId) { $0.achievedDate = nil } }

    func deleteGoal(_ goalId: String) {
        ask(lang.t("manage.goalDeleteConfirm")) { [weak self] in
            guard let self else { return }
            perform { try ledger.deleteGoal(goalId) }
            // Otherwise the filter points at nothing, leaving an empty day with no pill
            // to switch it off.
            if goalFilter == .goal(goalId) { goalFilter = nil }
        }
    }

    // ---- the hatchery ----
    //
    // Each rule returns nil when it cannot — no stars, nothing to feed, already grown —
    // and the button is off for the same reasons, so a nil is simply not saved.

    private func play(_ move: (Game, Int) -> Game?) {
        perform {
            let w = try world()
            if let next = move(w.game, w.total) { try ledger.save(next) }
        }
    }

    func buyEgg() { play { [self] game, total in game.buyingEgg(total: total, id: newId()) } }
    func buyItem(_ itemId: String) { play { game, total in game.buyingItem(itemId, total: total) } }
    func open(_ eggId: String) { play { game, _ in game.openingEgg(eggId, pick: Int.random(in: 0..<100_000)) } }
    func select(_ id: String) { play { game, _ in game.selecting(id) } }
    func feed() { play { game, total in game.feeding(total: total) } }
    func pin(_ species: String, _ stage: Stage) { play { game, _ in game.pinning(species, stage) } }
    func unpin() { play { game, _ in game.unpinned() } }

    // ---- backup ----

    /// Everything, as the file a person keeps; the hatchery as the rules read it.
    func backupData() -> Data? {
        do {
            let w = try world()
            var snapshot = w.snapshot
            snapshot.game = w.game
            return try Backup(snapshot, exportedAt: Date()).data()
        } catch {
            saveError = lang.t("backup.exportFailed")
            return nil
        }
    }

    /// Replaces what the backup holds. False if it did not land.
    func restore(_ backup: Backup) -> Bool {
        var done = false
        perform {
            try ledger.restore(backup)
            done = true
        }
        if done { goalFilter = nil }
        return done
    }

    // ---- stars in flight ----

    private func launchStar(from origin: CGRect) {
        // The count still goes up; it just arrives without the journey.
        guard !UIAccessibility.isReduceMotionEnabled, counterFrame != .zero else { return }
        let from = CGPoint(x: origin.midX, y: origin.midY)
        let to = CGPoint(x: counterFrame.midX, y: counterFrame.midY)
        let span = hypot(to.x - from.x, to.y - from.y)
        let flight = StarFlight(from: from, to: to, start: Date(),
                                steps: min(26, max(9, Int((span / 14).rounded()))),
                                lift: min(130, 36 + span * 0.24).rounded())
        flights.append(flight)
        let id = flight.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(StarFlight.duration))
            self?.land(id)
        }
    }

    private func land(_ id: UUID) {
        flights.removeAll { $0.id == id }
        landings += 1
    }
}
