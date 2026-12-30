import Foundation
import HatcheryStore

/// A made-up week, for screenshots and for trying the app in the simulator, kept in
/// memory so it never touches what is saved. Debug builds only.
///
/// Launch arguments set it up, read through UserDefaults, which takes `-name value`
/// pairs from the command line for free:
///
///     -demo 1                 the made-up week, in memory
///     -tab pet                day · missions · pet · store · progress
///     -mission m-hall         the Missions tab open on a mission (or someday)
///     -plan u-paint           the plan sheet open on a waiting task
///     -planDay 1              Plan today open
///     -chest 1                a mission just achieved, its chest waiting
///     -chestOpened 1          the same, its chest collected, for the Progress tab
///     -progress month         with -tab progress: the month rather than the week
///     -theme dark             light · dark
///     -petsSleep 1            pets sleep through their hours (by the simulator's clock)
///     -language zh-CN         en · zh-CN
///     -settings 1             Settings open
///     -goal g-home            the Plans tab open on a category (or __no_goal__ for Others)
///     -categoryForm 1         the new-category form open, over the Plans tab
///     -unseen item           with -rooms: the tulip planter just bought, not yet seen on the
///                             Pet tab (room: the Garden just bought)
///     -album 1                the album open
///     -collection 1           the Pet tab scrolled down to the collection
///     -hint 1                 with -collection: the hint of a pet not yet met, held on screen
///     -unbox 1                a blind box just opened, over the Pet tab (bag: its bag not torn yet)
///     -noRoom 1               with -rooms: an egg that can't hatch, every room full
///     -undo 1                "Call the plumber" just deleted, the Undo bar held on screen
///                             (live: deleted two seconds after the Day tab opens)
///     -fresh 1                a brand-new account: nothing seeded, as a first launch sees it
///     -firstStep gift         with -fresh: the first task added, its blind box arriving (box:
///                             taken in; egg: opened; ready: and the first tick's star collected)
///     -boxes 1                a second blind box just bought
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

    /// Read by the Progress tab as it opens.
    static var progressMonth: Bool { isOn && UserDefaults.standard.string(forKey: "progress") == "month" }

    @MainActor
    static func prepare(_ model: AppModel) {
        guard isOn else { return }
        let defaults = UserDefaults.standard
        let fresh = defaults.bool(forKey: "fresh")
        do {
            if !fresh { try seed(model.local.ledger, today: model.today) }
            if defaults.bool(forKey: "chest") || defaults.bool(forKey: "chestOpened") { try seedChest(model.local.ledger, today: model.today) }
        } catch { print("Demo: could not seed: \(error)") }
        model.refresh()
        if defaults.bool(forKey: "chestOpened"), var game = try? model.world().game {
            game.missionChests["m-bulbs"] = 1
            try? model.local.ledger.save(game)
            model.refresh()
        }
        if fresh, let step = defaults.string(forKey: "firstStep") { firstSteps(model, upTo: step) }
        // Rooms: a garden bought, with the tulip planter, and two pets moved into it.
        if defaults.bool(forKey: "rooms"), var game = try? model.world().game {
            game.owned += ["garden", "planter-tulips"]
            game.homes = ["c-cloudlet": "garden", "c-ember": "garden"]
            try? model.local.ledger.save(game)
            model.refresh()
            model.viewingScene = "garden"
            // The egg in the nest about to hatch, with nowhere to live.
            if defaults.bool(forKey: "noRoom") { model.noRoomToHatch = true }
            // Just bought, and the Pet tab not yet opened: it opens on the Garden, showing it off.
            switch defaults.string(forKey: "unseen") {
            case "item": model.unseen = AppModel.Unseen(id: "planter-tulips", scene: "garden", isRoom: false)
            case "room": model.unseen = AppModel.Unseen(id: "garden", scene: "garden", isRoom: true)
            default: break
            }
            if model.unseen != nil {
                model.viewingScene = Scenes.livingRoom
                model.holdArrived = true
            }
        }
        if defaults.bool(forKey: "boxes") { model.buyEgg() }
        model.showAlbum = defaults.bool(forKey: "album")
        model.showCollection = defaults.bool(forKey: "collection")
        model.holdHint = defaults.bool(forKey: "hint")
        // The unopened blind box, opened: its egg hovers until a tap, or the bag waits for one.
        if let unbox = defaults.string(forKey: "unbox") {
            model.open("e-new", pick: 7)
            if unbox != "bag" { model.unboxed?.tornAt = Date() }
        }
        // Five in the living room, which fits four, and a Garden with space: opening the Pet
        // tab moves the last to arrive there, and says so.
        if defaults.bool(forKey: "crowded"), var game = try? model.world().game {
            game.owned += ["garden"]
            game.creatures += [Entry(id: "c-sprig", species: "sprig", progress: 99), Entry(id: "c-pebble", species: "pebble", progress: 99)]
            try? model.local.ledger.save(game)
            model.refresh()
        }
        // Just deleted, with the Undo bar held on screen for the picture.
        if defaults.string(forKey: "undo") != nil, let task = try? model.world().log.tasks(on: model.today).first(where: { $0.name == "Call the plumber" }) {
            model.holdUndo = true
            if defaults.string(forKey: "undo") == "live" {
                // As a person does it: on a screen already showing, a moment after it opens.
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    model.deleteTask(task.id)
                }
            } else {
                model.deleteTask(task.id)
            }
        }
        switch defaults.string(forKey: "tab") {
        case "missions": model.tab = .missions
        case "pet": model.tab = .pet
        case "store": model.tab = .store
        case "progress": model.tab = .progress
        default: model.tab = .day
        }
        if let mission = defaults.string(forKey: "mission") {
            model.tab = .missions
            model.missionPath = [mission == "someday" ? .someday : .mission(mission)]
        }
        if let id = defaults.string(forKey: "plan") {
            model.planning = (try? model.world())?.waiting.first { $0.id == id }
        }
        if defaults.bool(forKey: "planDay") { model.showPlanDay = true }
        if let goal = defaults.string(forKey: "goal") {
            model.tab = .missions
            model.missionPath = [goal == Goals.noGoalId ? .others : .category(goal)]
        } else if defaults.bool(forKey: "settings") {
            model.showSettings = true
        }
        if defaults.bool(forKey: "categoryForm") {
            model.tab = .missions
            model.editingCategory = model.newCategory()
        }
        switch defaults.string(forKey: "form") {
        case "add": model.openAddTask(goalId: "g-home")
        // Added from a mission's page: its category is fixed, and there is no Repeat.
        case "mission": model.openAddTask(goalId: "m-hall", noDay: true)
        case "repeat": model.openAddTask(goalId: "g-home", repeats: true)
        case "monthly":
            model.openAddTask(goalId: "g-home", repeats: true)
            model.taskDraft?.form.freq = "monthly"
        default: break
        }
    }

    /// A first launch, walked: the first task, then its blind box taken in, then opened, then the
    /// first tick and its star.
    @MainActor
    static func firstSteps(_ model: AppModel, upTo step: String) {
        var form = TaskForm.adding(date: model.today, today: model.today)
        form.name = "Buy milk"
        _ = model.save(form)
        guard step != "gift" else { return }
        if let gift = (try? model.world())?.gift { model.acceptGift(gift.id) }
        guard step != "box", let box = (try? model.world())?.game.eggs.first else { return }
        model.open(box.id, pick: 7)
        model.unboxed = nil
        guard step != "egg" else { return }
        if let task = (try? model.world())?.log.tasks(on: model.today).first { model.toggle(task.id, on: model.today) }
        for reward in (try? model.world())?.pending ?? [] { model.collect(reward, from: nil) }
    }

    /// A third mission, its four tasks done and achieved today: its chest waits.
    @MainActor
    static func seedChest(_ ledger: Ledger, today: DateKey) throws {
        let day = { (n: Int) in Dates.addDays(today, n) }
        try ledger.save(Goal(id: "m-bulbs", name: "Plant the bulbs", kind: "project", achievedDate: today, parentId: "g-home"))
        for (i, name) in ["Buy bulbs", "Dig the bed", "Plant tulips", "Plant crocuses"].enumerated() {
            let date = day(i - 6)
            try ledger.save(OneOffTask(id: "t-bulb\(i)", name: name, goalId: "m-bulbs", addedOn: day(-9)), on: date)
            try ledger.setDone(true, task: "t-bulb\(i)", on: date, tickedOn: date)
        }
    }

    @MainActor
    static func seed(_ ledger: Ledger, today: DateKey) throws {
        let day = { (n: Int) in Dates.addDays(today, n) }

        try ledger.save(Goal(id: "g-fitness", name: "Fitness", icon: "dumbbell"))
        try ledger.save(Goal(id: "g-home", name: "Home", icon: "leaf"))
        try ledger.save(Goal(id: "g-learning", name: "Learning", icon: "book"))
        // Two missions, one under each of two categories, each with a deadline.
        try ledger.save(Goal(id: "g-reading", name: "Read Middlemarch", kind: "project", icon: "book",
                             parentId: "g-learning", deadline: day(12)))
        try ledger.save(Goal(id: "m-hall", name: "Repaint the hall", kind: "project", parentId: "g-home", deadline: day(5)))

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

        // Waiting with no day: in the missions, and in Someday.
        for u in [
            UndatedTask(id: "u-paint", name: "Buy paint", goalId: "m-hall", deadline: day(2), addedOn: day(-8)),
            UndatedTask(id: "u-tape", name: "Tape the edges", goalId: "m-hall", addedOn: day(-8)),
            UndatedTask(id: "u-ch3", name: "Chapters 11–15", goalId: "g-reading", addedOn: day(-10)),
            UndatedTask(id: "u-ch4", name: "Chapters 16–20", goalId: "g-reading", addedOn: day(-10)),
            UndatedTask(id: "u-juggle", name: "Learn to juggle", addedOn: day(-24)),
            UndatedTask(id: "u-photos", name: "Sort old photos", addedOn: day(-3)),
        ] { try ledger.save(u) }
        try ledger.save(OneOffTask(id: "t-sand", name: "Sand the skirting", goalId: "m-hall", addedOn: day(-8)), on: day(1))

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
            gifts: ["streak-5"],
            // Already on missions: nothing to convert.
            missionsFrom: day(-30)
        ))
    }
}
