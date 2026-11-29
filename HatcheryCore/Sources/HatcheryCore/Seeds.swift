// Stable pseudo-random numbers from an id: the same id gives the same numbers on every
// render, on every device, for ever. This is how a pet keeps its own blink rhythm, its
// own gait and its own spot in a crowd without any of that being stored.
//
// Bit for bit the prototype's seeds.js, and the parity fixtures hold the two to each
// other — so a change here shows up as a failing test rather than as every pet quietly
// moving to a new spot.

public enum Seeds {
    /// Avalanche mix (murmur3's finalizer). A plain `h * 31 + char` hash is not enough:
    /// ids minted in the same session differ in a character or two, and with a weak hash
    /// their positions landed within a couple of percent of each other.
    public static func mix(_ n: UInt32) -> UInt32 {
        var h = n
        h = (h ^ (h >> 16)) &* 2_246_822_507
        h = (h ^ (h >> 13)) &* 3_266_489_909
        return h ^ (h >> 16)
    }

    /// Each quantity a caller needs comes from its own re-mix of the seed, so they vary
    /// independently instead of moving together. `index` names which quantity.
    public static func at(_ seed: UInt32, _ index: Int) -> UInt32 {
        mix(seed &+ UInt32(truncatingIfNeeded: index) &* 0x9E37_79B9)
    }

    /// One creature, one number, wherever it is drawn. FNV-1a over the characters, then
    /// the mix above.
    ///
    /// "Characters" as JavaScript iterates them: one step per code point, hashing that
    /// code point's first UTF-16 unit. Ids are plain ASCII, where that is just the
    /// character; the rule matters only for agreeing with the web app on anything else.
    public static func fromId(_ id: String) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for scalar in id.unicodeScalars {
            let v = scalar.value
            let unit = v > 0xFFFF ? 0xD800 + ((v - 0x10000) >> 10) : v
            h = (h ^ unit) &* 16_777_619
        }
        return mix(h)
    }
}
