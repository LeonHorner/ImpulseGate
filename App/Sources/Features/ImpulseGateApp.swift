import SwiftUI

@main
struct ImpulseGateApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
                .onOpenURL { url in
                    store.handleDeepLink(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        store.refreshState()
                    }
                }
        }
    }
}
