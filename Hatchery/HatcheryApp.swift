import SwiftData
import SwiftUI
import HatcheryStore

@main
struct HatcheryApp: App {
    /// Kept for as long as the app runs: the phone's store lives in it.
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
        // Accounts only with this build's Firebase settings, and never for the demo, which
        // must not touch anyone's account.
        let accounts = Demo.isOn ? nil : Accounts.start()
        let model = AppModel(local: LocalStore(Ledger(container.mainContext)), accounts: accounts)
        Demo.prepare(model)
        _model = State(initialValue: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                // Google's sign-in comes back to the app through a URL.
                .onOpenURL { url in _ = Accounts.handle(url) }
        }
    }
}
