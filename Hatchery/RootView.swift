import Combine
import SwiftUI
import HatcheryStore

/// Hands the screens what everything saved adds up to.
///
/// The app model keeps the snapshot current — rebuilt whenever the store says something
/// changed, here or, once signed in, on another device — and the world is worked out from
/// it. So no screen holds a copy of anything; each reads the world and changes things
/// through the app model.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let world = World(snapshot: model.snapshot, today: model.today)
        AppShell()
            .environment(\.world, world)
            .environment(\.palette, model.palette)
            .environment(\.lang, model.lang)
            .preferredColorScheme(model.palette.colorScheme)
            .onAppear { model.settle() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.refreshToday() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                model.refreshToday()
            }
            // Each minute: the time-of-day theme turns over on the hour, not when the app is
            // next opened.
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                model.refreshToday()
            }
    }
}
