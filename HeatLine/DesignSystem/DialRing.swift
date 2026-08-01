//
//  DialRing.swift
//  Heat Line
//
//  A turnable arc ring with detents. Three of these are the whole interface.
//
//  Two properties matter more than anything else here:
//
//  * The readout recomputes on every notch *during* the drag, never on release,
//    so cause and effect are never separated. The continuous drag angle lives
//    in local @State and never touches the view model — only a notch change
//    publishes upward, so a fast sweep across a four-position ring publishes
//    four times, not four hundred.
//  * The hit area is never smaller than 60×60pt at any Dynamic Type size. These
//    are touch targets used in gloves, in glare, so the ring geometry is fixed
//    while only the labels scale.
//

import SwiftUI

struct DialRing: View {
    let title: String
    let options: [String]
    let glyphs: [DialGlyph.Kind]
    @Binding var index: Int
    /// Fired on every notch change, including mid-drag.
    var onChange: (Int) -> Void = { _ in }

    @State private var position: Double = 0
    @State private var dragStart: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pointsPerNotch: CGFloat = 78
    private let bandHeight: CGFloat = 74

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).hlLabel()
                Spacer(minLength: HLSpace.sm)
                Text(options.indices.contains(index) ? options[index] : "")
                    .hlFont(.body)
                    .foregroundColor(AppColor.textPrimary)
                    .multilineTextAlignment(.trailing)
                    // Labels wrap to two lines rather than shrinking the ring.
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            band
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(options.indices.contains(index) ? options[index] : "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(+1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    private var band: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                Canvas { context, size in
                    draw(&context, size: size, width: w)
                }

                // The fixed marker the choices pass under — a clay tick, the
                // same mark the tab bar uses for the active tab.
                Rectangle()
                    .fill(AppColor.accent)
                    .frame(width: 3, height: bandHeight * 0.52)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
            }
            .frame(width: w, height: bandHeight)
            .contentShape(Rectangle())
            .gesture(drag(width: w))
        }
        .frame(height: bandHeight)
        // 60×60pt minimum at every type size (spec §9, ship checklist 14).
        .frame(minHeight: HLShape.minHitTarget)
        .onAppear { position = Double(index) }
        .onChange(of: index) { new in
            if dragStart == nil { position = Double(new) }
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if dragStart == nil { dragStart = position }
                let base = dragStart ?? position
                // Drag left to advance, the way a wheel turns under a finger.
                let raw = base - Double(value.translation.width / pointsPerNotch)
                position = min(max(raw, 0), Double(options.count - 1))
                let notch = Int(position.rounded())
                if notch != index {
                    index = notch
                    Haptics.selection()
                    onChange(notch)
                }
            }
            .onEnded { _ in
                dragStart = nil
                let notch = min(max(Int(position.rounded()), 0), options.count - 1)
                withAnimation(HLMotion.resolve(HLMotion.quick, reduceMotion: reduceMotion)) {
                    position = Double(notch)
                }
                if notch != index {
                    index = notch
                    Haptics.selection()
                    onChange(notch)
                }
            }
    }

    private func step(_ delta: Int) {
        let next = min(max(index + delta, 0), options.count - 1)
        guard next != index else { return }
        index = next
        position = Double(next)
        Haptics.selection()
        onChange(next)
    }

    // MARK: - Drawing

    /// A shallow arc — a segment of a much larger wheel — so the row reads as
    /// something turned rather than a segmented control.
    private func draw(_ context: inout GraphicsContext, size: CGSize, width: CGFloat) {
        let centreX = size.width / 2
        // Big radius, small visible sag: the curve is felt, not stated.
        let radius = size.width * 1.9
        let cy = 18 + radius

        func point(forOffset dx: CGFloat) -> CGPoint {
            let theta = dx / radius
            return CGPoint(x: centreX + radius * sin(theta),
                           y: cy - radius * cos(theta))
        }

        // The rail itself.
        var rail = Path()
        var first = true
        var x = -size.width / 2 - 20
        while x <= size.width / 2 + 20 {
            let p = point(forOffset: x)
            if first { rail.move(to: p); first = false } else { rail.addLine(to: p) }
            x += 4
        }
        context.stroke(rail, with: .color(AppColor.arcTrack), style: StrokeStyle(lineWidth: 2))

        // A notch per option, offset by the continuous drag position.
        for (i, kind) in glyphs.enumerated() {
            let dx = CGFloat(Double(i) - position) * pointsPerNotch
            guard abs(dx) < size.width / 2 + pointsPerNotch else { continue }
            let p = point(forOffset: dx)
            let selected = i == Int(position.rounded())
            let distance = min(abs(dx) / (size.width / 2), 1)
            let fade = 1.0 - Double(distance) * 0.65

            // The tick.
            var tick = Path()
            tick.move(to: CGPoint(x: p.x, y: p.y))
            tick.addLine(to: CGPoint(x: p.x, y: p.y + (selected ? 14 : 9)))
            context.stroke(tick,
                           with: .color(selected ? AppColor.accent
                                                 : AppColor.textSecondary.opacity(fade)),
                           style: StrokeStyle(lineWidth: selected ? 2 : 1))

            // The silhouette mark, on a 28pt grid.
            DialGlyph.draw(kind, in: &context,
                           at: CGPoint(x: p.x, y: p.y + 34),
                           side: 28,
                           colour: selected ? AppColor.textPrimary
                                            : AppColor.textSecondary.opacity(fade))
        }
    }
}

