// When a pet sleeps, as the web app's game.js has it.
//
// With "Pets can sleep" on, a pet sleeps through its sleeping hours: a daytime pet from 21:00 to
// 7:00, a nocturnal one (the art says which: Sprites.nocturnal) from 9:00 to 17:00, by the
// phone's clock. Asleep, it shows its blink frame, keeps still, wears a zzz, and a tap does
// nothing. An egg never sleeps: it has no eyes to close.

public enum Sleep {
    /// [from, until), by the hour, wrapping past midnight.
    public static let day = (from: 21, until: 7)
    public static let nocturnal = (from: 9, until: 17)

    public static func isAsleep(_ species: String?, stage: Stage, hour: Int,
                                nocturnal: [String] = Sprites.nocturnal) -> Bool {
        guard let species, stage != .egg else { return false }
        let hours = nocturnal.contains(species) ? Self.nocturnal : day
        return hours.from < hours.until
            ? hour >= hours.from && hour < hours.until
            : hour >= hours.from || hour < hours.until
    }
}
