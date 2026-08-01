//
//  OnboardingFlow.swift
//  Heat Line
//
//  Dial-advance. Every page fills the screen with a live arc, and the user
//  advances by turning the ring at the bottom — the same gesture the app is
//  built on, taught by using it rather than by describing it.
//
//  Progress is the arc at the top filling segment by segment. There are no page
//  dots, no Skip, and no permission prompts anywhere in here: location is asked
//  for on the Dial, in context, the first time the user wants a reading.
//
//  Six pages, fixed. Four teach the domain — and all four are live, not just
//  the two the brief required, because a page whose ring does nothing would
//  teach the gesture as decoration. Two collect the user's own first real data.
//

import SwiftUI

struct OnboardingFlow: View {
    @EnvironmentObject private var app: AppState
    var onFinish: () -> Void

    @State private var page = 0
    @State private var daysInHeat = 0
    @State private var workloadIndex = 1
    @State private var clothingIndex = 0
    @State private var acclimatised = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pageCount = 6

    var body: some View {
        VStack(spacing: 0) {
            progress
                .padding(.horizontal, HLSpace.lg)
                .padding(.top, HLSpace.sm)
                .padding(.bottom, HLSpace.md)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, HLSpace.lg)
        }
        .background(AppColor.surface.ignoresSafeArea())
        .animation(HLMotion.resolve(HLMotion.base, reduceMotion: reduceMotion), value: page)
    }

    // MARK: - Progress

    /// The arc filling segment by segment. Never dots.
    private var progress: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height + 6)
            let radius = min(size.width / 2 - 12, 74)
            let gap = 0.016
            for index in 0..<pageCount {
                let from = Double(index) / Double(pageCount)
                let to = Double(index + 1) / Double(pageCount) - gap
                var arc = Path()
                arc.addArc(center: centre, radius: radius,
                           startAngle: .degrees(180 + 180 * from),
                           endAngle: .degrees(180 + 180 * to),
                           clockwise: false)
                context.stroke(arc,
                               with: .color(index <= page ? AppColor.accent : AppColor.arcTrack),
                               style: StrokeStyle(lineWidth: index <= page ? 7 : 5,
                                                  lineCap: .butt))
            }
        }
        .frame(height: 86)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(pageCount)")
    }

    // MARK: - Pages

    @ViewBuilder
    private var content: some View {
        switch page {
        case 0:
            HeatIsNotTemperaturePage(onAdvance: advance)
        case 1:
            ClothingIsWeatherPage(onAdvance: advance)
        case 2:
            RestIsADosePage(onAdvance: advance)
        case 3:
            BodyAdaptsPage(onAdvance: advance)
        case 4:
            DaysInHeatPage(days: $daysInHeat, acclimatised: $acclimatised, onContinue: advance)
        case 5:
            HowYouWorkPage(workloadIndex: $workloadIndex,
                           clothingIndex: $clothingIndex,
                           acclimatised: $acclimatised,
                           daysInHeat: daysInHeat,
                           onConfirm: finish)
        default:
            EmptyView()
        }
    }

    private func advance() {
        guard page < pageCount - 1 else { return }
        withAnimation(HLMotion.resolve(HLMotion.base, reduceMotion: reduceMotion)) {
            page += 1
        }
    }

    /// Writes the profile. Everything collected changes a number the app will
    /// show — nothing here is decorative.
    private func finish() {
        var profile = app.profile
        profile.defaultWorkload = WorkloadClass.allCases[workloadIndex]
        profile.defaultClothing = ClothingKind.allCases[clothingIndex]
        // Page 4 taught the 7–14 day rule, so acclimatised is now selectable.
        profile.hasSeenAcclimatisationRule = true
        profile.acclimatisation = acclimatised ? .acclimatised : .unacclimatised
        app.profile = profile

        var dial = app.dialState
        dial.workload = profile.defaultWorkload
        dial.clothing = profile.defaultClothing
        app.dialState = dial

        Haptics.impact(.rigid)
        onFinish()
    }
}

// MARK: - Shared page scaffold

/// A teaching page: heading, body, a live arc, and the ring that advances it.
struct OnboardingPage<Live: View>: View {
    let heading: String
    let body_: String
    /// Turning to the last notch advances — the teaching gesture and the app's
    /// primary gesture are the same thing.
    let ringTitle: String
    let options: [String]
    let glyphs: [DialGlyph.Kind]
    @Binding var index: Int
    var onAdvance: () -> Void
    @ViewBuilder var live: () -> Live

    @State private var reachedEnd = false

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            Text(heading)
                .hlFont(.title)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(body_)
                .hlFont(.body)
                .foregroundColor(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            live()
                .frame(maxWidth: .infinity)

            Spacer(minLength: HLSpace.sm)

            BrokenRule(seed: 4)

            DialRing(title: ringTitle, options: options, glyphs: glyphs,
                     index: $index) { notch in
                guard notch == options.count - 1, !reachedEnd else { return }
                reachedEnd = true
                // A beat so the last value is actually read before the page turns.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { onAdvance() }
            }
            .padding(.bottom, HLSpace.lg)
        }
    }
}
