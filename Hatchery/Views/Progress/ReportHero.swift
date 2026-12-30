import SwiftUI
import HatcheryStore

/// The good news, over the week or the month: a pet in a ring, how much was finished, and the
/// biggest news on a card of its own — a mission done, or else a longest streak. The week's
/// ring is its seven days, each filling as that day is done; the month's is one, filled as far
/// as its repeats were. The misses are in the list below, for whoever wants them.
struct ReportHero: View {
    let recap: Recap
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(spacing: 0) {
            if recap.period.kind == .week { weekRing } else { monthRing }
            Text(headline).font(palette.display(24)).foregroundStyle(palette.ink).padding(.top, 10)
            if !sentence.isEmpty { Text(sentence).font(palette.ui(14)).foregroundStyle(palette.muted).padding(.top, 3) }
            HStack(spacing: 20) { facts }.padding(.top, 12)
            if recap.period.isCurrent && world.streak.current > 0 && !world.streak.includesToday {
                Text(lang.t("streak.keepGoing")).font(palette.ui(12)).foregroundStyle(palette.muted).padding(.top, 4)
            }
            news
            if recap.offersToday {
                Button {
                    model.selectedDate = world.today
                    model.tab = .day
                } label: {
                    Text(lang.t("report.leftToday")).frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButtonStyle(size: 14))
                .padding(.top, 14)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var portrait: some View {
        PixelView(sprite: world.rememberingPet.map { Sprites.sprite($0.species, $0.stage) } ?? Sprites.mysteryEgg, size: 88)
    }

    // ---- the ring ----

    private static let radius: CGFloat = 92
    private static let day: CGFloat = 42

    /// The week's days round the pet, Monday at the top and on clockwise. A day fills with what
    /// was done of it, and turns solid once that was everything.
    private var weekRing: some View {
        ZStack {
            Circle().strokeBorder(palette.line, lineWidth: 2).frame(width: Self.radius * 2, height: Self.radius * 2)
            portrait
            ForEach(0 ..< 7, id: \.self) { i in
                let angle = 2 * Double.pi * Double(i) / 7 - .pi / 2
                dayCircle(i)
                    .frame(width: Self.day, height: Self.day)
                    // The ring stops short of each day.
                    .padding(4)
                    .background(palette.bg, in: Circle())
                    .offset(x: Self.radius * CGFloat(cos(angle)), y: Self.radius * CGFloat(sin(angle)))
            }
        }
        .frame(width: Self.radius * 2 + Self.day, height: Self.radius * 2 + Self.day)
    }

    @ViewBuilder
    private func dayCircle(_ i: Int) -> some View {
        let fill = i < recap.days.count ? recap.days[i] : nil
        let letter = Text(lang.weekdayLetters[i]).font(palette.ui(14, weight: .semibold))
        ZStack {
            if let fill, fill.isFull {
                Circle().fill(palette.accent)
                letter.foregroundStyle(palette.onAccent)
            } else if let fill, fill.total > 0 {
                Ring(done: fill.done, total: fill.total, color: palette.accent, width: 4) {
                    letter.foregroundStyle(fill.done > 0 ? palette.accent : palette.muted)
                }
            } else {
                Circle().strokeBorder(palette.line, lineWidth: 2)
                letter.foregroundStyle(palette.muted.opacity(0.6))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fill.map { lang.t("report.dayAria", ["day": lang.weekdayAbbr[i], "done": "\($0.done)", "due": "\($0.total)"]) } ?? "")
        .accessibilityHidden(fill == nil)
    }

    private var monthRing: some View {
        // With no repeats there is nothing it could have missed.
        let none = recap.report.due == 0
        return Ring(done: none ? min(recap.ticked, 1) : recap.report.done, total: none ? 1 : recap.report.due, color: palette.accent, width: 12) { portrait }
            .frame(width: 156, height: 156)
    }

    // ---- the words ----

    private var headline: String {
        switch recap.ticked {
        case 0 where recap.period.isCurrent: lang.t("report.nothingYet")
        case 0: lang.t(recap.period.kind == .week ? "report.quietWeek" : "report.quietMonth")
        case 1: lang.t("report.finishedOne")
        default: lang.t("report.finished", n: recap.ticked)
        }
    }

    /// One short sentence. A month says what its ring shows; a week, more than last time, or
    /// else its busiest day, or how much of its repeats was done once that is good to hear.
    private var sentence: String {
        let week = recap.period.kind == .week
        if recap.ticked == 0 { return recap.period.isCurrent ? lang.t("report.startToday") : "" }
        if let percent = recap.percent, !week { return lang.t("report.repeats", ["pct": "\(percent)"]) }
        if let more = recap.more {
            return lang.t((week ? "report.moreWeek" : "report.moreMonth") + (recap.period.isCurrent ? "SoFar" : ""), n: more)
        }
        if let busiest = recap.busiest {
            let day = week ? lang.weekdayAbbr[Dates.dayNumber(busiest.date) - Dates.dayNumber(recap.period.start)] : lang.shortDate(busiest.date)
            return lang.t("report.busiest", ["day": day, "n": "\(busiest.count)"])
        }
        if let percent = recap.percent, percent >= Recap.saysPercentFrom { return lang.t("report.repeats", ["pct": "\(percent)"]) }
        return lang.t("report.counts")
    }

    @ViewBuilder
    private var facts: some View {
        // The streak is a running fact about today, so an earlier week or month has none; and a
        // record on the card below has said it already.
        if recap.period.isCurrent && (!recap.finished.isEmpty || recap.record == nil) {
            let streak = world.streak
            let live = streak.current > 0
            // The best run only earns its space once it is better than now.
            fact(live ? lang.t("streak.days", n: streak.current) : lang.t("streak.none"),
                 more: live && streak.longest > streak.current ? lang.t("report.best", n: streak.longest) : "") {
                Image(systemName: "flame.fill").font(.system(size: 14)).foregroundStyle(live ? palette.accent : palette.muted)
            }
        }
        if recap.stars > 0 {
            fact(recap.stars == 1 ? lang.t("report.starsOne") : lang.t("report.stars", n: recap.stars), more: "") {
                PixelView(sprite: Sprites.star, size: 15, tint: palette.accentHex)
            }
        }
    }

    private func fact(_ text: String, more: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 6) {
            icon()
            Text(text).font(palette.ui(14, weight: .semibold)).foregroundStyle(palette.ink)
            if !more.isEmpty { Text(more).font(palette.ui(14)).foregroundStyle(palette.muted) }
        }
        .accessibilityElement(children: .combine)
    }

    // ---- the biggest news ----

    @ViewBuilder
    private var news: some View {
        if let first = recap.finished.first {
            let one = recap.finished.count == 1
            newsCard(one ? lang.t("report.missionFinished", ["name": first.goal.name]) : lang.t("report.missionsDone", n: recap.finished.count),
                     one ? about(first) : recap.finished.map(\.goal.name).joined(separator: lang.isEnglish ? ", " : "、"), ticked: true) {
                PixelView(sprite: Sprites.chestOpen, size: 28, tint: palette.accentHex)
            }
        } else if let record = recap.record {
            newsCard(lang.t("report.record"), lang.t("report.recordDays", ["n": "\(record.days)", "was": "\(record.was)"]), ticked: false) {
                Image(systemName: "flame.fill").font(.system(size: 23)).foregroundStyle(palette.accent).frame(width: 28)
            }
        }
    }

    private func about(_ m: Recap.Mission) -> String {
        let date = lang.shortDate(m.finished ?? recap.period.last)
        switch m.done {
        case 0: return date
        case 1: return lang.t("report.missionTasksOne", ["date": date])
        default: return lang.t("report.missionTasks", ["n": "\(m.done)", "date": date])
        }
    }

    private func newsCard(_ title: String, _ text: String, ticked: Bool, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(palette.ui(15, weight: .semibold)).foregroundStyle(palette.ink)
                Text(text).font(palette.ui(13)).foregroundStyle(palette.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if ticked { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.accent) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 14))
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }
}

/// A ring filled as far as `done` goes into `total`, from the top.
struct Ring<Content: View>: View {
    let done: Int
    let total: Int
    let color: Color
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.16), lineWidth: width).padding(width / 2)
            if done > 0 && total > 0 {
                Circle()
                    .trim(from: 0, to: CGFloat(done) / CGFloat(total))
                    .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(width / 2)
            }
            content
        }
    }
}
