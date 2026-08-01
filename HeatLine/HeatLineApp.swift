//
//  HeatLineApp.swift
//  Heat Line
//

import SwiftUI

@main
struct HeatLineApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var app = AppState()

    init() {
        // DEBUG only, and only behind a launch argument — unreachable from the
        // UI, so it can never be mistaken for seeded demo data.
        EngineSelfCheck.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .tint(AppColor.accent)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                // Replays every phase boundary that passed while the screen was
                // off, and re-arms any notification the system has lost.
                app.becameActive()
            } else {
                // Persistence flushes whenever we leave the foreground (G3).
                app.flush()
            }
        }
    }
}
