//
//  ChalkTabBar.swift
//  Heat Line
//
//  A chalk rail, not a TabView. A 1px broken rule with the active tab marked by
//  a clay tick beneath it — no icons in pills, no default chrome, no blur.
//
//  A tab bar is the right call for a tool used in gloves and glare: three fixed
//  destinations, no gesture literacy required, and the Dial always one tap away
//  mid-shift. The labels are text, which also means the app carries almost no
//  SF Symbols and so almost none of G2's symbol-availability risk.
//

import SwiftUI

enum HeatTab: Int, CaseIterable, Identifiable {
    case dial, shifts, setup

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .dial: return "Dial"
        case .shifts: return "Shifts"
        case .setup: return "Setup"
        }
    }
}

struct ChalkTabBar: View {
    @Binding var selection: HeatTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            BrokenRule(colour: AppColor.textSecondary, seed: 91)
            HStack(spacing: 0) {
                ForEach(HeatTab.allCases) { tab in
                    Button {
                        guard tab != selection else { return }
                        withAnimation(HLMotion.resolve(HLMotion.quick,
                                                       reduceMotion: reduceMotion)) {
                            selection = tab
                        }
                        Haptics.selection()
                    } label: {
                        VStack(spacing: HLSpace.xs) {
                            Text(tab.title)
                                .hlFont(.tab)
                                .foregroundColor(tab == selection
                                                 ? AppColor.textPrimary
                                                 : AppColor.textSecondary)
                            // The clay tick — the same mark the dial rings use
                            // for the current notch.
                            Rectangle()
                                .fill(tab == selection ? AppColor.accent : Color.clear)
                                .frame(width: 26, height: 3)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, HLSpace.sm)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: HLShape.minHitTarget)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(tab == selection ? [.isSelected, .isButton]
                                                             : .isButton)
                }
            }
            .padding(.bottom, HLSpace.xxs)
        }
        .background(AppColor.surface)
    }
}
