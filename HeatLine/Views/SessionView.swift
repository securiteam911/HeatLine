//
//  SessionView.swift
//  Heat Line
//
//  A running session is a mode, so it takes the whole screen — it must not be
//  one tap away from being lost.
//
//  The countdown is read from `SessionModel`, which
//  computes it from the wall clock. Nothing here accumulates elapsed time, and
//  the view dying takes the animation with it.
//

import SwiftUI
import Combine

struct SessionView: View {
    @ObservedObject var session: SessionModel
    @EnvironmentObject private var app: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Deliberately a stored ticker rather than
    /// `TimelineView(.periodic(from: .now, by: 1))`.
    ///
    /// With TimelineView the schedule would be re-anchored at a fresh `.now` on
    /// every body evaluation, and `reconcile` publishes on each tick — so the
    /// view invalidated itself in a tight loop and never rendered at all. A
    /// stored publisher is stable across evaluations, and `.onReceive` owns the
    /// subscription so it dies with the view.
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        content
            .background(background.ignoresSafeArea())
            .onReceive(ticker) { date in
                // The countdown is recomputed from the wall clock, never from
                // an accumulated tick count — the tick only says "look again".
                session.reconcile(now: date)
            }
            .onAppear {
                session.reconcile()
                if let staleness = app.reading?.staleness {
                    session.updateStaleBanner(for: staleness)
                }
            }
    }

    private var background: Color {
        session.replay.currentKind == .rest ? AppColor.surfaceElevated : AppColor.surface
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HLSpace.md) {
                notices

                PhaseArc(progress: session.progress,
                         isRest: session.isRest,
                         isAllStop: isAllStop) {
                    countdown
                }
                .frame(maxWidth: .infinity, minHeight: 250, maxHeight: 290)

                Text(session.isPaused ? "Paused — the schedule is not running."
                                      : session.phraseUntil)
                    .hlFont(.title)
                    .foregroundColor(AppColor.textPrimary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)

                if session.isRest {
                    Text("Shade if you can. Loosen or remove outer layers.")
                        .hlFont(.body)
                        .foregroundColor(AppColor.textSecondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isAllStop {
                    WrittenState(
                        heading: "Conditions are now a stop-work condition.",
                        body_: "Stop working and get out of the heat. The countdown "
                            + "below continues as a rest timer only.",
                        tone: .stop)
                }

                BrokenRule(seed: 41)
                fluidRow
                BrokenRule(seed: 43)
                controls
                DisclaimerLine()
            }
            .padding(.horizontal, HLSpace.lg)
            .padding(.bottom, HLSpace.xl)
            .padding(.top, HLSpace.md)
        }
        .scrollIndicators(.hidden)
    }

    private var isAllStop: Bool { app.reading?.outcome.band == .allStop }

    // MARK: - Countdown

    private var countdown: some View {
        VStack(spacing: 0) {
            Text(HLFormat.mmss(session.remaining))
                .hlFont(.countdown)
                .foregroundColor(AppColor.textPrimary)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(session.isRest ? "minutes of rest" : "minutes of work")
                .hlLabel()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(session.remaining / 60)) minutes remaining, "
                            + (session.isRest ? "resting" : "working"))
    }

    // MARK: - Notices

    @ViewBuilder
    private var notices: some View {
        if let sentence = session.awaySentence {
            HStack(alignment: .top, spacing: HLSpace.sm) {
                Rectangle().fill(AppColor.accent).frame(width: 3)
                Text(sentence)
                    .hlFont(.body)
                    .foregroundColor(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    session.awaySentence = nil
                } label: {
                    Image(systemName: "xmark")
                        .foregroundColor(AppColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
            .padding(.vertical, HLSpace.xs)
        }

        if let note = session.ratioChangeNote {
            HStack(alignment: .top, spacing: HLSpace.sm) {
                Rectangle().fill(AppColor.positive).frame(width: 3)
                Text(note)
                    .hlFont(.body)
                    .foregroundColor(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    session.ratioChangeNote = nil
                } label: {
                    Image(systemName: "xmark")
                        .foregroundColor(AppColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
            .padding(.vertical, HLSpace.xs)
        }

        if let banner = session.staleBanner {
            SessionStaleBanner(message: banner)
        }

        if !session.notificationsAvailable {
            Text("Notifications are off, so nothing will buzz when a phase ends. "
                 + "Keep the screen awake, or turn them on in iOS Settings. The "
                 + "schedule below still runs correctly either way.")
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Fluid

    private var fluidRow: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Drink").hlLabel()
                Spacer(minLength: HLSpace.sm)
                Text(HLFormat.volume(session.totalFluidMl,
                                     imperial: app.settings.volumeUnit.isImperial)
                     + " this shift")
                    .hlMetric()
            }

            if let plan = app.reading?.fluid {
                HStack(spacing: HLSpace.xs) {
                    ForEach(0..<FluidModel.ticksPerHour, id: \.self) { index in
                        FluidTickMark(taken: index < session.fluidTicksTakenThisHour) {
                            session.logFluidTick(millilitres: plan.millilitresPerTick)
                        }
                    }
                    Spacer(minLength: 0)
                }
                Text(plan.practicalForm + " · "
                     + HLFormat.volume(plan.ratePerHourMl,
                                       imperial: app.settings.volumeUnit.isImperial)
                     + " per hour")
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)

                if plan.dailyCeilingApplied {
                    Text("The 12 litre daily ceiling is reducing this rate. "
                         + "Do not drink past it — over-drinking in heat is its own risk.")
                        .hlLabel()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: HLSpace.sm) {
            HStack(spacing: HLSpace.sm) {
                SecondaryControl(title: session.isPaused ? "RESUME" : "PAUSE") {
                    session.togglePause()
                }
                // The worker's judgement overrides the table, always.
                SecondaryControl(title: "SKIP TO REST",
                                 enabled: !session.isRest && !session.isPaused) {
                    session.skipToRest()
                }
            }
            PrimaryControl(title: "END SHIFT", destructiveTone: true) {
                session.end()
            }
        }
    }
}

/// One mark per planned drink in the hour, tapped as taken.
struct FluidTickMark: View {
    let taken: Bool
    let action: () -> Void

    @State private var fill: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            action()
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { fill = 1 }
        } label: {
            Rectangle()
                .stroke(AppColor.textSecondary, lineWidth: 1)
                .background(
                    Rectangle()
                        .fill(AppColor.positive)
                        .scaleEffect(y: taken ? 1 : fill, anchor: .bottom)
                )
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(taken ? "Drink taken" : "Mark a drink as taken")
    }
}
