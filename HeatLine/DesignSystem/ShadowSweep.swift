//
//  ShadowSweep.swift
//  Heat Line
//
//  The app's one recognisable gesture: a hard-edged shadow band crossing the
//  content left→right, as if the sun had moved. It is the same construction as
//  the splash, and it fires whenever the computed WBGT changes — a dial turned,
//  a fresh reading landing.
//
//  Reduce Motion replaces it with a cross-fade. The underlying content still
//  redraws either way, because the redraw *is* the information.
//

import SwiftUI

struct ShadowSweepModifier: ViewModifier {
    /// Change this value to fire a sweep.
    let trigger: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var progress: CGFloat = 1.0   // 1 == off-screen right, at rest
    @State private var fade: Double = 1.0

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion ? fade : 1)
            .overlay(band.allowsHitTesting(false))
            .onChange(of: trigger) { _ in fire() }
    }

    @ViewBuilder
    private var band: some View {
        if !reduceMotion && progress < 1.0 {
            GeometryReader { geo in
                let w = geo.size.width
                // A hard edge — one band, no gradient, no blur. Under sun a
                // soft edge simply disappears.
                Rectangle()
                    .fill(AppColor.textPrimary.opacity(0.16))
                    .frame(width: w * 0.42)
                    .offset(x: -w * 0.42 + progress * (w * 1.42))
                    .clipped()
            }
        }
    }

    private func fire() {
        if reduceMotion {
            fade = 0.35
            withAnimation(.easeInOut(duration: 0.18)) { fade = 1.0 }
            return
        }
        progress = 0
        withAnimation(.easeInOut(duration: HLMotion.sweepDuration)) { progress = 1.0 }
    }
}

extension View {
    /// Sweeps a hard shadow across this view whenever `trigger` changes.
    func shadowSweep(trigger: Double) -> some View {
        modifier(ShadowSweepModifier(trigger: trigger))
    }
}
