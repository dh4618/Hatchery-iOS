import Foundation
import SwiftUI
import HatcheryStore

// The two languages, and the words and dates in each.

enum Language: String, CaseIterable, Identifiable, Sendable {
    case en
    case zhCN = "zh-CN"

    var id: String { rawValue }

    /// The language a phone set to Chinese starts in; anything else starts in English.
    static var fallback: Language {
        Locale.preferredLanguages.first?.hasPrefix("zh") == true ? .zhCN : .en
    }

    /// Its name in its own language, never translated: a language you can't read is exactly
    /// the one you're looking for.
    var nativeName: String {
        switch self { case .en: "English"; case .zhCN: "简体中文" }
    }

    /// British English for the month and weekday names, as the prototype's dates read.
    var locale: Locale { Locale(identifier: self == .en ? "en_GB" : "zh_CN") }
}

/// How dates are written, chosen in Preferences: the same everywhere in the app, in lists
/// and in forms. The first is the default.
enum DateStyle: String, CaseIterable, Identifiable, Sendable {
    /// "31 Jan 2027" · "2027年1月31日"
    case named
    /// "31/01/2027"
    case dayFirst = "dmy"
    /// "01/31/2027"
    case monthFirst = "mdy"
    /// "2027-01-31"
    case yearFirst = "ymd"

    var id: String { rawValue }

    var withYear: String {
        switch self { case .named: "d MMM yyyy"; case .dayFirst: "dd/MM/yyyy"; case .monthFirst: "MM/dd/yyyy"; case .yearFirst: "yyyy-MM-dd" }
    }

    var short: String {
        switch self { case .named: "d MMM"; case .dayFirst: "dd/MM"; case .monthFirst: "MM/dd"; case .yearFirst: "MM-dd" }
    }
}

struct Lang: Equatable, Sendable {
    var language: Language
    var dateStyle: DateStyle = .named

    var isEnglish: Bool { language == .en }

    /// A string, with its {name} placeholders filled in. Falls back to English for a key
    /// Chinese lacks, and to the key itself for one neither has — which is how a missing
    /// string shows up on screen rather than as a blank.
    func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        let table = language == .en ? Strings.en : Strings.zhCN
        var text = table[key] ?? Strings.en[key] ?? key
        for (name, value) in vars { text = text.replacingOccurrences(of: "{\(name)}", with: value) }
        return text
    }

    func t(_ key: String, n: Int) -> String { t(key, ["n": String(n)]) }

    /// A string only if there is one: for text that is simply left out when it doesn't
    /// exist, such as a line about a pet drawn without one.
    func maybe(_ key: String) -> String? {
        (language == .en ? Strings.en : Strings.zhCN)[key] ?? Strings.en[key]
    }

    /// For the rules that need words: the repeat summaries.
    var translate: Translate { { key, vars in self.t(key, vars) } }

    /// Monday-first, as the week strip and the weekday chips show them.
    var weekdayLetters: [String] { t("days.letters").components(separatedBy: ",") }
    var weekdayAbbr: [String] { t("days.abbr").components(separatedBy: ",") }

    // ---- dates ----

    /// "Wednesday, 18 November" · "11月18日 星期三"
    func headline(_ key: DateKey) -> String { format(key, isEnglish ? "EEEE, d MMMM" : "M月d日 EEEE") }
    /// A date in a list, without its year, in the chosen style: "18 Nov" · "11月18日" · "18/11".
    func shortDate(_ key: DateKey) -> String { format(key, dateStyle == .named && !isEnglish ? "M月d日" : dateStyle.short) }
    /// A date with its year, in the chosen style: in a form, and wherever the year matters.
    /// "18 Nov 2026" · "2026年11月18日" · "18/11/2026".
    func fullDate(_ key: DateKey) -> String { format(key, dateStyle == .named && !isEnglish ? "yyyy年M月d日" : dateStyle.withYear) }
    /// "November 2026" · "2026年11月"
    func monthYear(_ key: DateKey) -> String { format(key, isEnglish ? "MMMM yyyy" : "yyyy年M月") }

    private func format(_ key: DateKey, _ pattern: String) -> String {
        guard let date = Lang.date(key) else { return key }
        let formatter = DateFormatter()
        formatter.calendar = Lang.calendar
        formatter.timeZone = Lang.calendar.timeZone
        formatter.locale = language.locale
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    /// Midday on a date key's day, which no time zone or clock change can push onto the
    /// day either side.
    static func date(_ key: DateKey) -> Date? {
        let p = Dates.parse(key)
        return calendar.date(from: DateComponents(year: p.year, month: p.month, day: p.day, hour: 12))
    }

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }()
}

private struct LangKey: EnvironmentKey {
    static let defaultValue = Lang(language: .en)
}

extension EnvironmentValues {
    var lang: Lang {
        get { self[LangKey.self] }
        set { self[LangKey.self] = newValue }
    }
}
