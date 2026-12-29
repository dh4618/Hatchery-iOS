import AuthenticationServices
import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications
import HatcheryStore

enum AppTab: Hashable, Sendable {
    case day, missions, pet, store, progress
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
    /// A bought egg on its way from the store to the Pet tab, rather than a star.
    var egg = false

    static let duration: TimeInterval = 0.58
}

/// Whether this phone is signed in to an account, as the screens show it.
enum AccountState: Equatable {
    /// This build has no Firebase settings, so it keeps everything on the phone.
    case unavailable
    case signedOut
    case signedIn(AccountUser)
}

/// What is on screen, and every change a person can make.
///
/// The screens read the snapshot, which is rebuilt whenever the store says something
/// changed — a change made here, or, when signed in, one from another device. They never
/// hold a copy. Every change goes through here to the store, and each one reads what is
/// saved at that moment rather than what the screen last showed.
///
/// The store is the phone's while nobody is signed in, and the account's once someone
/// is. The first sign-in on a phone that has been used moves what it holds into the
/// account, so nothing done before signing in is lost.
@MainActor
@Observable
final class AppModel {
    /// The phone's own store, which is the store while nobody is signed in.
    let local: LocalStore
    @ObservationIgnored private(set) var store: any RecordStore
    @ObservationIgnored private var cloud: CloudStore?
    @ObservationIgnored let accounts: Accounts?

    /// Everything saved, as the screens read it.
    private(set) var snapshot: Snapshot = .empty
    private(set) var account: AccountState
    /// Signing in, out or deleting is under way.
    var accountBusy = false
    /// Why the last sign-in, sign-out or deletion did not go through.
    var accountError: String?
    /// Something to say about the account that is not a failure: a link has been emailed.
    var accountNotice: String?
    /// Signed in, and the phone's records are waiting for the account to load before they
    /// join it.
    private(set) var joining = false

    var today: DateKey
    var tab: AppTab = .day {
        // Each look into the room finds the pets somewhere new, as if they moved about while
        // you were away (Placement.scattered). The demo keeps them still, for its screenshots.
        // A pet asleep (Pets can sleep) hasn't moved, so it stays where it was.
        didSet {
            if oldValue == .pet && tab != .pet { saveRoomSpots() }
            if tab == .pet && oldValue != .pet && !Demo.isOn {
                roomKeep = roomSpots.filter { sleeping.contains($0.key) }
                roomVisit = UInt32.random(in: 1 ... .max)
            }
        }
    }
    /// Which visit to the room this is: 0 is the even layout.
    var roomVisit: UInt32 = 0
    /// The pets that stay put on this visit, at their spots: those asleep when it began.
    var roomKeep: [String: Double] = [:]
    /// Where each pet stood when the room was last drawn, as a share of its width: written by
    /// the room itself, so not watched, and kept between launches.
    @ObservationIgnored var roomSpots: [String: Double] = AppModel.loadRoomSpots()

    /// The hatched pets asleep right now, with Pets can sleep on.
    private var sleeping: Set<String> {
        guard petsSleep else { return [] }
        let residents = World(snapshot: snapshot, today: today).game.residents
        return Set(residents.filter { $0.stage != .egg && Sleep.isAsleep($0.species, stage: $0.stage, hour: hour) }.map(\.id))
    }

    static let roomSpotsKey = "roomSpots"

    private static func loadRoomSpots() -> [String: Double] {
        (UserDefaults.standard.dictionary(forKey: roomSpotsKey) as? [String: Double]) ?? [:]
    }

    private func saveRoomSpots() {
        guard !Demo.isOn else { return }
        UserDefaults.standard.set(roomSpots, forKey: Self.roomSpotsKey)
    }
    var selectedDate: DateKey
    var goalFilter: GoalFilter?
    var showCalendar = false
    /// The daily quest, opened from the star counter.
    var showQuest = false
    /// The album (AlbumView), over whichever tab is open.
    var showAlbum = false
    /// Whether the account has fully arrived: until it has, a reward that looks waiting may
    /// only be one whose claim hasn't been read yet.
    var isStoreComplete: Bool { store.isComplete }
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
    /// A waiting task whose plan sheet is open.
    var planning: Waiting?
    /// A mission being made or changed.
    var editingMission: MissionDraft?
    /// A category being made or changed.
    var editingCategory: CategoryDraft?
    /// What the Plans tab has open over its list: a mission, a category, Others or Someday.
    /// Kept here, so it is as you left it when you come back from another tab.
    var missionPath: [MissionRoute] = []
    var confirm: Confirmation?
    var backup: BackupSheet?
    /// Why the last change was not saved, until one is.
    var saveError: String?

    private var themeChoice: ThemeId
    private var themeByTimeChoice: Bool
    private var petsSleepChoice: Bool
    private var streakReminderChoice: Bool
    private var planDayChoice: Bool
    private var deadlineReminderChoice: Bool
    private var sundayNudgeChoice: Bool
    /// The day the pet's note was put away with Later: it stays away until tomorrow.
    private(set) var noteLaterDay: DateKey?
    /// Plan today is open.
    var showPlanDay = false
    private var languageChoice: Language
    private var dateStyleChoice: DateStyle

    /// The theme on screen: the one chosen, or with the time of day if that is on.
    var theme: ThemeId {
        get { themeByTime ? ThemeId.forHour(hour) : themeChoice }
        set { chosenTheme = newValue }
    }

