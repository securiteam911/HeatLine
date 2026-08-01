//
//  SplashView.swift
//  Heat Line
//
//  The shadow-sweep construction: a hard-edged shadow crosses the screen from
//  the right as if the sun had moved, the arc emerges from under it, and the
//  wordmark resolves in the shaded half.
//
//  It is a construction, not a feature — but it is the same move the Dial makes
//  whenever the computed WBGT changes, so the app's one recognisable gesture is
//  introduced before the user has seen anything else.
//
//  Driven by TimelineView, so the animation dies with the view: there is no
//  Timer to cancel and nothing left running if the exit is delayed. The
//  sequence is authored as a seamless loop, so it degrades gracefully if it
//  ever outlives its exit.
//

import SwiftUI

struct SplashView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Timing, all in one place.
    private let shadowSweep: Double = 1.05    // shadow crosses
    private let arcEmerges: Double = 0.35     // arc begins revealing behind it
    private let wordmarkAt: Double = 0.95
    private let exitAt: Double = 1.90
    private let loopLength: Double = 3.40

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                draw(&context, size: size, t: phase(at: timeline.date))
            }
            .ignoresSafeArea()
        }
        .background(AppColor.surface.ignoresSafeArea())
        .task {
            // Reduce Motion still shows the composed end state, just briefly.
            let dwell = reduceMotion ? 0.45 : exitAt
            try? await Task.sleep(nanoseconds: UInt64(dwell * 1_000_000_000))
            onFinish()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heat Line")
        .hlTypeCap()
    }

    @State private var start = Date()

    private func phase(at date: Date) -> Double {
        guard !reduceMotion else { return 1.0 }
        let elapsed = date.timeIntervalSince(start)
        return elapsed.truncatingRemainder(dividingBy: loopLength)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, t: Double) {
        let centre = CGPoint(x: size.width / 2, y: size.height * 0.44)
        let radius = min(size.width, size.height) * 0.26

        // How far the shadow edge has travelled: 1 == fully off to the left,
        // 0 == fully off to the right (nothing shaded yet).
        let sweepProgress = reduceMotion ? 0.62
            : min(max((t - 0.0) / shadowSweep, 0), 1)
        // Ease so the sun "moves" rather than slides linearly.
        let eased = sweepProgress * sweepProgress * (3 - 2 * sweepProgress)
        let edgeX = size.width * (1.25 - eased * 0.72)

        // Reveal of the arc, trailing just behind the shadow edge.
        let reveal = reduceMotion ? 1.0
            : min(max((t - arcEmerges) / (shadowSweep - arcEmerges + 0.35), 0), 1)

        // 1. The shaded half — a hard rectangle, one pixel of edge, no gradient.
        let shaded = Path(CGRect(x: edgeX, y: 0,
                                 width: max(size.width - edgeX, 0), height: size.height))
        context.fill(shaded, with: .color(AppColor.textPrimary.opacity(0.10)))

        // 2. The bone track, always present.
        var track = Path()
        track.addArc(center: centre, radius: radius,
                     startAngle: HLArc.angle(atFraction: 0),
                     endAngle: HLArc.angle(atFraction: 1), clockwise: false)
        context.stroke(track, with: .color(AppColor.arcTrack),
                       style: StrokeStyle(lineWidth: 22, lineCap: .butt))

        // 3. The arc emerging from under the shadow — clay work sector then
        //    shade-blue rest, the app's canonical answer.
        if reveal > 0 {
            let split = 2.0 / 3.0
            if reveal > 0 {
                var work = Path()
                work.addArc(center: centre, radius: radius,
                            startAngle: HLArc.angle(atFraction: 0),
                            endAngle: HLArc.angle(atFraction: min(reveal, split)),
                            clockwise: false)
                context.stroke(work, with: .color(AppColor.accent),
                               style: StrokeStyle(lineWidth: 22, lineCap: .butt))
            }
            if reveal > split {
                var rest = Path()
                rest.addArc(center: centre, radius: radius,
                            startAngle: HLArc.angle(atFraction: split),
                            endAngle: HLArc.angle(atFraction: reveal),
                            clockwise: false)
                context.stroke(rest, with: .color(AppColor.positive),
                               style: StrokeStyle(lineWidth: 22, lineCap: .butt))
            }
        }

        // 4. The tick ladder, drawn with the arc.
        var minors = Path(), majors = Path()
        let ladderRadius = radius + 11 + 3
        for unit in 0...60 {
            let f = Double(unit) / 60
            guard f <= reveal + 0.02 else { continue }
            let angle = HLArc.angle(atFraction: f).radians
            let isMajor = unit % HLTick.majorEvery == 0
            let length = isMajor ? HLTick.majorLength : HLTick.minorLength
            let dx = cos(angle), dy = sin(angle)
            let p0 = CGPoint(x: centre.x + CGFloat(dx) * ladderRadius,
                             y: centre.y + CGFloat(dy) * ladderRadius)
            let p1 = CGPoint(x: centre.x + CGFloat(dx) * (ladderRadius + length),
                             y: centre.y + CGFloat(dy) * (ladderRadius + length))
            if isMajor { majors.move(to: p0); majors.addLine(to: p1) }
            else { minors.move(to: p0); minors.addLine(to: p1) }
        }
        context.stroke(minors, with: .color(AppColor.arcTrack),
                       style: StrokeStyle(lineWidth: HLTick.minorWidth))
        context.stroke(majors, with: .color(AppColor.textSecondary),
                       style: StrokeStyle(lineWidth: HLTick.majorWidth))

        // 5. The wordmark, resolving in the shaded half.
        let wordAlpha = reduceMotion ? 1.0
            : min(max((t - wordmarkAt) / 0.55, 0), 1)
        if wordAlpha > 0 {
            let text = Text("HEAT LINE")
                .font(.system(size: 26, weight: .medium))
                .tracking(6)
                .foregroundColor(AppColor.textPrimary.opacity(wordAlpha))
            context.draw(context.resolve(text),
                         at: CGPoint(x: size.width / 2, y: centre.y + radius * 1.30))
        }
    }
}
