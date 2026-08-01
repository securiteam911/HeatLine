//
//  TickLadder.swift
//  Heat Line
//
//  The shared chalk tick scale. Major ticks every 5 units, minors between,
//  reused identically on the arc, the fluid scale, the hourly curve and every
//  numeric readout — so every number in the app is read against the same ruler.
//

import SwiftUI

/// A horizontal ruler with an optional marker showing where a value falls, and
/// optional band-edge ticks.
///
/// The band edges matter: the published work/rest table has cells as little as
/// 0.5 °C apart, so the ratio genuinely can jump by a large step across a small
/// temperature change. Drawing the band edges lets the user see that cliff
/// approaching instead of meeting it as a silent snap.
struct TickScale: View {
    let range: ClosedRange<Double>
    var value: Double?
    var bandEdges: [Double] = []
    var markerColour: Color = AppColor.accent
    var height: CGFloat = 22

    var body: some View {
        Canvas { context, size in
            let span = range.upperBound - range.lowerBound
            guard span > 0 else { return }

            func x(_ v: Double) -> CGFloat {
                CGFloat((v - range.lowerBound) / span) * size.width
            }

            // Ticks at every whole unit, majors every 5th.
            var minors = Path()
            var majors = Path()
            let first = Int(range.lowerBound.rounded(.up))
            let last = Int(range.upperBound.rounded(.down))
            if first <= last {
                for unit in first...last {
                    let isMajor = unit % HLTick.majorEvery == 0
                    let length = isMajor ? HLTick.majorLength : HLTick.minorLength
                    let px = x(Double(unit))
                    let rect = CGRect(x: px - (isMajor ? HLTick.majorWidth : HLTick.minorWidth) / 2,
                                      y: size.height - length,
                                      width: isMajor ? HLTick.majorWidth : HLTick.minorWidth,
                                      height: length)
                    if isMajor { majors.addRect(rect) } else { minors.addRect(rect) }
                }
            }
            context.fill(minors, with: .color(AppColor.arcTrack))
            context.fill(majors, with: .color(AppColor.textSecondary))

            // Band edges: taller, in the muted accent, drawn behind the marker.
            var edges = Path()
            for edge in bandEdges where range.contains(edge) {
                edges.addRect(CGRect(x: x(edge) - 0.5, y: 0, width: 1, height: size.height))
            }
            context.fill(edges, with: .color(AppColor.accentMuted))

            // The marker: a full-height bar, hard-edged like everything else.
            if let value, range.contains(value) {
                let bar = Path(CGRect(x: x(value) - 1.5, y: 0, width: 3, height: size.height))
                context.fill(bar, with: .color(markerColour))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// One row of the readout block beneath the arc: a value set against the ladder
/// with its label in sentence case underneath.
struct TickLadderReadout: View {
    let label: String
    let value: String
    var caption: String?
    var range: ClosedRange<Double>?
    var position: Double?
    var bandEdges: [Double] = []
    var markerColour: Color = AppColor.accent
    var struckThrough: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).hlLabel()
                Spacer(minLength: HLSpace.sm)
                Text(value)
                    .hlMetric()
                    .strikethrough(struckThrough, color: AppColor.textSecondary)
            }
            if let range, let position {
                TickScale(range: range, value: position,
                          bandEdges: bandEdges, markerColour: markerColour, height: 16)
            }
            if let caption {
                Text(caption).hlLabel(AppColor.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption.map { "\(label), \(value), \($0)" } ?? "\(label), \(value)")
    }
}

/// A compact metric pair used in rows of two or three under the arc.
struct MetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).hlMetric()
            Text(label).hlLabel()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
    }
}
