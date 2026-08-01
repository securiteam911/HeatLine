//
//  OnboardingTeachingPages.swift
//  Heat Line
//
//  The four teaching pages. Each one is LIVE: the ring at the bottom drives a
//  real computation through the same engine the Dial uses, so the numbers on
//  these pages are not illustrations — they are the app working.
//
//  A fixed reference condition is used throughout (33 °C, light wind, clear) so
//  that a change the user makes with the ring is the only thing moving.
//

import SwiftUI

/// The shared teaching fixture: 33 °C, 2 m/s, clear sky, mid-afternoon.
enum TeachingFixture {
    static func conditions(humidity: Double) -> Conditions {
        Conditions(temperatureC: 33, humidityPercent: humidity, windSpeedMS: 2,
                   cloudCoverPercent: 10, observedAt: reference, source: .manual)
    }

    /// A fixed instant — 21 June, 14:00 UTC — so the teaching numbers do not
    /// change with the reader's clock.
    static let reference: Date = {
        var c = DateComponents()
        c.year = 2024; c.month = 6; c.day = 21; c.hour = 14
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.date(from: c) ?? Date()
    }()

    static let coordinate = Coordinate(latitude: 40.0, longitude: 0.0)

    static func wbgt(humidity: Double, clothing: ClothingKind,
                     exposure: SunExposure = .sun) -> WBGTModel.Output {
        WBGTModel.evaluate(conditions: conditions(humidity: humidity),
                           dial: DialState(workload: .moderate, clothing: clothing,
                                           exposure: exposure),
                           coordinate: coordinate)
    }
}

/// A large read-only figure with its caption, styled like the Dial's readout.
private struct TeachingFigure: View {
    let value: String
    let caption: String
    var tone: Color = AppColor.textPrimary

    var body: some View {
        VStack(spacing: HLSpace.xxs) {
            Text(value)
                .hlFont(.displayCompact)
                .foregroundColor(tone)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(caption)
                .hlLabel()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HLSpace.sm)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption), \(value)")
    }
}

// MARK: - Page 1

struct HeatIsNotTemperaturePage: View {
    var onAdvance: () -> Void
    @State private var index = 0

    private let humidities: [Double] = [20, 45, 70, 90]

    var body: some View {
        OnboardingPage(
            heading: "Heat is not temperature.",
            body_: "Thirty-three degrees in dry moving air and thirty-three degrees in "
                + "still humid sun are different jobs for your body. What matters is "
                + "wet-bulb globe temperature — humidity, sun load and wind together. "
                + "Turn the ring: the air temperature never changes.",
            ringTitle: "Humidity",
            options: humidities.map { "\(Int($0))% humidity" },
            glyphs: Array(repeating: DialGlyph.Kind.sun, count: humidities.count),
            index: $index,
            onAdvance: onAdvance
        ) {
            VStack(spacing: HLSpace.xs) {
                HStack(spacing: HLSpace.lg) {
                    TeachingFigure(value: "33°C", caption: "Air temperature — unchanged")
                    TeachingFigure(value: String(format: "%.1f°C", output.wbgt),
                                   caption: "Heat load your body feels",
                                   tone: AppColor.textPrimary)
                }
                TickScale(range: 22...34, value: output.wbgt, height: 20)
            }
        }
    }

    private var output: WBGTModel.Output {
        TeachingFixture.wbgt(humidity: humidities[min(index, humidities.count - 1)],
                             clothing: .work)
    }
}

// MARK: - Page 2

struct ClothingIsWeatherPage: View {
    var onAdvance: () -> Void
    @State private var index = 0

