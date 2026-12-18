import SwiftUI

@main
struct MeshSolverApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .background(DesignTokens.bg)
        }
    }
}