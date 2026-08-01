//
//  RootView.swift
//  Heat Line
//
//  Splash → (first launch only) Onboarding → the shell. The Session is a
//  full-screen cover over everything, because a running session is a mode and
//  must not be one tap away from being lost.
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @State private var phase: Phase = .splash

    private enum Phase { case splash, onboarding, shell }

    var body: some View {
        ZStack {
            AppColor.surface.ignoresSafeArea()

            switch phase {
            case .splash:
                SplashView {
                    withAnimation(HLMotion.base) {
                        phase = app.hasOnboarded ? .shell : .onboarding
                    }
                }
                .transition(.opacity)

            case .onboarding:
                OnboardingFlow {
                    app.hasOnboarded = true
                    withAnimation(HLMotion.base) { phase = .shell }
                }
                .transition(.opacity)

            case .shell:
                AppShell().transition(.opacity)
            }
        }
        .hlTypeCap()
        .preferredColorScheme(colourScheme)
        // The one full-screen cover in the app, driven by the single session
        // source on AppState.
        .fullScreenCover(isPresented: Binding(
            get: { app.session != nil && phase == .shell },
            set: { _ in })) {
                if let session = app.session {
                    SessionView(session: session)
                }
            }
        // Replaying onboarding from Setup sends us back through it.
        .onChange(of: app.hasOnboarded) { done in
            if !done && phase == .shell {
                withAnimation(HLMotion.base) { phase = .onboarding }
            }
        }
        // A schedule is recomputed from the wall clock whenever the system's
        // notion of time moves — a timezone change, a manual clock change, or
        // midnight rolling over.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.significantTimeChangeNotification)) { _ in
                app.significantTimeChange()
            }
    }

    private var colourScheme: ColorScheme? {
        switch app.settings.theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
