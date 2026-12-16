import SwiftUI

@main
struct MeshSolverApp: App {
    @StateObject private var service = MeshService.shared
    @StateObject private var theme = ThemeManager.shared

    var body: some Scene {
        WindowGroup {
            MainRootView()
                .environmentObject(service)
                .environmentObject(theme)
        }
    }
}
