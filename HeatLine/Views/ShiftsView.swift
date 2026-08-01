//
//  ShiftsView.swift
//  Heat Line
//
//  Chart-first. There is no list here at all: the season is a chart of shift
//  marks, and a shift is opened by tapping its mark.
//
//  Beneath sits the 14-day acclimatisation strip, which is the visible evidence
//  for a number that changes the maths on every other screen.
//

import SwiftUI

struct ShiftsView: View {
    @EnvironmentObject private var app: AppState
    @State private var selected: Shift?
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Beyond this many marks the chart bins by week.
    private let binThreshold = 60

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HLSpace.lg) {
                    if app.shifts.isEmpty {
                        emptyState
                    } else {
                        chart
                    }
                    BrokenRule(seed: 51)
                    acclimatisationStrip
                }
                .padding(.horizontal, HLSpace.lg)
                .padding(.bottom, HLSpace.xl)
                .padding(.top, HLSpace.md)
            }
            .scrollIndicators(.hidden)
            .background(AppColor.surface.ignoresSafeArea())
            .navigationTitle("Shifts")
            .navigationBarTitleDisplayMode(.inline)
            // `.navigationDestination(item:)` is iOS 17; the isPresented form
            // is the 16.0-safe equivalent.
            .navigationDestination(isPresented: Binding(
                get: { selected != nil },
                set: { if !$0 { selected = nil } })) {
                    if let selected {
                        ShiftDetailView(shift: selected)
                    }
                }
            .onAppear {
                guard !appeared else { return }
                appeared = true
            }
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            WrittenState(
                heading: "No shifts logged yet.",
                body_: "Once you've run a few, this shows how much heat you've actually "
                    + "been working in — and whether you're acclimatised.")
            // The ladder and the band are drawn but unfilled, so the screen
            // teaches what it will be worth rather than announcing absence.
            TickScale(range: 22...38, value: nil, height: 120)
            Text("Peak heat load per shift, once there are shifts to show.")
                .hlLabel()
        }
    }

    // MARK: - Chart

    private var marks: [ChartMark] {
        let sorted = app.shifts.sorted { $0.startedAt < $1.startedAt }
        guard sorted.count > binThreshold else {
            return sorted.map {
                ChartMark(id: $0.id, date: $0.startedAt, hours: $0.workedHours,
                          peak: $0.peakAdjustedWBGT, estimate: $0.isEstimate,
                          shift: $0, count: 1)
            }
        }
        // Bin by week beyond 60 marks; the detail is reached by opening a week.
        let cal = Calendar.current
        let groups = Dictionary(grouping: sorted) { shift -> Date in
            cal.dateInterval(of: .weekOfYear, for: shift.startedAt)?.start
                ?? cal.startOfDay(for: shift.startedAt)
        }
        return groups.keys.sorted().compactMap { week in
            guard let bucket = groups[week], let representative = bucket.first else { return nil }
            return ChartMark(id: representative.id, date: week,
                             hours: bucket.reduce(0) { $0 + $1.workedHours },
                             peak: bucket.compactMap(\.peakAdjustedWBGT).max(),
                             estimate: bucket.allSatisfy(\.isEstimate),
                             shift: representative, count: bucket.count)
        }
    }

    private var chart: some View {
        let data = marks
        let maxHours = max(data.map(\.hours).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: HLSpace.sm) {
            Text(data.count == app.shifts.count ? "This season" : "This season, by week")
                .hlLabel()

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(data.enumerated()), id: \.element.id) { index, mark in
                    ShiftMarkView(mark: mark, maxHours: maxHours,
                                  delay: HLMotion.staggerDelay(index,
                                                               reduceMotion: reduceMotion)) {
                        Haptics.selection()
                        selected = mark.shift
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(height: 170)

            TickScale(range: 0...Double(max(data.count, 1)), value: nil, height: 14)

            Text("Bar height is hours worked. Colour is the peak heat load, from shade "
                 + "blue to clay to ember. An open bar is a shade estimate — no sun "
                 + "load was included.")
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Strip

    private var acclimatisationStrip: some View {
        AcclimatisationStrip(
            days: Acclimatisation.strip(exposureDays: app.document.exposureDays, asOf: Date()),
            state: app.profile.acclimatisation,
            exposureCount: Acclimatisation.exposureDayCount(app.document.exposureDays,
                                                            asOf: Date()))
    }
}

struct ChartMark: Identifiable {
    let id: UUID
    let date: Date
    let hours: Double
    let peak: Double?
    let estimate: Bool
    let shift: Shift
    let count: Int
}

private struct ShiftMarkView: View {
    let mark: ChartMark
    let maxHours: Double
    let delay: Double
    let action: () -> Void

    @State private var grown = false
    @State private var lifted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: {
            withAnimation(HLMotion.resolve(HLMotion.base, reduceMotion: reduceMotion)) {
                lifted = true
            }
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { lifted = false }
        }) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Group {
                    if mark.estimate {
                        // Open mark: estimates are never silently mixed with
                        // measured readings.
                        Rectangle().stroke(colour, lineWidth: 1.5)
                    } else {
                        Rectangle().fill(colour)
                    }
                }
                .frame(width: 14, height: height)
            }
            .frame(height: 170)
            .offset(y: lifted ? -4 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .onAppear {
            guard !grown else { return }
            if reduceMotion { grown = true; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(HLMotion.base) { grown = true }
            }
        }
    }

    private var height: CGFloat {
        let full = CGFloat(max(mark.hours / maxHours, 0.05)) * 150
        return grown ? max(full, 6) : 0
    }

    private var colour: Color {
        guard let peak = mark.peak else { return AppColor.textSecondary }
        return HeatScale.colour(HeatScale.position(adjustedWBGT: peak))
    }

    private var label: String {
        let date = HLFormat.dayMonth.string(from: mark.date)
        let hours = String(format: "%.1f hours", mark.hours)
        let peak = mark.peak.map { String(format: ", peak %.1f degrees", $0) } ?? ""
        let bin = mark.count > 1 ? ", \(mark.count) shifts" : ""
        return "\(date), \(hours)\(peak)\(bin)"
            + (mark.estimate ? ", shade estimate" : "")
    }
}
