import Combine
import SwiftData
import SwiftUI
import HatcheryStore

/// Watches every saved record and hands the screens what they add up to.
///
/// The queries are what keep the app live: they update when anything is saved, here or —
/// once iCloud is on — on another device, and the world is rebuilt from them. So no
/// screen holds a copy of anything; each reads the world and changes things through the
/// app model, which goes through the ledger.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Query private var goals: [GoalRecord]
    @Query private var repeats: [RepeatRecord]
    @Query private var presets: [PresetRecord]
    @Query private var tasks: [TaskRecord]
    @Query private var ticks: [TickRecord]
    @Query private var skips: [SkipRecord]
    @Query private var games: [GameRecord]

    var body: some View {
        let world = World(
            snapshot: Snapshot(goals: goals, repeats: repeats, presets: presets, tasks: tasks,
                               ticks: ticks, skips: skips, games: games),
            today: model.today
        )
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
    }
}