/// Custom silhouette marks. Almost no iconography in this app: the whole
/// interface is three choices and each must be readable at arm's length in
/// glare, so these are drawn rather than borrowed from SF Symbols.
enum DialGlyph {
    enum Kind {
        case figureLight, figureModerate, figureHeavy, figureVeryHeavy
        case shirt, coveralls, doubleLayer, sealedSuit
        case sun, shade
    }

    static func draw(_ kind: Kind, in context: inout GraphicsContext,
                     at centre: CGPoint, side: CGFloat, colour: Color) {
        let u = side / 28.0     // one grid unit
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: centre.x + (x - 14) * u, y: centre.y + (y - 14) * u)
        }
        var path = Path()

        switch kind {
        case .figureLight, .figureModerate, .figureHeavy, .figureVeryHeavy:
            // A figure, plus a load that grows with the class. The UI never
            // shows watts — the mark and the words carry the meaning.
            path.addEllipse(in: CGRect(x: p(11, 3).x, y: p(11, 3).y, width: 6 * u, height: 6 * u))
            path.move(to: p(14, 9)); path.addLine(to: p(14, 18))         // torso
            path.move(to: p(14, 18)); path.addLine(to: p(10, 25))        // legs
            path.move(to: p(14, 18)); path.addLine(to: p(18, 25))
            let load: CGFloat
            switch kind {
            case .figureLight: load = 0
            case .figureModerate: load = 4
            case .figureHeavy: load = 7
            default: load = 10
            }
            if load > 0 {
                path.move(to: p(14, 11)); path.addLine(to: p(22, 11))    // arm out
                path.addRect(CGRect(x: p(20, 11).x, y: p(20, 11).y,
                                    width: 4 * u, height: load * u))
            } else {
                path.move(to: p(14, 11)); path.addLine(to: p(19, 15))
            }

        case .shirt:
            path.move(to: p(9, 6)); path.addLine(to: p(6, 10))
            path.addLine(to: p(9, 12)); path.addLine(to: p(9, 23))
            path.addLine(to: p(19, 23)); path.addLine(to: p(19, 12))
            path.addLine(to: p(22, 10)); path.addLine(to: p(19, 6))
            path.closeSubpath()

        case .coveralls:
            path.move(to: p(9, 5)); path.addLine(to: p(6, 9))
            path.addLine(to: p(9, 11)); path.addLine(to: p(9, 25))
            path.addLine(to: p(13, 25)); path.addLine(to: p(14, 17))
            path.addLine(to: p(15, 25)); path.addLine(to: p(19, 25))
            path.addLine(to: p(19, 11)); path.addLine(to: p(22, 9))
            path.addLine(to: p(19, 5))
            path.closeSubpath()

        case .doubleLayer:
            path.move(to: p(9, 5)); path.addLine(to: p(6, 9))
            path.addLine(to: p(9, 11)); path.addLine(to: p(9, 25))
            path.addLine(to: p(19, 25)); path.addLine(to: p(19, 11))
            path.addLine(to: p(22, 9)); path.addLine(to: p(19, 5))
            path.closeSubpath()
            // The second layer, stated as a second outline.
            path.addRect(CGRect(x: p(11, 9).x, y: p(11, 9).y, width: 6 * u, height: 13 * u))

        case .sealedSuit:
            path.addEllipse(in: CGRect(x: p(10, 2).x, y: p(10, 2).y,
                                       width: 8 * u, height: 8 * u))   // sealed hood
            path.move(to: p(9, 10)); path.addLine(to: p(7, 13))
            path.addLine(to: p(9, 14)); path.addLine(to: p(9, 25))
            path.addLine(to: p(19, 25)); path.addLine(to: p(19, 14))
            path.addLine(to: p(21, 13)); path.addLine(to: p(19, 10))
            path.closeSubpath()

        case .sun:
            path.addEllipse(in: CGRect(x: p(9, 9).x, y: p(9, 9).y,
                                       width: 10 * u, height: 10 * u))
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                let inner: CGFloat = 8.5, outer: CGFloat = 12.5
                path.move(to: CGPoint(x: centre.x + CGFloat(cos(a)) * inner * u,
                                      y: centre.y + CGFloat(sin(a)) * inner * u))
                path.addLine(to: CGPoint(x: centre.x + CGFloat(cos(a)) * outer * u,
                                         y: centre.y + CGFloat(sin(a)) * outer * u))
            }

        case .shade:
            // A sun behind a hard shadow edge — the same construction as the
            // splash and the app icon.
            path.addEllipse(in: CGRect(x: p(9, 9).x, y: p(9, 9).y,
                                       width: 10 * u, height: 10 * u))
            path.addRect(CGRect(x: p(14, 2).x, y: p(14, 2).y, width: 12 * u, height: 24 * u))
        }

        context.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: 1.6,
                                                                     lineJoin: .miter))
    }
}

// MARK: - Domain glyph mapping
//
// Lives here rather than on the model types so Models/ and Engine/ depend on
// Foundation alone — which is what lets the numeric self-check compile and run
// without a UI.

extension WorkloadClass {
    var glyph: DialGlyph.Kind {
        switch self {
        case .light: return .figureLight
        case .moderate: return .figureModerate
        case .heavy: return .figureHeavy
        case .veryHeavy: return .figureVeryHeavy
        }
    }
}

extension ClothingKind {
    var glyph: DialGlyph.Kind {
        switch self {
        case .work: return .shirt
        case .coveralls: return .coveralls
        case .doubleWoven: return .doubleLayer
        case .vapourBarrier: return .sealedSuit
        }
    }
}

extension SunExposure {
    var glyph: DialGlyph.Kind {
        switch self {
        case .sun: return .sun
        case .shade: return .shade
        }
    }
}
