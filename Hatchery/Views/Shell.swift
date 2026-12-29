import SwiftUI
import UIKit
import HatcheryStore

/// The tabs, the header over each of them, and everything that opens over them.
struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.world) private var world
    /// How far up from the foot of the screen the tab bar reaches, as the tabs measure it:
    /// where the Undo bar sits.
    @State private var tabBarTop: CGFloat = 83
    /// The whole app's own bottom safe area (the home indicator), which the Undo bar already
    /// stands on: the tab bar's top is that much less above it.
    @State private var shellBottom: CGFloat = 34

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            DayPage()
                .measuresTabBar($tabBarTop)
                .tabItem { Label(lang.t("tab.day"), systemImage: "calendar") }
                .tag(AppTab.day)
            MissionsPage()
                .measuresTabBar($tabBarTop)
                .tabItem { Label(lang.t("tab.missions"), systemImage: "flag") }
                .tag(AppTab.missions)
            PetPage()
                .measuresTabBar($tabBarTop)
                .tabItem { Label { Text(lang.t("tab.pet")) } icon: { petIcon } }
                .tag(AppTab.pet)
            StorePage()
                .measuresTabBar($tabBarTop)
                .tabItem { Label(lang.t("tab.store"), systemImage: "storefront") }
                .tag(AppTab.store)
            ProgressPage()
                .measuresTabBar($tabBarTop)
                .tabItem { Label(lang.t("tab.progress"), systemImage: "chart.bar") }
                .tag(AppTab.progress)
        }
        .tint(palette.accent)
        // Over the whole app, just above the tabs, as the popups are: in each tab's own bottom
        // inset, as it was, it never appeared on a phone.
        .overlay(alignment: .bottom) {
            UndoBar()
                .padding(.bottom, max(0, tabBarTop - shellBottom))
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { shellBottom = $0 }
        // Not while the account is still arriving.
        .overlay {
            if model.isStoreComplete, let chest = world.chests.first {
                // A finished mission's chest covers everything until it is opened.
                MissionChestPopup(chest: chest)
            } else if model.isStoreComplete, let gift = world.gift, world.giftFits {
                // A hidden achievement's egg, once there is room.
                GiftPopup(gift: gift)
            }
        }
        // A quest milestone: a banner under the header that collects itself.
        .overlay(alignment: .top) {
            RewardBanner(next: model.isStoreComplete ? world.pending.first : nil)
                .padding(.top, 64)
        }
        .overlay { StarFlightLayer().allowsHitTesting(false).ignoresSafeArea() }
        .sheet(isPresented: $model.showQuest) {
            QuestSheet()
                .ambient(model: model, world: world, palette: palette, lang: lang)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $model.showCalendar) {
            CalendarSheet()
                .ambient(model: model, world: world, palette: palette, lang: lang)
                .presentationDetents([.height(500), .large])
        }
        .sheet(isPresented: $model.showPlanDay) {
            PlanDaySheet()
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .sheet(item: $model.planning) { item in
            PlanSheet(item: item)
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .sheet(item: $model.editingMission) { draft in
            MissionFormSheet(draft: draft)
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .sheet(item: $model.editingCategory) { draft in
            CategoryFormSheet(draft: draft)
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .sheet(isPresented: $model.showAlbum) {
            AlbumView()
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .presenters(inSettings: true)
                .ambient(model: model, world: world, palette: palette, lang: lang)
        }
        .presenters(inSettings: false)
    }

    @Environment(\.colorScheme) private var colorScheme

    /// The Pet tab's egg, with a small dot when the starter egg can be opened or hatched, or something
    /// bought is waiting to be seen there.
    private var petIcon: Image {
        guard world.starterReady || model.unseen != nil || model.newBox else { return PixelCache.tabIcon(Sprites.mysteryEgg) }
        let style = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        let egg = model.tab == .pet ? UIColor(palette.accent) : UIColor.label.resolvedColor(with: style)
        return PixelCache.tabIcon(Sprites.mysteryEgg, color: egg, dot: UIColor.systemRed.resolvedColor(with: style))
    }
}

/// The header every tab has: the app's face, its name, the stars and the gear.
struct HeaderBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.world) private var world
    /// The day on screen is finished: the face hops.
    var cheer = false

    var body: some View {
        HStack(spacing: 10) {
            // The way to change it: the album, where it is chosen.
            Button { model.showAlbum = true } label: {
                Cheering(on: cheer) {
                    PixelView(sprite: world.faceSprite, size: 38)
                }
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lang.t("game.faceAria"))
            VStack(alignment: .leading, spacing: 0) {
                Text(lang.t("app.name"))
                    .font(palette.display(22, weight: .black))
                    .tracking(lang.isEnglish ? -0.4 : 0)
                    .foregroundStyle(palette.ink)
                Text(lang.t("app.tagline"))
                    .font(palette.display(12, weight: .regular))
                    .italic(lang.isEnglish)
                    .foregroundStyle(palette.muted)
            }
            Spacer(minLength: 8)
            StarCounter()
            Button {
                model.showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(palette.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lang.t("manage.title"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(palette.bg)
    }
}

/// The stars, in the header so a flying star always has somewhere to land. The ring round
/// the star is today's quest; tapping it opens the quest, which is where stars come from.
struct StarCounter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.world) private var world
    @State private var squeeze: CGFloat = 1

    var body: some View {
        Button {
            model.showQuest = true
        } label: {
            HStack(spacing: 4) {
                QuestRing(ticked: world.quest.ticked) {
                    PixelView(sprite: Sprites.starSmall, size: 14)
                }
                // Holds back the stars still in the air, so the number goes up as each one
                // lands rather than before it arrives.
                CountedStars(target: max(0, world.balance - model.flights.filter { !$0.egg }.count))
                    .font(palette.pixel(15, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }
            .padding(.leading, 1)
            .padding(.trailing, 9)
            .padding(.vertical, 1)
            .background(palette.accentSoft, in: Capsule())
            .scaleEffect(squeeze)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(lang.t("quest.title")): \(lang.t(world.quest.ticked == 1 ? "quest.tickedOne" : "quest.ticked", n: world.quest.ticked))")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if model.tab == .day || model.counterFrame == .zero { model.counterFrame = frame }
        }
        .onChange(of: model.landings) {
            // Three held frames rather than a smooth bounce: the counter is made of
            // pixels, and a sprite squashes on a frame boundary.
            Task { @MainActor in
                squeeze = 1
                try? await Task.sleep(for: .milliseconds(122))
                squeeze = 1.15
                try? await Task.sleep(for: .milliseconds(119))
                squeeze = 0.95
                try? await Task.sleep(for: .milliseconds(119))
                squeeze = 1
            }
        }
    }
}

/// A gentle stepped hop while `on`.
struct Cheering<Content: View>: View {
    let on: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if on && !reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                content.offset(y: t >= 0.15 && t < 0.4 ? -3 : 0)
            }
        } else {
            content
        }
    }
}

/// A tab's page: the header, then its content scrolling under it.
struct TabScaffold<Content: View>: View {
    var cheer = false
    @ViewBuilder let content: Content
    @Environment(\.palette) private var palette
    @Environment(AppModel.self) private var model
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(cheer: cheer)
            if let problem = model.saveError {
                VStack(alignment: .leading, spacing: 4) {
                    Text("⚠ " + lang.t("error.notSaving")).font(palette.ui(13, weight: .semibold))
                    Text(problem).font(palette.ui(12))
                }
                .foregroundStyle(palette.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(palette.danger.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            content
        }
        .background(palette.bg.ignoresSafeArea())
    }
}

// ---- what opens over the tabs ----

extension View {
    /// The task form, the backup sheets and the confirmations. Attached twice — to the
    /// tabs, and to Settings — and live in whichever is on top, since a sheet can only be
    /// shown from the screen that is showing.
    func presenters(inSettings: Bool) -> some View {
        modifier(Presenters(inSettings: inSettings))
    }

    /// The model, the world, the theme and the language, carried into a sheet.
    func ambient(model: AppModel, world: World, palette: Palette, lang: Lang) -> some View {
        self
            .environment(model)
            .environment(\.world, world)
            .environment(\.palette, palette)
            .environment(\.lang, lang)
            .preferredColorScheme(palette.colorScheme)
            .tint(palette.accent)
    }
}

private struct Presenters: ViewModifier {
    let inSettings: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.world) private var world

    func body(content: Content) -> some View {
        let active = inSettings == model.showSettings
        let confirm = active ? model.confirm : nil
        content
            .sheet(item: Binding(get: { active ? model.taskDraft : nil }, set: { model.taskDraft = $0 })) { draft in
                TaskFormView(draft: draft)
                    .ambient(model: model, world: world, palette: palette, lang: lang)
            }
            .sheet(item: Binding(get: { active ? model.backup : nil }, set: { model.backup = $0 })) { kind in
                BackupView(kind: kind)
                    .ambient(model: model, world: world, palette: palette, lang: lang)
            }
            .alert(confirm?.message ?? "",
                   isPresented: Binding(get: { confirm != nil }, set: { if !$0 { model.confirm = nil } }),
                   presenting: confirm) { c in
                Button(c.label, role: c.destructive ? .destructive : nil) { c.action() }
                Button(lang.t("common.cancel"), role: .cancel) {}
            }
    }
}

/// "Deleted “Call the plumber” · Undo", for a few seconds after a delete, just above the tabs;
/// the Day tab's + button moves up out of its way.
struct UndoBar: View {
    /// Its height, with the space around it.
    static let height: CGFloat = 58
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        if let undo = model.undo {
            HStack(spacing: 8) {
                Text(undo.message)
                    .font(palette.ui(14))
                    .foregroundStyle(palette.bg)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Button(lang.t("undo.action")) { model.takeBack() }
                    .font(palette.ui(14, weight: .semibold))
                    .foregroundStyle(palette.bg)
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .padding(.vertical, 12)
            .background(palette.ink, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: undo.id) {
                guard !model.holdUndo else { return }
                try? await Task.sleep(for: .seconds(5))
                if model.undo?.id == undo.id { model.undo = nil }
            }
        }
    }
}

private extension View {
    /// The tab bar's top, from the foot of the screen: a tab's bottom safe area, which is the
    /// tab bar and what is under it.
    func measuresTabBar(_ top: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { if $0 > 0 { top.wrappedValue = $0 } }
    }
}
