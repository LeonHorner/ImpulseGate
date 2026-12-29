import SwiftUI

struct RootTabView: View {
    @Bindable var store: AppStore

    var body: some View {
        TabView(selection: $store.selectedTab) {
            DashboardView(store: store)
                .tabItem {
                    Label("Dashboard", systemImage: "shield.lefthalf.filled")
                }
                .tag(AppTab.dashboard)

            CheckInChatView(store: store)
                .tabItem {
                    Label("Check-In", systemImage: "bubble.left.and.bubble.right")
                }
                .tag(AppTab.checkIn)

            FocusSessionView(store: store)
                .tabItem {
                    Label("Focus", systemImage: "timer")
                }
                .tag(AppTab.focus)

            RulesSettingsView(store: store)
                .tabItem {
                    Label("Rules", systemImage: "slider.horizontal.3")
                }
                .tag(AppTab.rules)
        }
    }
}
