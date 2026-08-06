import SwiftUI

@main
struct BuddianApp: App {
    @StateObject private var sessionManager = SessionManager.shared
    @StateObject private var userStore = UserStore.shared

    init() {
        IAPManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(sessionManager)
                .environmentObject(userStore)
        }
    }
}
