//
//  SunArc.swift
//  Heat Line
//
//  The hero: a 240° arc, open at the bottom. A sundial gnomon shadow, not a
//  gauge dial — and deliberately not a closed radial disc.
//
//  Accessibility: the arc's meaning is never colour-only. The work and rest
//  sectors carry different tick densities as well as different hues, and every
//  state has a written line beside it.
//

import SwiftUI

/// Declared outside `SunArc` so callers can name it without supplying the
/// generic centre-content type.
enum SunArcMode: Equatable {
    /// Nothing measured yet — bone track only.
    case empty
    /// The answer: `workFraction` of the hour is work, the remainder rest.
    case sectors(workFraction: Double)
    /// Above the published limit. Written copy carries the meaning; the ember
    /// fill is the second signal, not the only one.
    case allStop
    /// Below the restriction threshold — the needle rests in the shade.
    case unrestricted
}

struct SunArc<Centre: View>: View {
    let mode: SunArcMode
    /// 0…1. Dimmed to 0.85 for an estimate, 0.40 for a reading past 90 minutes.
    var dim: Double = 1.0
    var trackWidth: CGFloat = HLShape.arcTrackWidth
    @ViewBuilder var centre: () -> Centre

    var body: some View {
        GeometryReader { geo in
            let g = HLArc.geometry(in: geo.size, trackWidth: trackWidth)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    draw(in: &context, size: size)
                }
                .opacity(dim)

                // Sits inside the arc, a little above its centre so the
                // open bottom stays clear.
                centre()
                    .frame(width: g.radius * 1.35)
                    .position(x: g.centre.x, y: g.centre.y - g.radius * 0.10)
            }
        }
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let g = HLArc.geometry(in: size, trackWidth: trackWidth)
        let radius = g.radius
        let centrePoint = g.centre

        // 1. Bone track across the whole sweep — the scale the answer is read
        //    against, present even when there is no answer.
        context.stroke(arcPath(centre: centrePoint, radius: radius, from: 0, to: 1),
                       with: .color(AppColor.arcTrack),
                       style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))

        switch mode {
        case .empty:
            break

        case .allStop:
            context.stroke(arcPath(centre: centrePoint, radius: radius, from: 0, to: 1),
                           with: .color(AppColor.ember),
                           style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))
            // Ember carries a dense ladder — a stop-work condition should read
            // as loud in texture as it is in colour.
            drawTicks(&context, centre: centrePoint, radius: radius,
                      from: 0, to: 1, every: 1, colour: AppColor.surface)

        case .unrestricted:
            // The needle rests in the shade sector; no ratio is invented.
            context.stroke(arcPath(centre: centrePoint, radius: radius, from: 0.82, to: 1),
                           with: .color(AppColor.positive),
                           style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))
            drawTicks(&context, centre: centrePoint, radius: radius,
                      from: 0, to: 1, every: HLTick.restDensity, colour: AppColor.textSecondary)

        case .sectors(let workFraction):
            let f = min(max(workFraction, 0), 1)
            if f > 0 {
                context.stroke(arcPath(centre: centrePoint, radius: radius, from: 0, to: f),
                               with: .color(AppColor.accent),
                               style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))
            }
            if f < 1 {
                context.stroke(arcPath(centre: centrePoint, radius: radius, from: f, to: 1),
                               with: .color(AppColor.positive),
                               style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))
            }
            // Different tick densities per sector — the non-colour signal.
            drawTicks(&context, centre: centrePoint, radius: radius,
                      from: 0, to: f, every: HLTick.workDensity, colour: AppColor.surface)
            drawTicks(&context, centre: centrePoint, radius: radius,
                      from: f, to: 1, every: HLTick.restDensity, colour: AppColor.surface)
        }

        // 3. The outer tick ladder, always present — the same ruler as every
        //    other scale in the app.
        drawLadder(&context, centre: centrePoint, radius: radius + trackWidth / 2 + 3)
    }

    private func arcPath(centre: CGPoint, radius: CGFloat,
                         from: Double, to: Double) -> Path {
        var path = Path()
        path.addArc(center: centre,
                    radius: radius,
                    startAngle: HLArc.angle(atFraction: from),
                    endAngle: HLArc.angle(atFraction: to),
                    clockwise: false)
        return path
    }

    /// Ticks *inside* the track, cut out of the sector fill.
    private func drawTicks(_ context: inout GraphicsContext, centre: CGPoint,
                           radius: CGFloat, from: Double, to: Double,
                           every: Int, colour: Color) {
        guard to > from else { return }
        var path = Path()
        let totalUnits = 60
        for unit in 0...totalUnits where unit % every == 0 {
            let f = Double(unit) / Double(totalUnits)
            guard f >= from, f <= to else { continue }
            let angle = HLArc.angle(atFraction: f).radians
            let inner = radius - trackWidth / 2
            let outer = radius + trackWidth / 2
            let dx = cos(angle), dy = sin(angle)
            path.move(to: CGPoint(x: centre.x + CGFloat(dx) * inner,
                                  y: centre.y + CGFloat(dy) * inner))
            path.addLine(to: CGPoint(x: centre.x + CGFloat(dx) * outer,
                                     y: centre.y + CGFloat(dy) * outer))
        }
        context.stroke(path, with: .color(colour.opacity(0.5)),
                       style: StrokeStyle(lineWidth: 1))
    }

    /// The outer ladder: majors every 5 minutes, minors between.
    private func drawLadder(_ context: inout GraphicsContext,
                            centre: CGPoint, radius: CGFloat) {
        var minors = Path()
        var majors = Path()
        for unit in 0...60 {
            let f = Double(unit) / 60.0
            let angle = HLArc.angle(atFraction: f).radians
            let isMajor = unit % HLTick.majorEvery == 0
            let length = isMajor ? HLTick.majorLength : HLTick.minorLength
            let dx = cos(angle), dy = sin(angle)
            let p0 = CGPoint(x: centre.x + CGFloat(dx) * radius,
                             y: centre.y + CGFloat(dy) * radius)
            let p1 = CGPoint(x: centre.x + CGFloat(dx) * (radius + length),
                             y: centre.y + CGFloat(dy) * (radius + length))
            if isMajor { majors.move(to: p0); majors.addLine(to: p1) }
            else { minors.move(to: p0); minors.addLine(to: p1) }
        }
        context.stroke(minors, with: .color(AppColor.arcTrack),
                       style: StrokeStyle(lineWidth: HLTick.minorWidth))
        context.stroke(majors, with: .color(AppColor.textSecondary),
                       style: StrokeStyle(lineWidth: HLTick.majorWidth))
    }
}

