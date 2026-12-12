import SwiftUI
import HatcheryStore

// Two themes, Light and Dark: one app in two lights rather than four looks. They share the
// accent — the app's rose, brightened for the dark — the goal colours' order and serif
// headings, so switching between them, by hand or with the time of day, keeps everything
// where it was. A palette is nine colours and five goal colours; everything else on screen
// is derived from those.

enum ThemeId: String, CaseIterable, Identifiable, Sendable {
    case light
    case dark

    static let fallback = ThemeId.light

    /// A saved theme, including one from before there were only two: Dracula was the dark
    /// one; Rosé Pine Dawn, Wa-iro and Swiss were all light.
    static func of(_ raw: String?) -> ThemeId? {
        guard let raw, !raw.isEmpty else { return nil }
        return ThemeId(rawValue: raw) ?? (raw == "dracula" ? .dark : .light)
    }

    /// With the time of day: light from 7:00 until 19:00 by the phone's clock, dark otherwise.
    static let lightFrom = 7
    static let darkFrom = 19
    static func forHour(_ hour: Int) -> ThemeId { (lightFrom..<darkFrom).contains(hour) ? .light : .dark }

    var id: String { rawValue }

    var nameKey: String { "theme.\(rawValue)" }

    /// The room's plain wall and floor: one neutral room, by day for Light and by night for
    /// Dark (art/room/room_tile_light.png, room_tile_dark.png).
    var roomTile: String {
        switch self {
        case .light: "room_tile_light"
        case .dark: "room_tile_dark"
        }
    }

    var palette: Palette {
        switch self {
        case .light:
            // Swiss's white and greys, with the rose.
            Palette(bg: 0xFFFFFF, surface: 0xF4F2F3, ink: 0x1F1B24, muted: 0x5E5862, line: 0xE6E1E4,
                    accent: 0xA9536A, onAccent: 0xFFFFFF, danger: 0xC2413B,
                    // Pine, foam, rose, iris, gold; then cornflower, leaf and clay.
                    goals: [0x286983, 0x56949F, 0xD7827E, 0x907AA9, 0xEA9D34, 0x4C72B0, 0x5E8D4F, 0x8C6A4F])
        case .dark:
            // Dracula's greys, with the same rose brightened to read on them.
            Palette(bg: 0x282A36, surface: 0x343746, ink: 0xF8F8F2, muted: 0xA9AECB, line: 0x44475A,
                    accent: 0xEC8FA8, onAccent: 0x282A36, danger: 0xFF6E6E,
                    // Cyan, green, orange, purple, yellow; then blue, sage and tan.
                    goals: [0x8BE9FD, 0x50FA7B, 0xFFB86C, 0xBD93F9, 0xF1FA8C, 0x7AA2F7, 0xA6D189, 0xD9B48F], isDark: true)
        }
    }
}

/// One theme's colours, as hex so the pixel art can be tinted with them exactly.
struct Palette: Equatable, Sendable {
    var bgHex: UInt32
    var surfaceHex: UInt32
    var inkHex: UInt32
    var mutedHex: UInt32
    var lineHex: UInt32
    var accentHex: UInt32
    var onAccentHex: UInt32
    var dangerHex: UInt32
    var goalHexes: [UInt32]
    var isDark: Bool
    /// Headings in a serif, as the prototype's Fraunces. Both themes keep it on.
    var serifDisplay: Bool

    init(bg: UInt32, surface: UInt32, ink: UInt32, muted: UInt32, line: UInt32, accent: UInt32,
         onAccent: UInt32, danger: UInt32, goals: [UInt32], isDark: Bool = false, serifDisplay: Bool = true) {
        bgHex = bg; surfaceHex = surface; inkHex = ink; mutedHex = muted; lineHex = line
        accentHex = accent; onAccentHex = onAccent; dangerHex = danger; goalHexes = goals
        self.isDark = isDark; self.serifDisplay = serifDisplay
    }

    var bg: Color { Color(hex: bgHex) }
    var surface: Color { Color(hex: surfaceHex) }
    var ink: Color { Color(hex: inkHex) }
    var muted: Color { Color(hex: mutedHex) }
    var line: Color { Color(hex: lineHex) }
    var accent: Color { Color(hex: accentHex) }
    var onAccent: Color { Color(hex: onAccentHex) }
    var danger: Color { Color(hex: dangerHex) }

    // Tints rather than palette entries, so a theme never states them.
    var accentSoft: Color { accent.opacity(0.12) }
    var mutedSoft: Color { muted.opacity(0.12) }
    var scrim: Color { Color(hex: bgHex).opacity(0.78) }

    /// A goal's colour by its slot; nil — a task with no goal — is muted.
    func goal(_ slot: Int?) -> Color {
        guard let slot, goalHexes.indices.contains(slot) else { return muted }
        return Color(hex: goalHexes[slot])
    }

    // ---- type ----

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    /// Headings: the date, titles, the wordmark.
    func display(_ size: CGFloat, weight: Font.Weight? = nil) -> Font {
        .system(size: size, weight: weight ?? (serifDisplay ? .semibold : .bold), design: serifDisplay ? .serif : .default)
    }

    /// Counts and times, so digits don't jitter as they change.
    func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// The game's own type — stars, the quest, rewards, prices, pet names: the parts made of
    /// pixels, and nothing read all day. Pixelify Sans is bundled (Hatchery/Fonts) and is
    /// Latin-only, so Chinese falls through to the system face glyph by glyph. The same in
    /// every theme.
    func pixel(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Pixelify Sans", size: size).weight(weight).monospacedDigit()
    }

    /// Tracking for headings: a grotesque is set tight.
    var displayTracking: CGFloat { serifDisplay ? 0 : -0.4 }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = ThemeId.fallback.palette
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