    /// The theme picked by hand, kept while the time of day decides, for when it stops.
    var chosenTheme: ThemeId {
        get { themeChoice }
        set {
            themeChoice = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.themeKey)
        }
    }

    /// Light by day and dark by night, by the phone's clock (ThemeId.forHour).
    var themeByTime: Bool {
        get { themeByTimeChoice }
        set {
            themeByTimeChoice = newValue
            UserDefaults.standard.set(newValue, forKey: Self.themeByTimeKey)
        }
    }

    /// Pets sleep through their sleeping hours (Sleep in HatcheryCore) when this is on.
    var petsSleep: Bool {
        get { petsSleepChoice }
        set {
            petsSleepChoice = newValue
            UserDefaults.standard.set(newValue, forKey: Self.petsSleepKey)
        }
    }

    /// Plan today, the first time the app opens each morning (Missions.planToday). On to
    /// start with.
    var planDay: Bool {
        get { planDayChoice }
        set {
            planDayChoice = newValue
            UserDefaults.standard.set(newValue, forKey: Self.planDayKey)
        }
    }

    /// The hour now, by the phone's clock: what the time-of-day theme and the reminders go by.
    /// Kept up to date by refreshToday, which the screen calls each minute.
    var hour: Int

    // ---- notifications ----

    /// The 3pm streak reminder (Reminders.nextStreak). Turning it on asks the phone for
    /// permission first; refused, it stays off and the page says where to change that.
    var streakReminder: Bool { streakReminderChoice }
    /// The phone has said no to notifications from the app.
    var notificationsDenied = false

    func setStreakReminder(_ on: Bool) {
        guard on else {
            streakReminderChoice = false
            UserDefaults.standard.set(false, forKey: Self.streakReminderKey)
            scheduleReminders()
            return
        }
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            notificationsDenied = !granted
            streakReminderChoice = granted
            UserDefaults.standard.set(granted, forKey: Self.streakReminderKey)
            scheduleReminders()
        }
    }

    /// Whether the phone still lets the app notify, for the Notifications page to say so.
    func checkNotificationPermission() {
        Task { @MainActor in
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            notificationsDenied = status == .denied
        }
    }

    static let streakReminderId = "streak-reminder"
    static let deadlineReminderId = "deadline-reminder"
    static let sundayNudgeId = "sunday-nudge"

    /// The morning reminder of what is due (Reminders.nextDeadline). On to start with: the
    /// phone is asked for permission the first time there is something to remind about.
    var deadlineReminder: Bool { deadlineReminderChoice }
    /// The Sunday evening nudge to plan the week (Reminders.nextSunday). Off to start with.
    var sundayNudge: Bool { sundayNudgeChoice }

    func setDeadlineReminder(_ on: Bool) {
        ask(on) { [self] granted in
            deadlineReminderChoice = granted
            UserDefaults.standard.set(granted, forKey: Self.deadlineReminderKey)
        }
    }

    func setSundayNudge(_ on: Bool) {
        ask(on) { [self] granted in
            sundayNudgeChoice = granted
            UserDefaults.standard.set(granted, forKey: Self.sundayNudgeKey)
        }
    }

    /// Turning a notification on asks the phone first; off needs nobody's leave.
    private func ask(_ on: Bool, then set: @escaping (Bool) -> Void) {
        guard on else { set(false); scheduleReminders(); return }
        Task { @MainActor in
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            notificationsDenied = !granted
            set(granted)
            scheduleReminders()
        }
    }

    /// Leaves the one streak reminder the log calls for waiting with the phone, replacing any
    /// left before: asked again on every change, so ticking something moves it to tomorrow.
    func scheduleReminders() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.streakReminderId])
        guard streakReminder, !Demo.isOn,
              let next = Reminders.nextStreak(days: snapshot.days, today: today, hour: hour) else { return }
        let content = UNMutableNotificationContent()
        content.title = lang.t("notify.streakTitle")
        content.body = next.streak == 1 ? lang.t("notify.streakBodyOne") : lang.t("notify.streakBody", n: next.streak)
        content.sound = .default
        let day = Dates.parse(next.day)
        let when = DateComponents(year: day.year, month: day.month, day: day.day, hour: Reminders.streakHour, minute: 0)
        let request = UNNotificationRequest(identifier: Self.streakReminderId, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        center.add(request)
    }

    /// The deadline reminder and the Sunday nudge, like the streak's: one of each left
    /// waiting, replaced on every change.
    private func scheduleMissionReminders() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.deadlineReminderId, Self.sundayNudgeId])
        guard !Demo.isOn else { return }
        let w = World(snapshot: snapshot, today: today)
        if deadlineReminder, let next = Reminders.nextDeadline(log: w.log, undated: w.undated, goals: w.goals, hour: hour) {
            let content = UNMutableNotificationContent()
            var lines: [String] = []
            if let first = next.tasks.first {
                lines.append(next.tasks.count == 1 ? lang.t("notify.dueOne", ["name": first])
                    : lang.t("notify.dueMany", ["name": first, "more": "\(next.tasks.count - 1)", "total": "\(next.tasks.count)"]))
            }
            for m in next.missions {
                lines.append(lang.t("notify.missionBody", ["name": m.name, "date": lang.shortDate(m.deadline), "n": "\(m.left)"]))
            }
            content.title = lang.t(next.tasks.isEmpty ? "notify.missionTitle" : "notify.dueTitle")
            content.body = lines.joined(separator: "\n")
            content.sound = .default
            add(center, Self.deadlineReminderId, content, day: next.day, hour: Reminders.deadlineHour, askFirst: true)
        }
        if sundayNudge, !w.waiting.isEmpty {
            let content = UNMutableNotificationContent()
            content.title = lang.t("notify.sundayTitle")
            content.body = lang.t("notify.sundayBody", ["n": "\(w.waiting.count)"])
            content.sound = .default
            add(center, Self.sundayNudgeId, content, day: Reminders.nextSunday(today: today, hour: hour), hour: Reminders.sundayHour)
        }
    }

    /// Leaves one notification waiting. `askFirst`: a reminder on by default asks the phone
    /// for permission the first time it has something to say, rather than at first launch.
    private func add(_ center: UNUserNotificationCenter, _ id: String, _ content: UNNotificationContent,
                     day: DateKey, hour: Int, askFirst: Bool = false) {
        let d = Dates.parse(day)
        let when = DateComponents(year: d.year, month: d.month, day: d.day, hour: hour, minute: 0)
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        Task { @MainActor in
            let status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined && askFirst {
                guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return }
            } else if status == .denied || status == .notDetermined {
                return
            }
            try? await center.add(request)
        }
    }

    /// How dates are written (DateStyle). "31 Jan 2027" to start with.
    var dateStyle: DateStyle {
        get { dateStyleChoice }
        set {
            dateStyleChoice = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.dateStyleKey)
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
    /// Counts eggs bought, so the store card can say where the last one went.
    var eggsBought = 0
    /// When the last egg was bought, so its note shows only for a few seconds after.
    private(set) var eggBoughtAt = Date.distantPast

    static let themeKey = "theme"
    static let themeByTimeKey = "themeByTime"
    static let petsSleepKey = "petsSleep"
    static let streakReminderKey = "notify.streak"
    static let planDayKey = "planDay"
    static let planDayShownKey = "planDayShown"
    static let noteLaterKey = "noteLater"
    static let deadlineReminderKey = "notify.deadlines"
    static let sundayNudgeKey = "notify.sunday"
    static let languageKey = "language"
    static let dateStyleKey = "dateStyle"

    init(local: LocalStore, accounts: Accounts?, now: Date = Date()) {
        self.local = local
        store = local
        self.accounts = accounts
        account = accounts == nil ? .unavailable : .signedOut
        let today = Dates.key(for: now)
        self.today = today
        selectedDate = today
        let defaults = UserDefaults.standard
        themeChoice = ThemeId.of(defaults.string(forKey: Self.themeKey)) ?? .fallback
        themeByTimeChoice = defaults.bool(forKey: Self.themeByTimeKey)
        petsSleepChoice = defaults.bool(forKey: Self.petsSleepKey)
        streakReminderChoice = defaults.bool(forKey: Self.streakReminderKey)
        planDayChoice = defaults.object(forKey: Self.planDayKey) as? Bool ?? true
        deadlineReminderChoice = defaults.object(forKey: Self.deadlineReminderKey) as? Bool ?? true
        sundayNudgeChoice = defaults.bool(forKey: Self.sundayNudgeKey)
        noteLaterDay = defaults.string(forKey: Self.noteLaterKey)
        hour = Calendar.current.component(.hour, from: now)
        languageChoice = defaults.string(forKey: Self.languageKey).flatMap(Language.init(rawValue:)) ?? .fallback
        dateStyleChoice = defaults.string(forKey: Self.dateStyleKey).flatMap(DateStyle.init(rawValue:)) ?? .named
        local.onChange = { [weak self, weak local] in if let local { self?.storeChanged(from: local) } }
        refresh()
        accounts?.listen { [weak self] user in self?.signedIn(user) }
    }

    /// Which device this is: a name for its copy of the hatchery in the account. Made up
    /// once, and kept for as long as the app is installed.
    static var deviceId: String {
        let key = "deviceId"
        if let known = UserDefaults.standard.string(forKey: key) { return known }
        let made = UUID().uuidString.lowercased()
        UserDefaults.standard.set(made, forKey: key)
        return made
    }

    func refresh() {
        do {
            snapshot = try store.snapshot()
            try settleStars()
            scheduleReminders()
            scheduleMissionReminders()
            offerPlanDay()
        } catch {
            saveError = lang.t("error.saveFailedApp", ["detail": error.localizedDescription])
        }
    }

    /// Starting the daily quest (and, on a new account, the baseline), and letting off a
    /// task from before the quest unticked after its star was spent. Checked on every change
    /// rather than on the untick, so it is caught however it came about — a goal's page,
    /// another device, a backup. Saving changes the store again, and the second look finds
    /// nothing to do. Not while the account is still arriving: a hatchery read before its
    /// ticks would start from the wrong history.
    private func settleStars() throws {
        guard store.isComplete else { return }
        if World(snapshot: snapshot, today: today).game.missionsFrom == nil { try convertToMissions(); return }
        // Once: every category's colour written down as it is now, so none moves again.
        let unwritten = Goals.unwritten(snapshot.goals)
        if !unwritten.isEmpty {
            for goal in unwritten { try store.save(goal) }
            return
        }
        let w = World(snapshot: snapshot, today: today)
        if let next = w.game.startingQuest(snapshot.days, today: today) { try store.save(next); return }
        if let next = w.game.settlingDebt(total: w.total) { try store.save(next) }
    }

    /// Only the store in use redraws the screens: the phone's store still changes while
    /// a sign-in is joining it to the account, and the account's changes before then are
    /// not yet what is shown.
    private func storeChanged(from changed: AnyObject) {
        if changed === store { refresh() }
    }

    var lang: Lang { Lang(language: language, dateStyle: dateStyle) }
    var palette: Palette { theme.palette }

    /// What is saved right now.
    func world() throws -> World { World(snapshot: try store.snapshot(), today: today) }

    /// Midnight, or coming back to the app on another day. If you were looking at today,
    /// you still are.
    /// The hour moves on too, for the time-of-day theme and the reminders.
    func refreshToday(_ now: Date = Date()) {
        let h = Calendar.current.component(.hour, from: now)
        if h != hour { hour = h; offerPlanDay() }
        let key = Dates.key(for: now)
        guard key != today else { return }
        if selectedDate == today { selectedDate = key }
        today = key
        scheduleReminders()
        scheduleMissionReminders()
        offerPlanDay()
    }

    /// Writes down anything the rules brought up to date on reading — an old save's
    /// growth, folded in once.
    func settle() {
        perform {
            let w = try world()
            if w.game != w.snapshot.game { try store.save(w.game) }
            try settleStars()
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
    /// While achievable goals are being turned into missions.
    private var converting = false

    // ---- the task form ----

    func openAddTask(goalId: String? = nil, repeats: Bool = false, presetMode: Bool = false, date: DateKey? = nil,
                     noDay: Bool = false) {
        taskDraft = TaskDraft(form: .adding(goalId: goalId, repeats: repeats, presetMode: presetMode,
                                            date: date ?? selectedDate, today: today, noDay: noDay))
    }

    /// A task with no day, in the form.
    func openEdit(_ undated: UndatedTask) {
        taskDraft = TaskDraft(form: .editing(undated, today: today))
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
            case .repeating(let r): try store.save(r)
            case .preset(let p): try store.save(p)
            case .task(let task, let date, let preset):
                try store.save(task, on: date)
                if let preset { try store.save(preset) }
                // Given a day in the form: off its list.
                if try world().undated.contains(where: { $0.id == task.id }) { try store.deleteUndated(task.id) }
            case .undated(let task):
                // Given no day in the form: off the day it was on.
                if try world().log.days.values.contains(where: { $0.oneOff.contains { $0.id == task.id } }) {
                    try store.deleteTask(task.id)
                }
                try store.save(task)
            }
            saved = true
        }
        return saved
    }

    // ---- tasks ----

    /// Ticks or unticks, the tick remembering today — the day its star counts toward under
    /// the daily limit. Only a completion that earns a star flies one: unticking is a
    /// correction, and animating an undo would celebrate the wrong thing; and once today's
    /// limit is reached a tick earns nothing.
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
                        try self?.store.save(change)
                        try self?.store.setDone(false, task: taskId, on: date, tickedOn: nil)
                    }
                }
                return
            }
            // A tick earns no star of its own: it moves the daily quest on, and a milestone it
            // reaches is collected in a banner.
            hold(taskId, wasDone: wasDone)
            try store.setDone(!wasDone, task: taskId, on: date, tickedOn: wasDone ? nil : today)
        }
    }

    /// Tasks just ticked or unticked, with whether they were done before: they keep their
    /// place on the day for a moment (DayView), so the row doesn't jump from under the finger.
    var holding: [String: Bool] = [:]
    @ObservationIgnored private var holdUntil: [String: Date] = [:]
    /// How long a just-ticked task keeps its place.
    static let holdSeconds = 1.2

    private func hold(_ taskId: String, wasDone: Bool) {
        if holding[taskId] == nil { holding[taskId] = wasDone }
        let until = Date().addingTimeInterval(Self.holdSeconds)
        holdUntil[taskId] = until
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.holdSeconds))
            guard let self, self.holdUntil[taskId] == until else { return }
            self.holdUntil[taskId] = nil
            withAnimation(.easeInOut(duration: 0.3)) { self.holding[taskId] = nil }
        }
    }

    func skip(_ repeatId: String, on date: DateKey) {
        perform { try store.skip(repeatId, on: date) }
    }

    /// Ends the repeat the day before, so it is gone from the day you stopped it on and
    /// stays in the history of every day before.
    func stopRepeating(_ repeatId: String, on date: DateKey) {
        guard let was = (try? store.records())?.repeats.first(where: { $0.value.id == repeatId })?.value else { return }
        var stopped = was
        stopped.endDate = Dates.addDays(date, -1)
        perform { try store.save(stopped) }
        offerUndo(was.name, message: "undo.stopped") { store in try store.save(was) }
    }

    /// Deletes a repeat at once, and offers to put it back as it was. Its ticks stay either way.
    func deleteRepeat(_ repeatId: String) {
        guard let was = (try? store.records())?.repeats.first(where: { $0.value.id == repeatId })?.value else { return }
        perform { try store.deleteRepeat(repeatId) }
        offerUndo(was.name) { store in try store.save(was) }
    }

    /// From the day it is stored on, which for a carried task is not the day it is shown.
    /// Deletes a task at once, and offers to put it back: on its day again, ticked if it was.
    func deleteTask(_ taskId: String) {
        let r = try? store.records()
        let stored = r?.tasks.first { $0.task.id == taskId }
        let tick = stored.flatMap { s in r?.ticks.first { $0.date == s.date && $0.taskId == taskId } }
        perform { try store.deleteTask(taskId) }
        guard let stored else { return }
        offerUndo(stored.task.name) { store in
            try store.save(stored.task, on: stored.date)
            if let tick { try store.setDone(tick.done, task: taskId, on: tick.date, tickedOn: tick.on) }
        }
    }

    func deletePreset(_ presetId: String) {
        let preset = (try? store.records())?.presets.first { $0.value.id == presetId }?.value
        perform { try store.deletePreset(presetId) }
        guard let preset else { return }
        offerUndo(preset.name) { store in try store.save(preset) }
    }

    // MARK: - Undo

    /// A delete that can still be taken back, offered at the foot of the screen for a moment.
    struct Undo: Identifiable {
        let id = UUID()
        let message: String
        let restore: @MainActor (any RecordStore) throws -> Void
    }

    var undo: Undo?
    /// For the screenshots: the Undo bar stays rather than going after a few seconds.
    var holdUndo = false

    private func offerUndo(_ name: String, message: String = "undo.deleted", restore: @escaping @MainActor (any RecordStore) throws -> Void) {
        undo = Undo(message: lang.t(message, ["name": name]), restore: restore)
    }

    /// Puts back what was just deleted.
    func takeBack() {
        guard let u = undo else { return }
        undo = nil
        perform { try u.restore(store) }
    }

    func togglePreset(for task: OneOffTask) {
        perform {
            if let match = try world().matchingPreset(task) {
                try store.deletePreset(match.id)
            } else {
                try store.save(Preset(id: newId(), name: task.name, time: task.time, goalId: task.goalId))
            }
        }
    }

    /// The whole workflow for a template with no schedule, so it gets one tap.
    func addToToday(_ preset: Preset) {
        perform {
            try store.save(OneOffTask(id: newId(), name: preset.name, time: preset.time, goalId: preset.goalId,
                                       carryOver: preset.carryOver), on: today)
        }
    }

    // ---- missions and Someday ----

    /// Plans a waiting task for a day: an undated one moves off its list onto the day; one
    /// whose day passed moves to the new day.
    func plan(_ item: Waiting, on date: DateKey) {
        perform {
            let w = try world()
            if let undated = w.undated.first(where: { $0.id == item.id }) {
                try store.save(undated.planned(on: date), on: date)
                try store.deleteUndated(undated.id)
            } else if let stored = item.storedOn, var task = w.log.day(stored).oneOff.first(where: { $0.id == item.id }) {
                // A mission's task keeps how long it has waited; any other task moved to
                // another day stays an ordinary task on that day.
                if w.goal(task.goalId)?.isMission == true { task.addedOn = task.addedOn ?? stored }
                try store.save(task, on: date)
            }
        }
    }

    /// Takes a task off its day and back to its list ("No day").
    func unplan(_ taskId: String) {
        perform {
            let w = try world()
            guard let task = w.log.days.values.lazy.compactMap({ $0.oneOff.first { $0.id == taskId } }).first else { return }
            try store.save(task.unplanned(today: today))
            try store.deleteTask(taskId)
        }
    }

    /// Ticks a waiting task straight from its list: done today, though it was never one of
    /// today's tasks, so it counts for the daily quest and the streak but not the chest.
    func tickFromList(_ item: Waiting) {
        perform {
            let w = try world()
            if let undated = w.undated.first(where: { $0.id == item.id }) {
                try store.save(undated.doneFromList(today: today), on: today)
                try store.deleteUndated(undated.id)
            } else if let stored = item.storedOn, var task = w.log.day(stored).oneOff.first(where: { $0.id == item.id }) {
                task.fromList = true
                task.addedOn = task.addedOn ?? stored
                try store.save(task, on: today)
            } else {
                return
            }
            try store.setDone(true, task: item.id, on: today, tickedOn: today)
        }
    }

    /// Moves a keep-until-complete task off the days to a mission's list, or Someday for
    /// nil: the nudge on a task carried for a week.
    func moveToList(_ taskId: String, missionId: String?) {
        perform {
            let w = try world()
            guard let entry = w.log.dates.lazy.compactMap({ d in w.log.day(d).oneOff.first { $0.id == taskId }.map { (d, $0) } }).first
            else { return }
            var undated = entry.1.unplanned(today: today)
            undated.addedOn = entry.1.addedOn ?? entry.0
            if let missionId { undated.goalId = missionId }
            try store.save(undated)
            try store.deleteTask(taskId)
        }
    }

    /// Puts a one-off task, on a day or waiting, into a mission, or takes it out with nil. Taken
    /// out, it stays in the mission's category. It keeps its day, or keeps waiting, as it was:
    /// out of a mission, a task with no day waits in Someday.
    func setMission(_ taskId: String, missionId: String?) {
        perform {
            let w = try world()
            func goal(_ current: String?) -> String? {
                if let missionId { return missionId }
                if let mission = w.goal(current), mission.isMission { return mission.parentId }
                return current
            }
            if let entry = w.log.dates.lazy.compactMap({ d in w.log.day(d).oneOff.first { $0.id == taskId }.map { (d, $0) } }).first {
                var moved = entry.1
                moved.goalId = goal(moved.goalId)
                try store.save(moved, on: entry.0)
                return
            }
            guard var waiting = w.undated.first(where: { $0.id == taskId }) else { return }
            waiting.goalId = goal(waiting.goalId)
            try store.save(waiting)
        }
    }

    func deleteUndated(_ id: String) {
        let task = (try? store.records())?.undated.first { $0.value.id == id }?.value
        perform { try store.deleteUndated(id) }
        guard let task else { return }
        offerUndo(task.name) { store in try store.save(task) }
    }

    /// A new mission, under a category or none, with a deadline or none.
    @discardableResult
    func addMission(name: String, parentId: String?, deadline: DateKey?) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let id = newId()
        perform { try store.save(Goal(id: id, name: trimmed, kind: "project", parentId: parentId, deadline: deadline)) }
        return id
    }

    /// Saves a mission from its sheet. False when it is not fit to save.
    func saveMission(_ draft: MissionDraft) -> Bool {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return false }
        if let id = draft.missionId {
            changeGoal(id) { $0.name = name; $0.parentId = draft.parentId; $0.deadline = draft.deadline }
        } else if let id = addMission(name: name, parentId: draft.parentId, deadline: draft.deadline) {
            // A new mission opens on its page, where its first task is asked for.
            if tab == .missions { missionPath.append(.mission(id)) } else { missionPath = [.mission(id)] }
            tab = .missions
        }
        return true
    }

    /// A mission and everything waiting in it go; tasks done stay in the history, under
    /// no category.
    func deleteMission(_ id: String, then done: @escaping @MainActor () -> Void) {
        guard let mission = try? world().goal(id) else { return }
        ask(lang.t("mission.deleteConfirm", ["name": mission.name])) { [weak self] in
            self?.perform {
                guard let self else { return }
                let w = try self.world()
                for t in w.undated where t.goalId == id { try self.store.deleteUndated(t.id) }
                try self.store.deleteGoal(id)
            }
            done()
        }
    }

    /// Once per account: achievable goals become missions (Missions.converting), and the
    /// hatchery remembers the day, so no phone does it again — later keep-until-complete
    /// tasks of missions stay as they are made. Not while the account is still arriving.
    private func convertToMissions() throws {
        // Each save below redraws, which comes back through here: once is enough.
        guard store.isComplete, !converting else { return }
        converting = true
        defer { converting = false }
        let w = World(snapshot: snapshot, today: today)
        guard w.game.missionsFrom == nil else { return }
        let change = Missions.converting(days: w.snapshot.days, recurring: w.recurring, presets: w.presets,
                                         goals: w.goals, today: today)
        for r in change.repeats { try store.save(r) }
        for u in change.undated { try store.save(u) }
        for r in change.removedTasks { try store.deleteTask(r.taskId) }
        for p in change.removedPresets { try store.deletePreset(p) }
        var game = w.game
        game.missionsFrom = today
        try store.save(game)
    }

    // ---- goals ----

    private func changeGoal(_ id: String, _ change: (inout Goal) -> Void) {
        perform {
            guard var goal = try world().goal(id) else { return }
            change(&goal)
            try store.save(goal)
        }
    }

    /// False when there is no name, so the field stays open.
    @discardableResult
    func addGoal(name: String, kind: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        perform { try store.save(Goal(id: newId(), name: trimmed, kind: kind)) }
        return true
    }

    func newCategory(name: String = "") -> CategoryDraft { CategoryDraft(name: name) }

    /// Saves a category from its sheet: its id, or nil when it is not fit to save.
    @discardableResult
    func saveCategory(_ draft: CategoryDraft) -> String? {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let id = draft.categoryId {
            changeGoal(id) { $0.name = name; $0.icon = draft.icon }
            return id
        }
        // The colour fewest categories wear, so they stay apart.
        let id = newId()
        let color = Goals.freshColor((try? world().goals) ?? [])
        perform { try store.save(Goal(id: id, name: name, kind: "ongoing", icon: draft.icon, color: color)) }
        return id
    }

    /// A category made from inside a form, by its name alone: its id, or nil for no name.
    func addCategory(name: String) -> String? { saveCategory(newCategory(name: name)) }

    func rename(_ goalId: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        changeGoal(goalId) { $0.name = trimmed }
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

    // ---- the don't-forget extras ----

    /// Plan today opens the first time the app is open each day from 5am, if anything is
    /// missed, due soon or waiting long — once a day at most, and not while the account is
    /// still arriving.
    private func offerPlanDay() {
        guard planDay, store.isComplete, hour >= 5, !Demo.isOn, !showPlanDay,
              UserDefaults.standard.string(forKey: Self.planDayShownKey) != today else { return }
        let plan = World(snapshot: snapshot, today: today).planToday
        guard plan.show else { return }
        UserDefaults.standard.set(today, forKey: Self.planDayShownKey)
        showPlanDay = true
    }

    /// Plan today's "Add to today": each ticked task onto today.
    func planAll(_ items: [Waiting]) {
        for item in items { plan(item, on: today) }
        showPlanDay = false
    }

    /// The pet's note, put away until tomorrow.
    func noteLater() {
        noteLaterDay = today
        UserDefaults.standard.set(today, forKey: Self.noteLaterKey)
    }

    /// A finished mission's chest: its stars thrown to the counter, as a reward's are.
    func collect(_ chest: MissionChest, from origin: CGRect?) {
        play { game, _ in game.claimingMissionChest(chest) }
        if let origin { for i in 0..<chest.stars { launchStar(from: origin, delay: Double(i) * 0.14) } }
    }

    func achieve(_ goalId: String) { changeGoal(goalId) { [today] in $0.achievedDate = today } }
    func reopen(_ goalId: String) { changeGoal(goalId) { $0.achievedDate = nil } }

    func deleteGoal(_ goalId: String) {
        ask(lang.t("manage.goalDeleteConfirm")) { [weak self] in
            guard let self else { return }
            perform { try store.deleteGoal(goalId) }
            missionPath.removeAll { $0 == .category(goalId) }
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
            if let next = move(w.game, w.total) { try store.save(next) }
        }
    }

    // ---- the daily quest ----

    /// Collect a reward: its stars are thrown from the Collect button to the counter, one
    /// after another, and the claim is written at once — the counter holds the stars in the
    /// air back, so the number still goes up as each lands.
    func collect(_ reward: Quest.Reward, from origin: CGRect?) {
        let days = snapshot.days
        play { [today] game, _ in game.claimingReward(days, today: today, date: reward.date, at: reward.at) }
        if let origin { for i in 0..<reward.stars { launchStar(from: origin, delay: Double(i) * 0.14) } }
    }

    /// Today's all-done bonus.
    func collectBonus(from origin: CGRect?) {
        let allDone = (try? world().allDone) ?? false
        play { [today] game, _ in game.claimingBonus(today: today, allDone: allDone) }
        if let origin { for i in 0..<Quest.bonusStars { launchStar(from: origin, delay: Double(i) * 0.14) } }
    }

    /// Taking in a hidden achievement's egg, or a new hatchery's first blind box, which goes from
    /// `origin` to the Pet tab as every bought one does.
    func acceptGift(_ id: String, from origin: CGRect? = nil) {
        play { [self] game, _ in
            let facts = (try? world().facts) ?? Achievements.Facts(streak: 0, project: 0, daily: 0)
            return game.acceptingGift(id, eggId: newId(), facts: facts)
        }
        if id == Game.starterGift, let origin, let to = petTabPoint() { launch(from: origin, to: to, egg: true) }
    }

    /// Buys an egg, in its blind box, and throws it from `origin` (the store's box) down to the Pet tab, where it
    /// goes.
    func buyEgg(from origin: CGRect? = nil) {
        guard let before = try? world().game.eggsLeft else { return }
        play { [self] game, total in game.buyingEgg(total: total, id: newId()) }
        guard let after = try? world().game.eggsLeft, after < before else { return }
        eggBoughtAt = Date()
        eggsBought += 1
        newBox = true
        if let origin, let to = petTabPoint() { launch(from: origin, to: to, egg: true) }
    }

    /// The Pet tab's icon, on screen. The system draws the tab bar, so it is worked out from the
    /// window: the middle of five tabs, just above the home indicator.
    private func petTabPoint() -> CGPoint? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { return nil }
        return CGPoint(x: window.bounds.midX, y: window.bounds.maxY - window.safeAreaInsets.bottom - 28)
    }
    func buyItem(_ itemId: String) {
        play { game, total in game.buyingItem(itemId, total: total) }
        if (try? world().game.isOwned(itemId)) == true {
            bought = Bought(id: itemId, at: Date())
            unseen = Unseen(id: itemId, scene: Catalogue.item(itemId)?.scene ?? Scenes.livingRoom, isRoom: false)
        }
    }

    /// A room or decoration just bought: its row in the store celebrates for a moment.
    struct Bought: Equatable {
        let id: String
        let at: Date
    }

    var bought: Bought?

    /// A blind box being opened, and the egg found inside: the Pet tab plays it (UnboxView).
    struct Unboxed: Equatable {
        let id: String
        let species: String
        var at: Date
        /// When the bag inside was torn open: until then it waits, sealed.
        var tornAt: Date?
    }

    var unboxed: Unboxed?

    /// Opens a blind box. The egg goes on show, in the nest, with the page brought up to it
    /// behind the opening.
    func open(_ eggId: String, pick: Int = Int.random(in: 0..<100_000)) {
        play { game, _ in game.openingEgg(eggId, pick: pick) }
        guard let species = (try? world().game.eggs.first { $0.id == eggId })?.species else { return }
        select(eggId)
        unboxed = Unboxed(id: eggId, species: species, at: Date())
        roomCalls += 1
    }

    /// Putting a pet on show takes the room to where it lives.
    func select(_ id: String) {
        play { game, _ in game.selecting(id) }
        if let game = try? world().game { viewingScene = game.homeOf(id) }
        lastShown[viewingScene] = id
    }

    /// The pet last on show in each room, so going back to a room brings it back too.
    @ObservationIgnored private var lastShown: [String: String] = [:]

    /// Going to another room: the pet on show goes with it, so the feeding card is always
    /// about a pet in the room on screen. The one last on show there, or else the first who
    /// lives there (in the living room, an egg in the nest counts). A room with nobody in it
    /// leaves the pet on show as it is.
    func showRoom(_ scene: String) {
        viewingScene = scene
        guard let game = try? world().game else { return }
        if let active = game.activeId, game.homeOf(active) == scene { return }
        let here = game.collection.filter { $0.species != nil && game.homeOf($0.id) == scene }
        let remembered = lastShown[scene].flatMap { id in here.contains { $0.id == id } ? id : nil }
        guard let pick = remembered ?? here.first(where: \.isCreature)?.id ?? here.first?.id else { return }
        play { g, _ in g.selecting(pick) }
        lastShown[scene] = pick
    }

    /// Feed the pet on show. A meal that hatches an egg puts it in a room with space, any of
    /// them, and goes there: the new pet is on show already, so you meet it where it lives.
    /// With no space anywhere it can't hatch, and says so.
    func feed() {
        guard let game = try? world().game else { return }
        guard game.hatchesWhenFed(), let id = game.activeId else {
            play { game, total in game.feeding(total: total) }
            return
        }
        guard let room = game.scenesWithSpace.randomElement()?.id else {
            noRoomToHatch = true
            return
        }
        play { game, total in game.feeding(total: total, id: id, home: room) }
        guard (try? world().game.creatures.contains { $0.id == id }) == true else { return }
        viewingScene = room
        lastShown[room] = id
        roomCalls += 1
    }

    /// An egg was about to hatch, with every room full.
    var noRoomToHatch = false

    /// Goes up each time the Pet tab should bring the room into view: something just happened
    /// there, and the page may be scrolled down to the collection.
    private(set) var roomCalls = 0

    /// The room on screen on the Pet tab.
    var viewingScene = Scenes.livingRoom

    /// Send the pet on show to live in another room, and go with it.
    func move(to scene: String) {
        guard let id = try? world().game.activeId else { return }
        play { game, _ in game.moving(id, to: scene) }
        if let game = try? world().game { viewingScene = game.homeOf(id) }
    }

    /// Pets just moved to a room with space (Game.rehoming), told on the Pet tab.
    var moved: [Game.Move]?

    /// Moves the pets a room can't fit to rooms with space, if there are any; on opening the
    /// Pet tab.
    func settleRooms() {
        guard let moves = (try? world().game.rehoming())?.moves else { return }
        play { game, _ in game.rehoming()?.game }
        moved = moves
    }

    func buyScene(_ id: String) {
        play { game, total in game.buyingScene(id, total: total) }
        if (try? world().game.ownsScene(id)) == true {
            bought = Bought(id: id, at: Date())
            unseen = Unseen(id: id, scene: id, isRoom: true)
        }
    }

    /// A blind box bought and not yet seen on the Pet tab, which has a dot until it is.
    private(set) var newBox = false

    /// Opening the Pet tab with one bought: up to the top of the page, where its card is.
    func showBox() {
        guard newBox else { return }
        newBox = false
        roomCalls += 1
    }

    /// A room or decoration bought and not yet seen on the Pet tab, which has a dot until it is.
    struct Unseen: Equatable {
        let id: String
        /// The room it is in, or is.
        let scene: String
        let isRoom: Bool
    }

    var unseen: Unseen?
    /// The purchase just shown on the Pet tab: a new room has "New" by its name, a new
    /// decoration sparkles, for a moment.
    var arrived: Unseen?
    /// How long a purchase is shown off on the Pet tab.
    static let arrivedSeconds = 3.0
    /// For the demo's screenshots: what was bought stays shown off.
    var holdArrived = false
    /// For the screenshots: the Pet tab opens scrolled to the collection.
    var showCollection = false
    /// For the demo's screenshots: the first hidden pet's hint, held on screen.
    var holdHint = false

    /// Opening the Pet tab after buying something goes to the room it is in, once. False when
    /// there is nothing new to show.
    @discardableResult
    func showUnseen() -> Bool {
        guard let new = unseen else { return false }
        unseen = nil
        showRoom(new.scene)
        arrived = new
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.arrivedSeconds))
            guard let self, !self.holdArrived, self.arrived == new else { return }
            self.arrived = nil
        }
        return true
    }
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
            try store.restore(backup)
            done = true
        }
        if done { goalFilter = nil }
        return done
    }

    // ---- the account ----

    /// Who is signed in changed: a sign-in, a sign-out, or a relaunch restoring one.
    private func signedIn(_ user: AccountUser?) {
        guard let user else {
            cloud?.stop()
            cloud = nil
            joining = false
            store = local
            account = accounts == nil ? .unavailable : .signedOut
            refresh()
            return
        }
        account = .signedIn(user)
        if cloud?.uid != user.uid {
            cloud?.stop()
            let next = CloudStore(uid: user.uid, device: Self.deviceId)
            next.onChange = { [weak self, weak next] in if let next { self?.storeChanged(from: next) } }
            next.onError = { [weak self] message in
                self?.saveError = self?.lang.t("error.saveFailedApp", ["detail": message])
            }
            cloud = next
        }
        guard let cloud else { return }
        let hasLocal = (try? local.records().isEmpty == false) ?? false
        if hasLocal {
            // The account has to be read from the server first: joining against the
            // phone's empty cache of it would add what it already has, and count the
            // stars spent on one side only.
            joining = true
            cloud.afterSync { [weak self] in self?.join() }
        } else {
            store = cloud
            refresh()
        }
    }

    /// Moves what the phone holds into the account, then clears the phone. Both stores
    /// keep their own copies until the account has them, so a failure loses nothing.
    private func join() {
        guard let cloud, joining else { return }
        do {
            let add = Records.joining(try local.records(), into: try cloud.records(), device: Self.deviceId, now: Date())
            cloud.add(add)
            try local.clear()
        } catch {
            accountError = error.localizedDescription
        }
        joining = false
        store = cloud
        refresh()
    }

    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        accounts?.prepare(request)
    }

    /// What the Sign in with Apple button answered. Only plain values go on from here.
    func finishApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if !Accounts.isCancellation(error) { accountError = lang.t("account.failed", ["detail": error.localizedDescription]) }
        case .success(let authorization):
            let apple = authorization.credential as? ASAuthorizationAppleIDCredential
            let token = apple?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
            let name = apple?.fullName
            signIn { accounts in try await accounts.signInWithApple(idToken: token, fullName: name) }
        }
    }

    func signInWithGoogle() {
        signIn { accounts in try await accounts.signInWithGoogle() }
    }

    func signInWithEmail(_ email: String, password: String) {
        let address = EmailSignIn.normalized(email)
        signIn { accounts in try await accounts.signInWithEmail(address, password: password) }
    }

    func createAccount(email: String, password: String) {
        let address = EmailSignIn.normalized(email)
        signIn(done: { [weak self] in
            guard let self else { return }
            accountNotice = lang.t("email.verifySent", ["email": address])
        }) { accounts in
            try await accounts.createAccount(email: address, password: password)
        }
    }

    /// The reset link goes to the address in the field; with nothing usable there, it says
    /// so rather than sending nowhere.
    func resetPassword(email: String) {
        let address = EmailSignIn.normalized(email)
        guard EmailSignIn.looksLikeEmail(address) else {
            accountNotice = nil
            accountError = lang.t("email.resetNeedsEmail")
            return
        }
        signIn(done: { [weak self] in
            guard let self else { return }
            accountNotice = lang.t("email.resetSent", ["email": address])
        }) { accounts in
            try await accounts.sendPasswordReset(address)
        }
    }

    private func signIn(done: (@MainActor () -> Void)? = nil, _ work: @escaping @MainActor (Accounts) async throws -> Void) {
        guard let accounts else { return }
        accountError = nil
        accountNotice = nil
        accountBusy = true
        Task { @MainActor in
            do {
                try await work(accounts)
                done?()
            } catch let error {
                report(error)
            }
            accountBusy = false
        }
    }

    /// A failed account action, in words: an email sign-in's own reasons, the closed sheet
    /// as nothing, and anything else as it came.
    private func report(_ error: Error) {
        if Accounts.isCancellation(error) { return }
        if let key = Accounts.emailProblemKey(error) {
            accountError = lang.t(key, ["min": String(EmailSignIn.minPassword)])
        } else {
            accountError = lang.t("account.failed", ["detail": error.localizedDescription])
        }
    }

    /// The data stays in the account; the phone starts empty until someone signs in again.
    func signOut() {
        ask(lang.t("account.signOutConfirm"), label: lang.t("account.signOut"), destructive: false) { [weak self] in
            guard let self, let accounts else { return }
            do {
                try accounts.signOut()
            } catch {
                accountError = error.localizedDescription
            }
        }
    }

    /// The account and everything in it, on every device. Asks first, then has the person
    /// sign in once more, as deleting an account requires. With a `password` — an account
    /// with only an email and a password — the prompt that asked for it was the asking.
    func deleteAccount(password: String? = nil) {
        let run: @MainActor () -> Void = { [weak self] in
            guard let self, let accounts, let cloud else { return }
            accountError = nil
            accountNotice = nil
            accountBusy = true
            Task { @MainActor in
                do {
                    let appleStillConnected = try await accounts.deleteAccount(password: password) { try await cloud.deleteEverything() }
                    self.accountNotice = self.lang.t(appleStillConnected ? "account.deletedApple" : "account.deleted")
                } catch let error {
                    self.report(error)
                }
                self.accountBusy = false
            }
        }
        if password != nil {
            run()
        } else {
            ask(lang.t("account.deleteConfirm"), label: lang.t("account.delete"), then: run)
        }
    }

    // ---- stars in flight ----

    private func launchStar(from origin: CGRect, delay: TimeInterval = 0) {
        // The count still goes up; it just arrives without the journey.
        guard counterFrame != .zero else { return }
        launch(from: origin, to: CGPoint(x: counterFrame.midX, y: counterFrame.midY), delay: delay)
    }

    private func launch(from origin: CGRect, to: CGPoint, delay: TimeInterval = 0, egg: Bool = false) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let from = CGPoint(x: origin.midX, y: origin.midY)
        let span = hypot(to.x - from.x, to.y - from.y)
        let flight = StarFlight(from: from, to: to, start: Date().addingTimeInterval(delay),
                                steps: min(26, max(9, Int((span / 14).rounded()))),
                                lift: min(130, 36 + span * 0.24).rounded(), egg: egg)
        flights.append(flight)
        let id = flight.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(StarFlight.duration + delay))
            self?.land(id, egg: egg)
        }
    }

    private func land(_ id: UUID, egg: Bool) {
        flights.removeAll { $0.id == id }
        if !egg { landings += 1 }
    }
}
