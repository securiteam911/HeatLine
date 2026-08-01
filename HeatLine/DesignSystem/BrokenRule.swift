//
//  BrokenRule.swift
//  Heat Line
//
//  The 1px divider that carries all elevation in this app. There is no shadow
//  and no translucency anywhere, so separation is done entirely by these rules.
//
//  The line breaks slightly along its length, the way a drawn line does and a
//  printed one does not. The gaps are derived from a seed rather than from
//  randomness, so a rule never shimmers when its view redraws — which, on a
//  screen that recomputes on every ring notch, it would do constantly.
//

import SwiftUI

struct BrokenRule: View {
    var colour: Color = AppColor.rule
    var seed: Int = 0
    var thickness: CGFloat = HLShape.hairline
    /// Horizontal by default; the season chart and the ruled sections use both.
    var axis: Axis = .horizontal

    var body: some View {
        Canvas { context, size in
            let length = axis == .horizontal ? size.width : size.height
            var path = Path()
            for segment in BrokenRule.segments(length: length, seed: seed) {
                if axis == .horizontal {
                    path.addRect(CGRect(x: segment.lowerBound, y: 0,
                                        width: segment.upperBound - segment.lowerBound,
                                        height: size.height))
                } else {
                    path.addRect(CGRect(x: 0, y: segment.lowerBound,
                                        width: size.width,
                                        height: segment.upperBound - segment.lowerBound))
                }
            }
            context.fill(path, with: .color(colour))
        }
        .frame(width: axis == .horizontal ? nil : thickness,
               height: axis == .horizontal ? thickness : nil)
        .accessibilityHidden(true)
    }

    /// Deterministic: same seed and length always give the same breaks.
    static func segments(length: CGFloat, seed: Int) -> [ClosedRange<CGFloat>] {
        guard length > 8 else { return [0...max(length, 0)] }
        var result: [ClosedRange<CGFloat>] = []
        var cursor: CGFloat = 0
        // A cheap deterministic sequence — no Foundation randomness, no state.
        var state = UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 1)
        func next() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) % 1000) / 1000
        }
        while cursor < length {
            let run = 40 + next() * 90
            let end = min(cursor + run, length)
            result.append(cursor...end)
            // The break is sub-pixel-ish: visible as a lightening, not a dash.
            cursor = end + 1.5 + next() * 2.5
        }
        return result
    }
}

/// A full-width rule with the app's standard vertical breathing room.
struct SectionRule: View {
    var seed: Int = 0
    var body: some View {
        BrokenRule(seed: seed)
            .padding(.vertical, HLSpace.sm)
    }
}