/// The running session's arc: one phase sweeping the whole 240° once.
struct PhaseArc<Centre: View>: View {
    /// 0…1 through the current phase.
    let progress: Double
    let isRest: Bool
    let isAllStop: Bool
    @ViewBuilder var centre: () -> Centre

    var body: some View {
        GeometryReader { geo in
            let g = HLArc.geometry(in: geo.size)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    // Same fit-the-box geometry as SunArc.
                    let box = HLArc.geometry(in: size)
                    let r = box.radius
                    let c = box.centre
                    var track = Path()
                    track.addArc(center: c, radius: r,
                                 startAngle: HLArc.angle(atFraction: 0),
                                 endAngle: HLArc.angle(atFraction: 1),
                                 clockwise: false)
                    context.stroke(track, with: .color(AppColor.arcTrack),
                                   style: StrokeStyle(lineWidth: HLShape.arcTrackWidth,
                                                      lineCap: .butt))
                    let f = min(max(progress, 0), 1)
                    if f > 0 {
                        var fill = Path()
                        fill.addArc(center: c, radius: r,
                                    startAngle: HLArc.angle(atFraction: 0),
                                    endAngle: HLArc.angle(atFraction: f),
                                    clockwise: false)
                        let colour = isAllStop ? AppColor.ember
                            : (isRest ? AppColor.positive : AppColor.accent)
                        context.stroke(fill, with: .color(colour),
                                       style: StrokeStyle(lineWidth: HLShape.arcTrackWidth,
                                                          lineCap: .butt))
                    }
                    // Same ladder as everywhere else.
                    var minors = Path(), majors = Path()
                    let lr = r + HLShape.arcTrackWidth / 2 + 3
                    for unit in 0...60 {
                        let angle = HLArc.angle(atFraction: Double(unit) / 60).radians
                        let isMajor = unit % HLTick.majorEvery == 0
                        let len = isMajor ? HLTick.majorLength : HLTick.minorLength
                        let dx = cos(angle), dy = sin(angle)
                        let p0 = CGPoint(x: c.x + CGFloat(dx) * lr, y: c.y + CGFloat(dy) * lr)
                        let p1 = CGPoint(x: c.x + CGFloat(dx) * (lr + len),
                                         y: c.y + CGFloat(dy) * (lr + len))
                        if isMajor { majors.move(to: p0); majors.addLine(to: p1) }
                        else { minors.move(to: p0); minors.addLine(to: p1) }
                    }
                    context.stroke(minors, with: .color(AppColor.arcTrack),
                                   style: StrokeStyle(lineWidth: HLTick.minorWidth))
                    context.stroke(majors, with: .color(AppColor.textSecondary),
                                   style: StrokeStyle(lineWidth: HLTick.majorWidth))
                }

                centre()
                    .frame(width: g.radius * 1.4)
                    .position(x: g.centre.x, y: g.centre.y - g.radius * 0.10)
            }
        }
    }
}
