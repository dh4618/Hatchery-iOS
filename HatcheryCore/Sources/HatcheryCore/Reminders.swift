// When the streak reminder goes off.
//
// At 3pm, if a streak would end at midnight because nothing has been ticked today. No streak,
// no reminder: there is nothing to keep. The phone can't run this at 3pm itself, so the app
// asks it whenever the log changes and leaves one notification waiting for the answer.

public enum Reminders {
    /// The hour, by the phone's clock, the streak reminder goes off.
    public static let streakHour = 15

    /// A reminder to leave waiting: the day it goes off, at `streakHour`, and the streak it is
    /// about, as it will stand then.
    public struct Streak: Hashable, Sendable {
        public var day: DateKey
        public var streak: Int
        public init(day: DateKey, streak: Int) { self.day = day; self.streak = streak }
    }

    /// The next streak reminder, or nil for none.
    /// - Today already ticked: tomorrow, when today's streak would be the one at stake.
    /// - Nothing ticked today, before 3pm, with a streak running to yesterday: today.
    /// - Otherwise none: past 3pm today's has gone, and with no streak there is nothing to
    ///   remind about. Ticking something later asks again, and gets tomorrow's.
    public static func nextStreak(days: [DateKey: Day], today: DateKey, hour: Int) -> Streak? {
        let streak = HatcheryCore.Streak(days: days, today: today)
        if streak.includesToday { return Streak(day: Dates.addDays(today, 1), streak: streak.current) }
        if hour < streakHour && streak.current > 0 { return Streak(day: today, streak: streak.current) }
        return nil
    }
}
