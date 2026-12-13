import SwiftUI

@main
struct BPBridgeApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .tint(.teal)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        NavigationStack {
            HomeView()
        }
        .task {
            await app.bootstrap()
        }
    }
}
