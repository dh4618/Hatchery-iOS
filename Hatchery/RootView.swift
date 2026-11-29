import SwiftData
import SwiftUI
import HatcheryStore

/// Watches every saved record and hands the screens what they add up to.
///
/// The queries are what keep the app live: they update when anything is saved, here or —
/// once iCloud is on — on another device, and the snapshot is rebuilt from them. So no
/// screen holds a copy of anything; each reads the snapshot and changes things through the
/// ledger.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query private var goals: [GoalRecord]
    @Query private var repeats: [RepeatRecord]
    @Query private var presets: [PresetRecord]
    @Query private var tasks: [TaskRecord]
    @Query private var ticks: [TickRecord]
    @Query private var skips: [SkipRecord]
    @Query private var games: [GameRecord]

    var body: some View {
        StorageCheckView(
            snapshot: Snapshot(goals: goals, repeats: repeats, presets: presets, tasks: tasks,
                               ticks: ticks, skips: skips, games: games),
            ledger: Ledger(context)
        )
    }
}
