//
//  AppShell.swift
//  Heat Line
//
//  The three tabs, all mounted at once and switched by opacity rather than a
//  `switch` (G6). That keeps each tab's scroll position and in-flight animation
//  alive across a switch, and it means the Dial's rings do not rebuild every
//  time someone glances at Shifts mid-shift.
//
//  On a regular-width device the Dial and Shifts sit side by side, so the
//  season reads beside the live answer.
//

import SwiftUI

struct AppShell: View {
    @EnvironmentObject private var app: AppState
    @State private var tab: HeatTab = AppShell.initialTab
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Always `.dial` in a shipping build. In DEBUG a launch argument can open
    /// straight onto another tab, which is what makes the Shifts and Setup
    /// screens reachable from a scripted simulator run — the same
    /// launch-argument pattern as `-HLSelfCheck`, and equally unreachable from
    /// the UI.
    static var initialTab: HeatTab {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-HLTab") ,
           let index = arguments.firstIndex(of: "-HLTab"),
           arguments.indices.contains(index + 1),
           let raw = Int(arguments[index + 1]),
           let tab = HeatTab(rawValue: raw) {
            return tab
        }
        #endif
        return .dial
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                regularLayout
            } else {
                compactLayout
            }
        }
        .background(AppColor.surface.ignoresSafeArea())
    }

    // MARK: - Compact

    private var compactLayout: some View {
        VStack(spacing: 0) {
            ZStack {
                mounted(.dial) { DialView() }
                mounted(.shifts) { ShiftsView() }
                mounted(.setup) { SetupView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ChalkTabBar(selection: $tab)
        }
    }

    /// Tab content stays mounted; only its opacity and hit testing change.
    @ViewBuilder
    private func mounted<Content: View>(_ which: HeatTab,
                                        @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(tab == which ? 1 : 0)
            .allowsHitTesting(tab == which)
            .accessibilityHidden(tab != which)
    }

    // MARK: - Regular (iPad)

    private var regularLayout: some View {
        HStack(spacing: 0) {
            DialView()
                .frame(maxWidth: .infinity)
            BrokenRule(colour: AppColor.textSecondary, seed: 93, axis: .vertical)
            VStack(spacing: 0) {
                ZStack {
                    ShiftsView()
                        .opacity(tab == .setup ? 0 : 1)
                        .allowsHitTesting(tab != .setup)
                        .accessibilityHidden(tab == .setup)
                    SetupView()
                        .opacity(tab == .setup ? 1 : 0)
                        .allowsHitTesting(tab == .setup)
                        .accessibilityHidden(tab != .setup)
                }
                ChalkTabBar(selection: Binding(
                    get: { tab == .setup ? .setup : .shifts },
                    set: { tab = $0 == .dial ? .shifts : $0 }))
            }
            .frame(maxWidth: .infinity)
        }
    }
}
