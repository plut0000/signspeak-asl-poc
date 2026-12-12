import SwiftUI

@main
struct SignSpeakApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
                .tint(Theme.success)
        }
    }
}
