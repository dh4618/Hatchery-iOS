import Foundation
import HatcheryStore

/// A made-up week, for screenshots and for trying the app in the simulator, kept in
/// memory so it never touches what is saved. Debug builds only.
///
/// Launch arguments set it up, read through UserDefaults, which takes `-name value`
/// pairs from the command line for free:
///
///     -demo 1                 the made-up week, in memory
///     -tab pet                day · pet · store · progress
///     -theme dark             light · dark
///     -petsSleep 1            pets sleep through their hours (by the simulator's clock)
///     -language zh-CN         en · zh-CN
///     -settings 1             Settings open
///     -goal g-fitness         Settings open on a goal (or __no_goal__)
///     -form add               the task form open, adding
///     -form repeat            the same, adding a weekly repeating task
///     -form monthly           the same, adding a monthly one
///
/// Theme and language are ordinary preferences: the command line wins over what is
/// saved for as long as the app runs, and nothing it sets is written down.
enum Demo {
    static var isOn: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "demo")
        #else
        false
        #endif
    }

    @MainActor
    static func prepare(_ model: AppModel) {
        guard isOn else { return }
        let defaults = UserDefaults.standard
        do { try seed(model.local.ledger, today: model.today) } catch { print("Demo: could not seed: \(error)") }
        model.refresh()
        switch defaults.string(forKey: "tab") {
        case "pet": model.tab = .pet
        case "store": model.tab = .store
        case "progress": model.tab = .progress
        default: model.tab = .day
        }
        if let goal = defaults.string(forKey: "goal") {
            model.showSettings = true
            model.settingsPath = [goal]
        } else if defaults.bool(forKey: "settings") {
            model.showSettings = true
        }
        switch defaults.string(forKey: "form") {
        case "add": model.openAddTask(goalId: "g-home")
        case "repeat": model.openAddTask(goalId: "g-home", repeats: true)
        case "monthly":
            model.openAddTask(goalId: "g-home", repeats: true)
            model.taskDraft?.form.freq = "monthly"
        default: break
        }
    }

    @MainActor
    static func seed(_ ledger: Ledger, today: DateKey) throws {
        let day = { (n: Int) in Dates.addDays(today, n) }

        try ledger.save(Goal(id: "g-fitness", name: "Fitness", icon: "dumbbell"))
        try ledger.save(Goal(id: "g-home", name: "Home", icon: "leaf"))
        try ledger.save(Goal(id: "g-reading", name: "Read Middlemarch", kind: "project", icon: "book"))

        let run = RepeatingTask(id: "r-run", name: "Morning run", time: "07:00", goalId: "g-fitness",
                                freq: "weekly", days: [1, 3, 5, 6], createdDate: day(-20))
        let water = RepeatingTask(id: "r-water", name: "Water the plants", goalId: "g-home",
                                  freq: "weekly", days: Schedule.allDays, createdDate: day(-20))
        let stretch = RepeatingTask(id: "r-stretch", name: "Stretch", goalId: "g-fitness",
                                    freq: "weekly", days: Schedule.allDays, createdDate: day(-20))
        let rent = RepeatingTask(id: "r-rent", name: "Pay rent", time: "09:00", goalId: "g-home",
                                 freq: "monthly", monthDays: [1], createdDate: day(-60))
        for r in [run, water, stretch, rent] { try ledger.save(r) }

        try ledger.save(Preset(id: "p-laundry", name: "Laundry", goalId: "g-home"))
        try ledger.save(Preset(id: "p-hoover", name: "Hoover the stairs", goalId: "g-home"))

        try ledger.save(OneOffTask(id: "t-milk", name: "Buy oat milk"), on: today)
        try ledger.save(OneOffTask(id: "t-plumber", name: "Call the plumber", time: "10:30", goalId: "g-home"), on: today)
        try ledger.save(OneOffTask(id: "t-ch1", name: "Chapters 1–5", goalId: "g-reading"), on: day(-3))
        try ledger.save(OneOffTask(id: "t-ch2", name: "Chapters 6–10", goalId: "g-reading", carryOver: true), on: day(-1))
        try ledger.save(OneOffTask(id: "t-laundry1", name: "Laundry", goalId: "g-home"), on: day(-6))
        try ledger.save(OneOffTask(id: "t-laundry2", name: "Laundry", goalId: "g-home"), on: day(-2))

        // Nine days in a row of something done, and today under way.
        for n in -9 ... -1 {
            let date = day(n)
            try ledger.setDone(true, task: "r-water", on: date, tickedOn: date)
            if n % 3 != 0 { try ledger.setDone(true, task: "r-stretch", on: date, tickedOn: date) }
            if run.repeats(on: date), n != -4 { try ledger.setDone(true, task: "r-run", on: date, tickedOn: date) }
        }
        // Each ticked on its own day, as someone keeping up would have.
        try ledger.setDone(true, task: "t-ch1", on: day(-3), tickedOn: day(-3))
        try ledger.setDone(true, task: "t-laundry1", on: day(-6), tickedOn: day(-6))
        try ledger.setDone(true, task: "t-laundry2", on: day(-2), tickedOn: day(-2))
        try ledger.setDone(true, task: "r-water", on: today, tickedOn: today)
        try ledger.setDone(true, task: "t-milk", on: today, tickedOn: today)
        try ledger.skip("r-run", on: day(-11))

        // A roomful: three creatures at three stages, one of them Rare, an egg in the nest, one unopened,
        // a cushion bought, and the dumpling pinned as the app's face. The streak above earned
        // Ember's egg, long since taken in and hatched, so no visitor covers the screens.
        try ledger.save(Game(
            baseline: 0,
            spent: 14,
            eggs: [Entry(id: "e-inky", species: "inky", progress: 0), Entry(id: "e-new")],
            creatures: [
                Entry(id: "c-dumpling", species: "dumpling", progress: 3),
                Entry(id: "c-cloudlet", species: "cloudlet", progress: 2),
                Entry(id: "c-ember", species: "ember", progress: 1),
            ],
            activeId: "c-cloudlet",
            icon: Icon(species: "dumpling", stage: .adult),
            owned: ["cushion"],
            // The quest began today and today's first reward is collected, so the screens
            // open on the week rather than on a reward waiting to be collected.
            questFrom: today,
            claims: [today: [1]],
            gifts: ["streak-5"]
        ))
    }
}
