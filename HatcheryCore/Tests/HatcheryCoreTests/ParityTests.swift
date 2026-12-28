import Foundation
import Testing
@testable import HatcheryCore

// The port gives the web prototype's answers. Every case in Fixtures/ was run through the
// prototype's own rules by scripts/make-fixtures.mjs; each test here runs the same case
// through the Swift port and requires the same result. A failure names the case, so it
// can be found in the fixture.
//
// The fixtures are a snapshot, not a live link: the app is the source of truth now. When
// the app changes a rule on purpose — the real egg price, say — the cases that rule
// decides will fail here, and that is the moment to update them on purpose too.

@Suite("Parity with the web prototype")
struct ParityTests {
    @Test("seeds, bit for bit")
    func seeds() throws {
        for c in try Fixture.load("seeds", as: [SeedCase].self) {
            #expect(Seeds.fromId(c.id) == c.seed, "seed of \(c.id)")
            let ks = [0, 1, 2, 3, 4, 5, 6, 7, 8, 40]
            #expect(ks.map { Seeds.at(c.seed, $0) } == c.at, "seedAt of \(c.id)")
        }
    }

    @Test("date arithmetic")
    func dates() throws {
        let f = try Fixture.load("dates", as: DatesFixture.self)
        for c in f.cases {
            #expect(Dates.weekday(c.key) == c.weekday, "weekday of \(c.key)")
            #expect(Dates.daysInMonth(c.key) == c.daysInMonth, "days in month of \(c.key)")
            #expect(Dates.startOfWeek(c.key) == c.startOfWeek, "week of \(c.key)")
            for s in c.shifted { #expect(Dates.addDays(c.key, s.days) == s.key, "\(c.key) + \(s.days)") }
        }
        for r in f.ranges { #expect(Dates.range(r.start, r.end) == r.range, "\(r.start)…\(r.end)") }
    }

    @Test("when a repeating task falls")
    func schedule() throws {
        for c in try Fixture.load("schedule", as: [ScheduleCase].self) {
            let hits = (0..<c.hits.count).map { c.repeat.repeats(on: Dates.addDays(c.from, $0)) ? "1" : "0" }.joined()
            #expect(hits == c.hits, "repeat \(c.repeat.id) from \(c.from)")
        }
    }

    @Test("the task log, the day page, goals and the report")
    func tasks() throws {
        for (n, c) in try Fixture.load("tasks", as: [TaskCase].self).enumerated() {
            let log = TaskLog(days: c.days, recurring: c.recurring, today: c.today)
            #expect(log.doneOn == c.doneOn, "case \(n): done on")
            #expect(log.completedTotal == c.total, "case \(n): total")
            #expect(StreakShape(Streak(days: c.days, today: c.today)) == c.streak, "case \(n): streak")

            for (id, expected) in c.homeDay {
                #expect([expected[0], log.homeDay(id, planned: expected[0]), log.homeDay(id)] == expected, "case \(n): home of \(id)")
            }
            for (date, expected) in c.tasksOn {
                #expect(log.tasks(on: date).map(TaskShape.init) == expected, "case \(n): tasks on \(date)")
            }
            for (goalId, expected) in c.stepsComplete {
                #expect(log.stepsComplete(goalId: goalId) == expected, "case \(n): steps of \(goalId)")
            }
            let known = Set(c.goals.map(\.id))
            for (goalId, expected) in c.history {
                let belongs: (OneOffTask) -> Bool = goalId == Goals.noGoalId
                    ? { $0.goalId.map { !known.contains($0) } ?? true }
                    : { $0.goalId == goalId }
                #expect(log.history(where: belongs).map(HistoryShape.init) == expected, "case \(n): history of \(goalId)")
            }

            for v in c.views {
                let filter: GoalFilter? = v.filter.map { $0 == Goals.noGoalId ? .noGoal : .goal($0) }
                let view = DayView(tasks: log.tasks(on: v.date), completed: log.day(v.date).completed, goals: c.goals, filter: filter)
                #expect(view.tasks.map(\.id) == v.tasks, "case \(n): view of \(v.date) / \(v.filter ?? "all")")
                let sections = view.sections.map { s -> ViewShape.Section in
                    let key: String
                    switch s.kind {
                    case .earlier: key = "__earlier__"
                    case .timed: key = "__timed__"
                    case .goal(let g): key = g.id
                    case .others: key = Goals.noGoalId
                    }
                    return ViewShape.Section(key: key, ids: s.tasks.map(\.id))
                }
                #expect(sections == v.sections, "case \(n): sections of \(v.date) / \(v.filter ?? "all")")
                #expect(view.done == v.done, "case \(n): done on \(v.date)")
                #expect(view.perGoal.mapValues { CountShape(done: $0.done, total: $0.total) } == v.perGoal, "case \(n): pills on \(v.date)")
            }

            let colors = (c.goals.map(Optional.some) + [Goal(id: "not-in-list", name: ""), nil])
                .map { Goals.colorIndex(of: $0, in: c.goals) }
            #expect(colors == c.colors, "case \(n): colours")

            let report = Report(dates: c.report.range, log: log, goals: c.goals, presets: c.presets)
            #expect(report.sections.map(ReportShape.Section.init) == c.report.sections, "case \(n): report")
            #expect(report.others.map(ReportShape.Section.init) == c.report.others, "case \(n): report's others")
            #expect(report.sections.map { Report.percent(done: $0.done, due: $0.due) } == c.report.percents, "case \(n): percents")
        }
    }

    @Test("streaks over long runs and gaps")
    func streaks() throws {
        for (n, c) in try Fixture.load("streak", as: [StreakCase].self).enumerated() {
            #expect(StreakShape(Streak(days: c.days, today: c.today)) == c.streak, "case \(n)")
        }
    }

    @Test("where pets stand")
    func placement() throws {
        let f = try Fixture.load("items", as: ItemsFixture.self)
        let nest = Catalogue.defaultItem(in: "nest")!
        for a in f.areas {
            let area = Placement.playArea(nestAt: nest.at, nestWidth: nest.pieces[0].w, roomWidth: Double(a.width))
            #expect([area.lo, area.hi] == a.area, "play area at \(a.width)")
            let bare = Placement.playArea(nestAt: nil, nestWidth: 0, roomWidth: Double(a.width))
            #expect([bare.lo, bare.hi] == a.bare, "bare play area at \(a.width)")
        }
        for s in f.spreads {
            let xs = Placement.spreadOut(s.count, in: (s.lo, s.hi), around: s.fixed)
            #expect(xs == s.xs, "spread of \(s.count) in \(s.lo)…\(s.hi) around \(String(describing: s.fixed))")
            #expect(Placement.lanes(for: xs, around: s.fixed).map(\.rawValue) == s.lanes, "lanes for \(xs)")
        }
        for t in f.ties {
            #expect(Placement.lanes(for: t.xs, around: t.fixed).map(\.rawValue) == t.lanes, "lanes for tied \(t.xs)")
        }
        for c in f.clutch {
            #expect(Placement.clutchSpots(nest, c.n).map { [$0.dx, $0.dy] } == c.spots, "clutch of \(c.n)")
        }
    }

    @Test("the hatchery, through every action")
    func hatchery() throws {
        for (w, walk) in try Fixture.load("game", as: [GameWalk].self).enumerated() {
            #expect(GameShape(walk.start) == walk.normalized, "walk \(w): reading the save")
            var g = walk.start
            for (s, step) in walk.steps.enumerated() {
                let a = step.args
                let next: Game?
                switch step.action {
                case "buyEgg": next = g.buyingEgg(total: a.total!, id: a.id!)
                case "openEgg": next = g.openingEgg(a.id!, pick: a.pick!)
                case "selectPet": next = g.selecting(a.id!)
                case "feed": next = g.feeding(total: a.total!, id: a.id)
                case "buyItem": next = g.buyingItem(a.item!, total: a.total!)
                case "equip": next = g.equipping(a.item!)
                case "pinIcon": next = g.pinning(a.species!, Stage(rawValue: a.stage!)!)
                case "clearIcon": next = g.unpinned()
                case "migrate": next = g.migrated(total: a.total!)
                default: Issue.record("unknown action \(step.action)"); next = nil
                }
                let label = "walk \(w), step \(s): \(step.action)"
                #expect(next.map(GameShape.init) == step.result, "\(label)")
                if let next { g = next }
                #expect(DerivedShape(g, total: step.total) == step.after, "\(label): what follows from it")
                // And it survives being written and read back, in the shape a backup holds.
                #expect(try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g)) == g, "\(label): round trip")
            }
        }
    }

    @Test("rarity: unlocks, the egg pool, the store's reasons, rolls and growth by tier")
    func rarity() throws {
        let f = try Fixture.load("rarity", as: RarityFixture.self)
        #expect(f.rareAfterAdults == Game.rareAfterAdults)
        for tier in Tier.allCases { #expect(f.weights[tier.rawValue] == tier.weight, "\(tier) weight") }
        for s in f.stages {
            let tier = try #require(Tier(rawValue: s.tier))
            #expect(s.steps == tier.steps, "\(tier) steps")
            for (p, at) in s.at.enumerated() {
                #expect(Game.stage(p, tier: tier).rawValue == at.stage, "\(tier) at \(p): stage")
                #expect(Game.isFullyGrown(p, tier: tier) == at.grown, "\(tier) at \(p): grown")
                let next = Game.nextStage(p, tier: tier).map { DerivedShape.Next(into: $0.into.rawValue, from: $0.from, to: $0.to, done: $0.done, need: $0.need) }
                #expect(next == at.next, "\(tier) at \(p): next")
            }
        }
        for (n, c) in f.cases.enumerated() {
            let g = c.game.game
            let t = c.tiers
            for (species, tier) in c.tierOf { #expect(Tier.of(species, tiers: t).rawValue == tier, "case \(n): tier of \(species)") }
            let u = g.unlocks(tiers: t)
            #expect(RarityFixture.UnlocksShape(common: u.common, rare: u.rare, legendary: u.legendary, adults: u.adults) == c.unlocks, "case \(n): unlocks")
            #expect(g.eggPool(tiers: t) == c.pool, "case \(n): pool")
            #expect(g.eggsWaiting(tiers: t) == c.waiting, "case \(n): waiting")
            #expect(g.eggBlock(tiers: t).map(BlockShape.init) == c.block, "case \(n): block")
            #expect((g.buyingEgg(total: 100, id: "new", tiers: t) != nil) == c.buys, "case \(n): buys")
            for open in c.opens {
                let got = c.picks.map { g.openingEgg(open.id, pick: $0, tiers: t)?.eggs.first { $0.id == open.id }?.species ?? "-" }
                #expect(got == open.species, "case \(n): opening \(open.id)")
            }
            let rows = g.collection(tiers: t).map { RarityFixture.Row(id: $0.id, tier: $0.tier?.rawValue, stage: $0.stage.rawValue) }
            #expect(rows == c.collection, "case \(n): collection")
            // The web prototype has no rooms, so it hatches into any number of pets; here a pet
            // can't hatch with every room full. Its growth is checked with rooms to spare, the
            // rooms and where it went left out.
            var roomy = g
            roomy.owned += Scenes.all.map(\.id)
            let fed = (g.eggs + g.creatures).map { e -> GameShape? in
                let full = g.hatchesWhenFed(e.id, tiers: t) && g.scenesWithSpace.isEmpty
                guard full else { return g.feeding(total: 100, id: e.id, tiers: t).map(GameShape.init) }
                guard var grown = roomy.feeding(total: 100, id: e.id, tiers: t) else { return nil }
                grown.owned = g.owned
                grown.homes = [:]
                return GameShape(grown)
            }
            #expect(fed == c.fed, "case \(n): feeding")
        }
    }

    @Test("hidden achievements: facts, eggs earned and taken in, the pets not yet met")
    func gifts() throws {
        let f = try Fixture.load("gifts", as: GiftsFixture.self)
        #expect(f.achievements.map(\.id) == Achievements.all.map(\.id))
        #expect(f.achievements.map(\.at) == Achievements.all.map(\.at))
        #expect(f.achievements.map(\.kind) == Achievements.all.map(\.kind.rawValue))
        for (n, c) in f.cases.enumerated() {
            var g = c.game.game
            g.gifts = c.gifts
            // The prototype predates the starter egg (Game.starter), so its cases count no tasks.
            var facts = Achievements.facts(days: c.days, recurring: c.recurring, goals: c.goals, today: c.today)
            facts.tasks = 0
            #expect(GiftsFixture.FactsShape(streak: facts.streak, project: facts.project, daily: facts.daily) == c.facts, "case \(n): facts")
            #expect(Achievements.earned(facts) == c.earned, "case \(n): earned")
            #expect(g.giftsWaiting(facts, from: c.from).map { GiftsFixture.GiftShape(id: $0.id, species: $0.species ?? "") } == c.waiting, "case \(n): waiting")
            for a in c.accepted {
                let next = g.acceptingGift(a.id, eggId: "gift", facts: facts, from: c.from)
                #expect(next.map { GameShape($0).eggs } == a.eggs, "case \(n): accepting \(a.id) — eggs")
                #expect(next?.gifts == a.gifts, "case \(n): accepting \(a.id) — gifts")
            }
            #expect(g.undiscovered(from: c.from).map { GiftsFixture.Unmet(species: $0.species, from: $0.from) } == c.undiscovered, "case \(n): undiscovered")
            #expect(Game.storePets(from: c.from) == c.store, "case \(n): store pets")
            #expect(g.eggPool(from: c.from) == c.pool, "case \(n): pool")
            #expect(g.eggBlock(from: c.from).map(BlockShape.init) == c.block, "case \(n): block")
        }
    }

    @Test("where a heart goes")
    func sprites() throws {
        for c in try Fixture.load("sprites", as: [SpriteCase].self) {
            let sprite = Sprites.sprite(c.species, Stage(rawValue: c.stage)!)
            let box = Sprites.contentBox(sprite.rows, w: sprite.w, h: sprite.h)
            #expect(SpriteCase.Box(x: box.x, y: box.y, w: box.w, h: box.h) == c.box, "\(c.species)/\(c.stage) box")
            // The prototype puts it in the middle of the drawing: a lopsided pet's art says better.
            guard sprite.headX == nil else { continue }
            let head = Sprites.headAnchor(sprite)
            #expect(SpriteCase.Head(x: head.x, y: head.y) == c.head, "\(c.species)/\(c.stage) head")
        }
    }

    @Test("the daily star limit")
    func stars() throws {
        for (n, c) in try Fixture.load("stars", as: [StarsCase].self).enumerated() {
            let g = c.game
            let counts = DailyStars.counts(c.days)
            #expect(counts.untimed == c.counts.untimed && counts.byDay == c.counts.byDay, "case \(n): counts")
            let total = DailyStars.counted(c.days, game: g, today: c.today)
            #expect(total == c.total, "case \(n): counted")
            for (date, limit) in c.limits { #expect(g.dailyLimit(on: date) == limit, "case \(n): limit on \(date)") }
            let stars = g.stars(total: total)
            #expect(stars.earned == c.stars.earned && stars.spent == c.stars.spent && stars.balance == c.stars.balance,
                    "case \(n): stars")
            #expect(g.questStars == c.questStars, "case \(n): quest stars")
            let settled = g.settlingDebt(total: total).map { StarsCase.Settled(forgiven: $0.forgiven) }
            #expect(settled == c.settled, "case \(n): settled")
            for (date, quest) in c.quests {
                #expect(StarsCase.QuestShape(Quest.day(c.days, game: g, date: date)) == quest, "case \(n): quest on \(date)")
            }
            let pending = Quest.pending(c.days, game: g, today: c.today).map { StarsCase.RewardShape(date: $0.date, at: $0.at, stars: $0.stars) }
            #expect(pending == c.pending, "case \(n): pending")
            for claim in c.claims {
                let got = g.claimingReward(c.days, today: c.today, date: claim.date, at: claim.at)?.claims
                #expect(got == claim.claims, "case \(n): claiming \(claim.at) on \(claim.date)")
            }
            let started = g.startingQuest(c.days, today: c.today).map { StarsCase.Started(questFrom: $0.questFrom!, baseline: $0.baseline!) }
            #expect(started == c.started, "case \(n): starting the quest")
            for b in c.bonus {
                #expect(g.bonusState(today: c.today, allDone: b.allDone).rawValue == b.state, "case \(n): bonus state")
                #expect(g.claimingBonus(today: c.today, allDone: b.allDone)?.bonus == b.bonus, "case \(n): bonus")
            }
        }
    }
}
