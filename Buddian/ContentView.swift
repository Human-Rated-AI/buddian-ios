import SwiftUI

struct ContentView: View {
    @StateObject private var sessionManager = SessionManager.shared

    var body: some View {
        Group {
            if sessionManager.isAuthenticated {
                mainTabs
            } else {
                LoginView()
                    .environmentObject(sessionManager)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: sessionManager.isAuthenticated)
    }

    private var mainTabs: some View {
        TabView {
            FeedView()
                .tabItem {
                    Label("Feed", systemImage: "play.rectangle")
                }

            CreateView()
                .tabItem {
                    Label("Create", systemImage: "plus.circle")
                }

            AssetsView()
                .tabItem {
                    Label("Assets", systemImage: "square.grid.2x2")
                }

            StudioView()
                .tabItem {
                    Label("Studio", systemImage: "film.stack")
                }

            ProfileView()
                .tabItem {
                    Label("Profile", systemImage: "person.crop.circle")
                }
        }
    }
}

#Preview {
    ContentView()
}
