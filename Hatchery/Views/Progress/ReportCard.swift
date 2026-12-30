import SwiftUI
import HatcheryStore

/// The pet's report, over the week or the month: how much was finished, the biggest news in a
/// band of its own — a mission done, or else a longest streak — and the smaller wins under it.
/// Only good news: the misses are in the list below, for whoever wants them.
struct ReportCard: View {
    let recap: Recap
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    private static let gold: UInt32 = 0xE0A23C

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                portrait
                VStack(alignment: .leading, spacing: 3) {
                    Text(world.rememberingPet.map { lang.t("report.title", ["pet": world.creatureName($0.species, lang)]) } ?? lang.t("report.titleNoPet"))
                        .font(palette.pixel(13, weight: .semibold))
                        .foregroundStyle(palette.accent)
                    Text(headline).font(palette.display(20)).foregroundStyle(palette.ink)
                    if !sentence.isEmpty { Text(sentence).font(palette.ui(13)).foregroundStyle(palette.muted) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            news
            VStack(spacing: 7) { wins }
            if recap.offersToday {
                Button {
                    model.selectedDate = world.today
                    model.tab = .day
                } label: {
                    Text(lang.t("report.leftToday")).frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButtonStyle(size: 14))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelCard(on: true, padding: 14)
    }

    private var portrait: some View {
        let party = !recap.finished.isEmpty || recap.record != nil
        return PixelView(sprite: world.rememberingPet.map { Sprites.sprite($0.species, $0.stage) } ?? Sprites.mysteryEgg, size: 72)
            .padding(.top, party ? 12 : 0)
            .frame(width: 80)
            .overlay(alignment: .topLeading) {
                if party { PixelView(sprite: Sprites.sparkle, size: 14, tint: Self.gold).offset(x: 2) }
            }
            .overlay(alignment: .topTrailing) {
                if party {
                    PixelView(sprite: Sprites.sparkle, size: 14, tint: palette.accentHex).offset(x: -10, y: -4)
                    PixelView(sprite: Sprites.sparkle, size: 10, tint: Self.gold).offset(x: 2, y: 14)
                }
            }
    }

    private var headline: String {
        switch recap.ticked {
        case 0 where recap.period.isCurrent: lang.t("report.nothingYet")
        case 0: lang.t(recap.period.kind == .week ? "report.quietWeek" : "report.quietMonth")
        case 1: lang.t("report.finishedOne")
        default: lang.t("report.finished", n: recap.ticked)
        }
    }

    /// Two short sentences at most: more than last time, or else the busiest day; and how much
    /// of the repeats was done, once that is good to hear.
    private var sentence: String {
        let week = recap.period.kind == .week
        if recap.ticked == 0 { return recap.period.isCurrent ? lang.t("report.startToday") : "" }
        var said: [String] = []
        if let more = recap.more {
            said.append(lang.t((week ? "report.moreWeek" : "report.moreMonth") + (recap.period.isCurrent ? "SoFar" : ""), n: more))
        } else if let busiest = recap.busiest {
            let day = week ? lang.weekdayAbbr[Dates.dayNumber(busiest.date) - Dates.dayNumber(recap.period.start)] : lang.shortDate(busiest.date)
            said.append(lang.t("report.busiest", ["day": day, "n": "\(busiest.count)"]))
        }
        if let percent = recap.percent, percent >= Recap.saysPercentFrom { said.append(lang.t("report.repeats", ["pct": "\(percent)"])) }
        if said.isEmpty { said.append(lang.t("report.counts")) }
        return said.joined(separator: lang.isEnglish ? " " : "")
    }

    @ViewBuilder
    private var news: some View {
        if let first = recap.finished.first {
            let one = recap.finished.count == 1
            band(one ? lang.t("chest.missionTitle") : lang.t("report.missionsDone", n: recap.finished.count),
                 one ? named(first) : recap.finished.map(\.goal.name).joined(separator: lang.isEnglish ? ", " : "、"),
                 trailing: one ? first.finished.map(lang.shortDate) ?? "" : "") {
                PixelView(sprite: Sprites.chestOpen, size: 34, tint: palette.onAccentHex)
            }
        } else if let record = recap.record {
            band(lang.t("report.record"), lang.t("report.recordDays", n: record.days), trailing: lang.t("report.recordWas", n: record.was)) {
                Image(systemName: "flame.fill").font(.system(size: 26)).foregroundStyle(palette.onAccent)
            }
        }
    }

    private func named(_ m: Recap.Mission) -> String {
        switch m.done {
        case 0: m.goal.name
        case 1: lang.t("chest.missionTasksOne", ["name": m.goal.name])
        default: lang.t("chest.missionTasks", ["name": m.goal.name, "n": "\(m.done)"])
        }
    }

    /// The period's biggest news, in the accent colour.
    private func band(_ title: String, _ text: String, trailing: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(palette.pixel(16, weight: .semibold))
                Text(text).font(palette.ui(13))
            }
            Spacer(minLength: 0)
            if !trailing.isEmpty { Text(trailing).font(palette.ui(12)).opacity(0.85).lineLimit(1) }
        }
        .foregroundStyle(palette.onAccent)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(palette.accent)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var wins: some View {
        // The streak is a running fact about today, so an earlier week or month has none; and a
        // record in the band has said it already.
        if recap.period.isCurrent && (!recap.finished.isEmpty || recap.record == nil) {
            let live = world.streak.current > 0
            win(live ? lang.t("streak.days", n: world.streak.current) : lang.t("streak.none"), trailing: streakNote) {
                Image(systemName: "flame.fill").font(.system(size: 15)).foregroundStyle(live ? palette.accent : palette.muted)
            }
        }
        if let row = recap.everyTime {
            win(lang.t("report.everyTime", ["name": row.name]), trailing: lang.t("report.outOf", ["done": "\(row.done)", "due": "\(row.due)"])) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(palette.accent)
            }
        }
        if recap.stars > 0 {
            win(recap.stars == 1 ? lang.t("report.starsOne") : lang.t("report.stars", n: recap.stars), trailing: "") {
                PixelView(sprite: Sprites.star, size: 16, tint: palette.accentHex)
            }
        }
    }

    private var streakNote: String {
        let streak = world.streak
        if streak.current == 0 { return lang.t("streak.startToday") }
        if !streak.includesToday { return lang.t("streak.keepGoing") }
        // The best run only earns its space once it is better than now.
        return streak.longest > streak.current ? lang.t("report.best", n: streak.longest) : ""
    }

    private func win(_ text: String, trailing: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 8) {
            icon().frame(width: 20, height: 20)
            Text(text).font(palette.ui(14)).foregroundStyle(palette.ink)
            Spacer(minLength: 0)
            if !trailing.isEmpty {
                Text(trailing).font(palette.ui(12)).foregroundStyle(palette.muted).multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
