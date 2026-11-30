// Insta Prediction: tilskuerens tanke dukker op i din rigtige Instagram-bio.
import SwiftUI

@main
struct InstaPredictionApp: App {
    @State private var app = AppState()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(app)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { await app.start() }
                .onAppear {
                    // vinduet findes først lige efter første visning
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { CornerExit.shared.install(app) }
                }
                .onChange(of: phase) { _, p in
                    app.phase(p)
                    if p == .active { CornerExit.shared.install(app) }
                }
        }
    }
}
