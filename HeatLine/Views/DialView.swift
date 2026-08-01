//
//  DialView.swift
//  Heat Line
//
//  The root tab, and the app. One arc and three rings — no card grid, no
//  dashboard of secondary metrics above the answer.
//

import SwiftUI
// SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY is on, so Combine members
// used here (the age-marker ticker) need their module imported explicitly.
import Combine

struct DialView: View {
    @EnvironmentObject private var app: AppState
    @State private var showingManualEntry = false
    @State private var now = Date()

    /// Keeps the age marker honest. Stored rather than built inside `body`, so
    /// a body evaluation does not spin up a second timer. `.onReceive` owns the
    /// subscription, so it dies with the view.
    private let ticker = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At XL and above the 72pt display would collide with the arc track, so
    /// the ratio moves below the arc instead of shrinking the arc.
    private var ratioBelowArc: Bool { typeSize >= .xxLarge }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HLSpace.md) {
                header
                arcBlock
                disclaimerAndState
                readouts
                BrokenRule(seed: 21)
                rings
                primaryControl
                attribution
            }
            .padding(.horizontal, HLSpace.lg)
            .padding(.bottom, HLSpace.xl)
        }
        .scrollIndicators(.hidden)
        .background(AppColor.surface.ignoresSafeArea())
        .sheet(isPresented: $showingManualEntry) {
            ManualConditionsSheet { t, rh, wind in
                app.submitManualConditions(temperatureC: t, humidity: rh, windMS: wind)
            }
        }
        .onReceive(ticker) { date in
            now = date
            // Re-derives the staleness ladder: a reading crossing 30 or 90
            // minutes has to change the screen without anyone touching it.
            app.recomputeReading()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            HStack(spacing: HLSpace.xs) {
                Image(systemName: app.location.isAuthorised ? "location" : "location.slash")
                    .foregroundColor(AppColor.textSecondary)
                    .imageScale(.small)
                Text(placeName)
                    .hlFont(.body)
                    .foregroundColor(AppColor.textPrimary)
                    .lineLimit(1)
                    // Long place names truncate at the head, keeping the town.
                    .truncationMode(.head)
                Spacer(minLength: 0)
            }
            if let reading = app.reading {
                AgeMarker(conditions: reading.conditions,
                          staleness: reading.staleness,
                          onRefresh: { Task { await app.refreshConditions() } })
            }
        }
        .padding(.top, HLSpace.xs)
    }

    private var placeName: String {
        app.reading?.placeName
            ?? app.document.lastKnownPlaceName
            ?? (app.reading?.conditions.source.isManual == true
                ? "Entered by hand" : "Location not set")
    }

    // MARK: - Arc

    private var arcBlock: some View {
        SunArc(mode: arcMode, dim: arcDim) {
            if !ratioBelowArc { ratioText }
        }
        .frame(maxWidth: .infinity, minHeight: 250, maxHeight: 290)
        .shadowSweep(trigger: app.sweepTrigger)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.reading?.accessibilitySummary(at: now)
                            ?? "No reading yet. Turn the rings to explore.")
        .overlay(alignment: .bottom) {
            if ratioBelowArc { ratioText.padding(.top, HLSpace.sm) }
        }
    }

    private var arcMode: SunArcMode {
        guard let reading = app.reading else { return .empty }
        switch reading.outcome.band {
        case .none: return .unrestricted
        case .allStop: return .allStop
        case .restricted: return .sectors(workFraction: reading.outcome.workFraction)
        }
    }

    private var arcDim: Double {
        guard let reading = app.reading else { return 1.0 }
        if reading.staleness.isStale { return 0.40 }
        return reading.isEstimate ? 0.85 : 1.0
    }

    @ViewBuilder
    private var ratioText: some View {
        if let reading = app.reading, reading.outcome.band == .restricted,
           let work = reading.workMinutes, let rest = reading.restMinutes {
            VStack(spacing: 0) {
                Text("\(work) / \(rest)")
                    .hlFont(ratioBelowArc ? .displayCompact : .display)
                    .foregroundColor(AppColor.textPrimary)
                    .strikethrough(reading.staleness.isStale, color: AppColor.ember)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("minutes work / minutes rest")
                    .hlLabel()
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Disclaimer and state copy

    /// The disclaimer sits directly beneath the ratio, on the advice screen
    /// itself — never in a settings footer.
    private var disclaimerAndState: some View {
        VStack(alignment: .leading, spacing: HLSpace.sm) {
            DisclaimerLine()

            switch app.conditionsState {
            case .loading where app.reading == nil:
                DialLoadingState()
            case .failed(let error) where app.reading == nil:
                DialErrorState(error: error,
                               onRetry: { Task { await app.refreshConditions() } },
                               onManual: { showingManualEntry = true })
            default:
                if app.reading == nil {
                    DialEmptyState(onGetReading: { Task { await app.refreshConditions() } },
                                   onManual: { showingManualEntry = true })
                } else {
                    populatedState
                }
            }
        }
    }

    @ViewBuilder
    private var populatedState: some View {
        if let reading = app.reading {
            if case .stale(let minutes) = reading.staleness {
                DialStaleState(minutes: minutes,
                               onRefresh: { Task { await app.refreshConditions() } },
                               onManual: { showingManualEntry = true })
            } else {
                switch reading.outcome.band {
                case .allStop: AllStopState()
                case .none: NoRestrictionState()
                case .restricted: EmptyView()
                }
            }
            ForEach(reading.estimateReasons, id: \.rawValue) { reason in
                Text(reason.caption)
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)
            }
            if reading.wbgt.windClamped {
                Text("Wind is near still, so the globe temperature is held at its "
                     + "calm-air bound. The real heat load may be higher.")
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Readouts

    @ViewBuilder
    private var readouts: some View {
        if let reading = app.reading {
            VStack(alignment: .leading, spacing: HLSpace.sm) {
                TickLadderReadout(
                    label: "Adjusted heat load",
                    value: HLFormat.temperature(reading.wbgt.adjustedWBGT,
                                                fahrenheit: app.settings.temperatureUnit.isFahrenheit),
                    caption: reading.wbgt.usedSolarEquation
                        ? "Wet-bulb globe temperature, with sun load"
                        : "Wet-bulb globe temperature, shade equation",
                    range: 22...40,
                    position: reading.wbgt.adjustedWBGT,
                    bandEdges: reading.outcome.bandEdges,
                    markerColour: HeatScale.colour(
                        HeatScale.position(adjustedWBGT: reading.wbgt.adjustedWBGT)),
                    struckThrough: reading.staleness.isStale)

                TickLadderReadout(
                    label: "Drink",
                    value: HLFormat.volume(reading.fluid.ratePerHourMl,
                                           imperial: app.settings.volumeUnit.isImperial)
                        + " per hour",
                    caption: reading.fluid.practicalForm)

                if reading.fluid.dailyCeilingApplied {
                    Text("Reduced: you are close to the 12 litre daily ceiling. "
                         + "Over-drinking in heat carries its own risk.")
                        .hlLabel()
                        .fixedSize(horizontal: false, vertical: true)
                } else if reading.fluid.approachingDailyCeiling {
                    Text("Approaching the 12 litre daily ceiling.")
                        .hlLabel()
                }

                HStack(spacing: HLSpace.md) {
                    MetricCell(label: "Air",
                               value: HLFormat.temperature(
                                reading.conditions.temperatureC,
                                fahrenheit: app.settings.temperatureUnit.isFahrenheit,
                                decimals: 0))
                    MetricCell(label: "Humidity",
                               value: String(format: "%.0f%%", reading.conditions.humidityPercent))
                    MetricCell(label: "Wind",
                               value: String(format: "%.1f m/s", reading.conditions.windSpeedMS))
                }
            }
        }
    }

    // MARK: - Rings

    private var rings: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            DialRing(title: "Workload",
                     options: WorkloadClass.allCases.map(\.name),
                     glyphs: WorkloadClass.allCases.map(\.glyph),
                     index: Binding(
                        get: { WorkloadClass.allCases.firstIndex(of: app.dialState.workload) ?? 1 },
                        set: { app.dialState.workload = WorkloadClass.allCases[$0] }))

            DialRing(title: "Clothing",
                     options: ClothingKind.allCases.map(\.name),
                     glyphs: ClothingKind.allCases.map(\.glyph),
                     index: Binding(
                        get: { ClothingKind.allCases.firstIndex(of: app.dialState.clothing) ?? 0 },
                        set: { app.dialState.clothing = ClothingKind.allCases[$0] }))

            DialRing(title: "Sun or shade",
                     options: SunExposure.allCases.map(\.name),
                     glyphs: SunExposure.allCases.map(\.glyph),
                     index: Binding(
                        get: { SunExposure.allCases.firstIndex(of: app.dialState.exposure) ?? 0 },
                        set: { app.dialState.exposure = SunExposure.allCases[$0] }))
        }
    }

    // MARK: - Primary

    @ViewBuilder
    private var primaryControl: some View {
        if let reading = app.reading {
            switch reading.outcome.band {
            case .restricted:
                PrimaryControl(title: "START",
                               enabled: !reading.staleness.isStale) { app.startSession() }
                if reading.staleness.isStale {
                    Text("Refresh before starting — a ninety-minute-old reading is not "
                         + "a safe basis for a schedule.")
                        .hlLabel()
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .none:
                // Still a shift worth recording, just no cycle to run.
                PrimaryControl(title: "LOG THIS SHIFT") { app.logShiftWithoutCycle() }
            case .allStop:
                PrimaryControl(title: "STOP-WORK CONDITION", enabled: false) { }
            }
        }
    }

    private var attribution: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            BrokenRule(seed: 31)
            Text("Weather data by Open-Meteo.com, CC BY 4.0. Sun load is modelled from "
                 + "cloud cover and solar elevation, not measured.")
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, HLSpace.xs)
        }
    }
}