    var body: some View {
        OnboardingPage(
            heading: "What you wear is part of the weather.",
            body_: "A sealed suit moves your heat load more than most weather does. "
                + "Turn the ring through what you might be wearing — the conditions "
                + "stay exactly the same.",
            ringTitle: "Clothing",
            options: ClothingKind.allCases.map(\.name),
            glyphs: ClothingKind.allCases.map(\.glyph),
            index: $index,
            onAdvance: onAdvance
        ) {
            VStack(spacing: HLSpace.xs) {
                TeachingFigure(
                    value: String(format: "%.1f°C", output.adjustedWBGT),
                    caption: "Adjusted heat load — "
                        + HLFormat.temperatureDelta(clothing.wbgtAdjustment, fahrenheit: false)
                        + " for \(clothing.name.lowercased())")
                TickScale(range: 22...40, value: output.adjustedWBGT, height: 20)
            }
        }
    }

    private var clothing: ClothingKind {
        ClothingKind.allCases[min(index, ClothingKind.allCases.count - 1)]
    }

    private var output: WBGTModel.Output {
        TeachingFixture.wbgt(humidity: 45, clothing: clothing)
    }
}

// MARK: - Page 3

struct RestIsADosePage: View {
    var onAdvance: () -> Void
    @State private var index = 0

    var body: some View {
        OnboardingPage(
            heading: "Rest is a dose, not a reward.",
            body_: "The published tables give you minutes of work per hour, and the "
                + "point of resting is to do it before you feel bad — by the time you "
                + "do, you are already behind. Turn the ring through how hard the work is.",
            ringTitle: "Workload",
            options: WorkloadClass.allCases.map(\.name),
            glyphs: WorkloadClass.allCases.map(\.glyph),
            index: $index,
            onAdvance: onAdvance
        ) {
            VStack(spacing: HLSpace.xs) {
                if let work = outcome.workMinutes, let rest = outcome.restMinutes {
                    TeachingFigure(value: "\(work) / \(rest)",
                                   caption: "minutes work / minutes rest, every hour")
                } else if outcome.band == .allStop {
                    TeachingFigure(value: "Stop",
                                   caption: "Above the published limit for this work")
                } else {
                    TeachingFigure(value: "No limit",
                                   caption: "No heat restriction for this work today")
                }
                Text(workload.activity)
                    .hlLabel()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var workload: WorkloadClass {
        WorkloadClass.allCases[min(index, WorkloadClass.allCases.count - 1)]
    }

    private var outcome: WorkRestTable.Outcome {
        let output = TeachingFixture.wbgt(humidity: 55, clothing: .work)
        return WorkRestTable.allocate(adjustedWBGT: output.adjustedWBGT,
                                      workload: workload, state: .unacclimatised)
    }
}

// MARK: - Page 4

struct BodyAdaptsPage: View {
    var onAdvance: () -> Void
    @State private var index = 0

    private let states: [AcclimatisationState] = [.unacclimatised, .acclimatised]

    var body: some View {
        OnboardingPage(
            heading: "Your body adapts in one to two weeks.",
            body_: "Seven to fourteen days of progressive exposure builds heat "
                + "acclimatisation, and about a week away loses most of it. Until then "
                + "you need more rest than the person next to you who has been out here "
                + "all month — which is why this app starts everyone unacclimatised. "
                + "Turn the ring to see the difference it makes to the same day.",
            ringTitle: "Your state",
            options: states.map(\.name),
            glyphs: [.figureLight, .figureModerate],
            index: $index,
            onAdvance: onAdvance
        ) {
            VStack(spacing: HLSpace.xs) {
                if let work = outcome.workMinutes, let rest = outcome.restMinutes {
                    TeachingFigure(value: "\(work) / \(rest)",
                                   caption: "minutes work / minutes rest, "
                                       + "the same weather, the same job")
                } else {
                    TeachingFigure(value: "No limit",
                                   caption: "No heat restriction on this day")
                }
                Text(state.explanation)
                    .hlLabel()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var state: AcclimatisationState { states[min(index, states.count - 1)] }

    private var outcome: WorkRestTable.Outcome {
        let output = TeachingFixture.wbgt(humidity: 55, clothing: .work)
        return WorkRestTable.allocate(adjustedWBGT: output.adjustedWBGT,
                                      workload: .moderate, state: state)
    }
}
