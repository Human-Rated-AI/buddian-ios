import SwiftUI
import FirebaseCore

@main
struct BuddianApp: App {
    @StateObject private var sessionManager = SessionManager.shared
    @StateObject private var userStore = UserStore.shared

    init() {
        FirebaseApp.configure()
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
