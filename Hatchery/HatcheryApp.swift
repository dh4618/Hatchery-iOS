import SwiftData
import SwiftUI
import HatcheryStore

@main
struct HatcheryApp: App {
    private let container: ModelContainer

    init() {
        do {
            container = try HatcheryStore.container()
        } catch {
            // Nothing works without the store, and a half-working app could write over what
            // it failed to read. Better to stop, with the reason in the crash log.
            fatalError("Could not open the store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
