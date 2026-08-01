//
//  ShiftDetailView.swift
//  Heat Line
//
//  What actually happened in one shift: the hourly heat curve with the work and
//  rest phases drawn beneath it as a band, so the cycle can be read against the
//  heat that produced it.
//
//  Rests taken versus scheduled is shown plainly, without judgement copy. This
//  is a safety tool; a shift where someone worked through their rests is
//  information, not a failing grade.
//

import SwiftUI

struct ShiftDetailView: View {
    let shift: Shift
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var note: String = ""
    @State private var confirmingDelete = false
    @FocusState private var noteFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HLSpace.lg) {
                header
                curve
                totals
                conditionsProvenance
                DisclaimerLine()
                BrokenRule(seed: 61)
                noteField
                deleteControl
            }
            .padding(.horizontal, HLSpace.lg)
            .padding(.bottom, HLSpace.xl)
            .padding(.top, HLSpace.md)
        }
        .scrollIndicators(.hidden)
        .background(AppColor.surface.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { noteFocused = false }
        .navigationTitle(HLFormat.dayMonth.string(from: shift.startedAt))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { noteFocused = false }
            }
        }
        .onAppear { note = shift.note }
        .onDisappear {
            if note != shift.note { app.updateNote(note, for: shift.id) }
        }
        .alert("Delete this shift?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                app.deleteShift(shift)
                dismiss()
            }
        } message: {
            Text("This removes the shift, its readings and its exposure day. "
                 + "Your acclimatisation is computed from those days, so it may change.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            Text(HLFormat.fullDate.string(from: shift.startedAt))
                .hlFont(.body)
                .foregroundColor(AppColor.textPrimary)
            Text("to " + HLFormat.time(shift.endedAt))
                .hlLabel()
            if shift.endedAutomatically {
                Text("Ended automatically — left running.").hlLabel()
            }
            if shift.loggedOnly {
                Text("Logged, not run — there was no heat restriction that day.")
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The single celebration, in its retrospective form: one chalk line
            // under a shift where every rest was taken.
            if shift.allRestsTaken {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SHIFT CLEAR")
                        .hlFont(.label)
                        .foregroundColor(AppColor.textPrimary)
                    Rectangle().fill(AppColor.positive).frame(width: 96, height: 2)
                }
                .padding(.top, HLSpace.xxs)
            }
        }
    }

    // MARK: - Curve + phase band

    private var curve: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            Text("Heat load through the shift").hlLabel()

            Canvas { context, size in
                let readings = shift.readings.sorted { $0.observedAt < $1.observedAt }
                let curveHeight = size.height - 34

                // Ticks, the same ladder as everywhere else.
                var minors = Path(), majors = Path()
                let lo = 22.0, hi = 40.0
                for unit in Int(lo)...Int(hi) {
                    let y = curveHeight * (1 - CGFloat((Double(unit) - lo) / (hi - lo)))
                    let isMajor = unit % HLTick.majorEvery == 0
                    let rect = CGRect(x: 0, y: y,
                                      width: isMajor ? HLTick.majorLength : HLTick.minorLength,
                                      height: isMajor ? HLTick.majorWidth : HLTick.minorWidth)
                    if isMajor { majors.addRect(rect) } else { minors.addRect(rect) }
                }
                context.fill(minors, with: .color(AppColor.arcTrack))
                context.fill(majors, with: .color(AppColor.textSecondary))

                guard readings.count > 0 else { return }
                let span = max(shift.endedAt.timeIntervalSince(shift.startedAt), 60)

                func x(_ date: Date) -> CGFloat {
                    CGFloat(date.timeIntervalSince(shift.startedAt) / span)
                        * (size.width - 18) + 18
                }
                func y(_ value: Double) -> CGFloat {
                    curveHeight * (1 - CGFloat((value - lo) / (hi - lo)))
                }

                var line = Path()
                for (i, reading) in readings.enumerated() {
                    let point = CGPoint(x: x(reading.observedAt), y: y(reading.adjustedWBGT))
                    if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                // An open (dashed) line for a shade estimate, solid for measured.
                context.stroke(line, with: .color(AppColor.accent),
                               style: StrokeStyle(lineWidth: 2,
                                                  dash: shift.isEstimate ? [4, 4] : []))
                for reading in readings {
                    let r = CGRect(x: x(reading.observedAt) - 3,
                                   y: y(reading.adjustedWBGT) - 3, width: 6, height: 6)
                    if reading.isEstimate {
                        context.stroke(Path(r), with: .color(AppColor.accent),
                                       style: StrokeStyle(lineWidth: 1.5))
                    } else {
                        context.fill(Path(r), with: .color(AppColor.accent))
                    }
                }

                // The phase band beneath, so the cycle reads against the heat.
                for phase in shift.phases {
                    let x0 = x(phase.startsAt), x1 = x(min(phase.endsAt, shift.endedAt))
                    guard x1 > x0 else { continue }
                    let rect = CGRect(x: x0, y: size.height - 24,
                                      width: x1 - x0, height: 18)
                    context.fill(Path(rect),
                                 with: .color(phase.kind == .work
                                              ? AppColor.accent : AppColor.positive))
                }
            }
            .frame(height: 190)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(curveAccessibilityLabel)

            HStack(spacing: HLSpace.md) {
                LegendSwatch(colour: AppColor.accent, label: "work")
                LegendSwatch(colour: AppColor.positive, label: "rest")
                Spacer(minLength: 0)
            }

            if shift.isEstimate {
                Text("Shade estimate — no sun load included.")
                    .hlLabel()
            }
        }
    }

    private var curveAccessibilityLabel: String {
        guard let peak = shift.peakAdjustedWBGT else {
            return "No readings recorded for this shift."
        }
        return String(format: "Peak adjusted heat load %.1f degrees, "
                      + "%d readings across the shift.", peak, shift.readings.count)
    }

    // MARK: - Totals

    private var totals: some View {
        VStack(alignment: .leading, spacing: HLSpace.sm) {
            HStack(spacing: HLSpace.md) {
                MetricCell(label: "Worked",
                           value: String(format: "%.1f h", shift.workedSeconds / 3600))
                MetricCell(label: "Rested",
                           value: String(format: "%.1f h", shift.restedSeconds / 3600))
                MetricCell(label: "Rests taken",
                           value: "\(shift.restsTaken) of \(shift.restsScheduled)")
            }
            BrokenRule(seed: 63)
            HStack(spacing: HLSpace.md) {
                MetricCell(label: "Fluid logged",
                           value: HLFormat.volume(shift.fluidLoggedMl,
                                                  imperial: app.settings.volumeUnit.isImperial))
                MetricCell(label: "Prescribed",
                           value: HLFormat.volume(shift.fluidPrescribedMl,
                                                  imperial: app.settings.volumeUnit.isImperial))
                MetricCell(label: "Peak load",
                           value: shift.peakAdjustedWBGT.map {
                               HLFormat.temperature($0,
                                   fahrenheit: app.settings.temperatureUnit.isFahrenheit)
                           } ?? "—")
            }
        }
    }

    private var conditionsProvenance: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            BrokenRule(seed: 65)
            Text("Worked as \(shift.dialState.workload.name.lowercased()) in "
                 + "\(shift.dialState.clothing.name.lowercased()), "
                 + "\(shift.dialState.exposure.name.lowercased()), "
                 + "\(shift.acclimatisation.name.lowercased()).")
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, HLSpace.xs)
            if let last = shift.readings.last {
                Text("Last reading of the shift was taken "
                     + HLFormat.clockShort.string(from: last.observedAt) + ".")
                    .hlLabel()
            }
        }
    }

    // MARK: - Note and delete

    private var noteField: some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            Text("Notes").hlLabel()
            TextField("How did it go?", text: $note, axis: .vertical)
                .lineLimit(1...5)
                .focused($noteFocused)
                .hlFont(.body)
                .foregroundColor(AppColor.textPrimary)
                .padding(.vertical, HLSpace.sm)
                .overlay(alignment: .bottom) { BrokenRule(seed: 67) }
        }
    }

    private var deleteControl: some View {
        SecondaryControl(title: "DELETE SHIFT") { confirmingDelete = true }
    }
}

struct LegendSwatch: View {
    let colour: Color
    let label: String

    var body: some View {
        HStack(spacing: HLSpace.xxs) {
            Rectangle().fill(colour).frame(width: 14, height: 8)
            Text(label).hlLabel()
        }
        .accessibilityElement(children: .combine)
    }
}
