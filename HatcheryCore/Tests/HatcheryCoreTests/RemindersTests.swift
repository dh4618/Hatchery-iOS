import Testing
@testable import HatcheryCore

@Suite struct RemindersTests {
    let today = "2026-12-02"
    func ticked(_ keys: [DateKey]) -> [DateKey: Day] {
        Dictionary(uniqueKeysWithValues: keys.map { ($0, Day(completed: ["x": true])) })
    }
    func ago(_ n: Int) -> DateKey { Dates.addDays(today, -n) }

    @Test func aStreakNotYetKeptTodayIsRemindedAtThree() {
        let days = ticked([ago(1), ago(2), ago(3)])
        #expect(Reminders.nextStreak(days: days, today: today, hour: 9) == .init(day: today, streak: 3))
        #expect(Reminders.nextStreak(days: days, today: today, hour: 14) == .init(day: today, streak: 3))
        #expect(Reminders.nextStreak(days: days, today: today, hour: 15) == nil, "3pm has come: today's has gone")
    }

    @Test func aDayAlreadyTickedWaitsForTomorrow() {
        let days = ticked([today, ago(1)])
        #expect(Reminders.nextStreak(days: days, today: today, hour: 9) == .init(day: Dates.addDays(today, 1), streak: 2))
        #expect(Reminders.nextStreak(days: days, today: today, hour: 20) == .init(day: Dates.addDays(today, 1), streak: 2))
    }

    @Test func noStreakNoReminder() {
        #expect(Reminders.nextStreak(days: [:], today: today, hour: 9) == nil)
        #expect(Reminders.nextStreak(days: ticked([ago(2), ago(3)]), today: today, hour: 9) == nil, "broken yesterday")
        #expect(Reminders.nextStreak(days: ticked([today]), today: today, hour: 9) == .init(day: Dates.addDays(today, 1), streak: 1),
                "ticking today starts one, worth keeping tomorrow")
    }
}
