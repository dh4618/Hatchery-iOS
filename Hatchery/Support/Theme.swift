import SwiftUI
import HatcheryStore

// The four colour themes, the prototype's palettes exactly. A palette is nine colours
// and five goal colours; everything else on screen is derived from those, so a theme is
// one entry here and nothing anywhere else.

enum ThemeId: String, CaseIterable, Identifiable, Sendable {
    case rosePineDawn = "rose-pine-dawn"
    case waIro = "wa-iro"
    case dracula
    case swiss

    static let fallback = ThemeId.rosePineDawn

    var id: String { rawValue }

    var nameKey: String {
        switch self {
        case .rosePineDawn: "theme.rosePineDawn"
        case .waIro: "theme.waIro"
        case .dracula: "theme.dracula"
        case .swiss: "theme.swiss"
        }
    }

    /// The room's plain wall has a tile drawn for each theme.
    var roomTile: String { "room_tile_\(rawValue.replacingOccurrences(of: "-", with: "_"))" }

    var palette: Palette {
        switch self {
        case .rosePineDawn:
            Palette(bg: 0xFAF4ED, surface: 0xFFFAF3, ink: 0x575279, muted: 0x797593, line: 0xF2E9E1,
                    accent: 0xA9536A, onAccent: 0xFFFFFF, danger: 0xB4637A,
                    goals: [0x286983, 0x56949F, 0xD7827E, 0x907AA9, 0xEA9D34])
        case .waIro:
            Palette(bg: 0xF3EEE1, surface: 0xFBF8F0, ink: 0x2E2930, muted: 0x6E6458, line: 0xE3DBC8,
                    accent: 0x5F7034, onAccent: 0xFFFFFF, danger: 0xB7282E,
                    goals: [0x2B4B65, 0x6A7B3A, 0xC0702A, 0x884898, 0x9E7A3B])
        case .dracula:
            Palette(bg: 0x282A36, surface: 0x343746, ink: 0xF8F8F2, muted: 0xA9AECB, line: 0x44475A,
                    accent: 0xBD93F9, onAccent: 0x282A36, danger: 0xFF5555,
                    goals: [0x8BE9FD, 0x50FA7B, 0xFFB86C, 0xFF79C6, 0xF1FA8C], isDark: true)
        case .swiss:
            // Black, white and one red. The one theme whose headings are a grotesque
            // rather than a serif, set bold and tight the way the style wants.
            Palette(bg: 0xFFFFFF, surface: 0xF2F2F2, ink: 0x111111, muted: 0x5C5C5C, line: 0xE3E3E3,
                    accent: 0xE30613, onAccent: 0xFFFFFF, danger: 0xE30613,
                    goals: [0x111111, 0x0057B8, 0xE30613, 0x8C8C8C, 0xF2A900], serifDisplay: false)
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
    /// Headings in a serif, as the prototype's Fraunces; Swiss turns this off.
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

    /// Tracking for headings: Swiss is set tight.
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
