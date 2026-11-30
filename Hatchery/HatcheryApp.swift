import SwiftData
import SwiftUI
import HatcheryStore

@main
struct HatcheryApp: App {
    private let container: ModelContainer
    @State private var model: AppModel

    init() {
        let container: ModelContainer
        do {
            container = try HatcheryStore.container(inMemory: Demo.isOn)
        } catch {
            // Nothing works without the store, and a half-working app could write over what
            // it failed to read. Better to stop, with the reason in the crash log.
            fatalError("Could not open the store: \(error)")
        }
        self.container = container
        let model = AppModel(ledger: Ledger(container.mainContext))
        Demo.prepare(model)
        _model = State(initialValue: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
        .modelContainer(container)
    }
}
