import SwiftUI

@main
struct IPAHelperApp: App {
    @StateObject private var model = IPAHelperModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 860, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1_040, height: 720)
        .windowResizability(.contentMinSize)
    }
}
