//
//  OnboardingEntryPages.swift
//  Heat Line
//
//  The two pages where the user enters their own first real data.
//
//  Page 5 replaces the account screen the original specification put here.
//  This app has no accounts, so instead of asserting a default the app asks the
//  question the default was standing in for: how many of the last fourteen days
//  have you actually worked in this heat? That is what acclimatisation is
//  computed from everywhere else in the app, so collecting it here is more
//  honest than pre-selecting a state and explaining it afterwards.
//
//  Nothing collected on either page is decorative: the workload and clothing
//  set the rings that produce the very first ratio, and the acclimatisation
//  state selects which half of the work/rest table is read — worth up to 3 °C
//  of WBGT.
//

import SwiftUI

// MARK: - Page 5

struct DaysInHeatPage: View {
    @Binding var days: Int
    @Binding var acclimatised: Bool
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            Text("How much heat have you been in?")
                .hlFont(.title)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Count the days in the last two weeks you did physical work outdoors "
                 + "in the heat. Seven or more and you have probably built some "
                 + "acclimatisation. Fewer, and the app will give you more rest than "
                 + "the person next to you — which is the right answer.")
                .hlFont(.body)
                .foregroundColor(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: HLSpace.xs) {
                Text("\(days)")
                    .hlFont(.display)
                    .foregroundColor(AppColor.textPrimary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(days == 1 ? "day in the last 14" : "days in the last 14")
                    .hlLabel()
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(days) days in the last 14")

            // The 14-day strip, filled from the left, so the number has a shape.
            Canvas { context, size in
                let cell = size.width / 14
                for i in 0..<14 {
                    let rect = CGRect(x: CGFloat(i) * cell + 1, y: 0,
                                      width: cell - 2, height: size.height)
                    context.fill(Path(rect),
                                 with: .color(i < days ? AppColor.accent : AppColor.arcTrack))
                }
            }
            .frame(height: 26)
            .accessibilityHidden(true)

            Text(days >= Acclimatisation.daysRequired
                 ? "That is enough exposure to offer acclimatised. You can still choose "
                    + "unacclimatised on the next page — it is the safer of the two."
                 : "The app will start you unacclimatised.")
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: HLSpace.sm)
            BrokenRule(seed: 7)

            DialRing(title: "Days worked in heat",
                     options: (0...14).map { $0 == 1 ? "1 day" : "\($0) days" },
                     glyphs: Array(repeating: DialGlyph.Kind.sun, count: 15),
                     index: $days) { value in
                // Never silently switched on — this only offers it.
                if value < Acclimatisation.daysRequired { acclimatised = false }
            }

            // A data-entry page commits deliberately rather than turning itself.
            PrimaryControl(title: "CONTINUE", action: onContinue)
                .padding(.bottom, HLSpace.lg)
        }
    }
}

// MARK: - Page 6

struct HowYouWorkPage: View {
    @Binding var workloadIndex: Int
    @Binding var clothingIndex: Int
    @Binding var acclimatised: Bool
    let daysInHeat: Int
    var onConfirm: () -> Void

    private var canOfferAcclimatised: Bool {
        daysInHeat >= Acclimatisation.daysRequired
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HLSpace.md) {
                Text("How you work.")
                    .hlFont(.title)
                    .foregroundColor(AppColor.textPrimary)

                Text("Set the two rings to what a normal day looks like. These become "
                     + "your starting point on the Dial — you can turn them any time.")
                    .hlFont(.body)
                    .foregroundColor(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                DialRing(title: "Workload",
                         options: WorkloadClass.allCases.map(\.name),
                         glyphs: WorkloadClass.allCases.map(\.glyph),
                         index: $workloadIndex)

                Text(WorkloadClass.allCases[min(workloadIndex, 3)].activity)
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)

                BrokenRule(seed: 11)

                DialRing(title: "Clothing",
                         options: ClothingKind.allCases.map(\.name),
                         glyphs: ClothingKind.allCases.map(\.glyph),
                         index: $clothingIndex)

                Text(ClothingKind.allCases[min(clothingIndex, 3)].detail)
                    .hlLabel()

                BrokenRule(seed: 13)

                acclimatisationChoice

                PrimaryControl(title: "OPEN THE DIAL", action: onConfirm)
                    .padding(.top, HLSpace.xs)
                    .padding(.bottom, HLSpace.xl)
            }
        }
        .scrollIndicators(.hidden)
    }

    private var acclimatisationChoice: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            Text("Acclimatisation")
                .hlLabel()

            if canOfferAcclimatised {
                // Unacclimatised stays pre-selected even when the exposure
                // qualifies: it is the safer of the two, and this is a choice
                // rather than an inference.
                HStack(spacing: 0) {
                    ForEach(AcclimatisationState.allCases, id: \.rawValue) { state in
                        Button {
                            acclimatised = (state == .acclimatised)
                            Haptics.impact(.rigid)
                        } label: {
                            Text(state.name)
                                .hlFont(.body)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, HLSpace.sm)
                                .background(isSelected(state) ? AppColor.accent : Color.clear)
                                .foregroundColor(isSelected(state)
                                                 ? AppColor.surface : AppColor.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(Rectangle().stroke(AppColor.textSecondary, lineWidth: 1))
                .frame(minHeight: HLShape.minHitTarget)
            } else {
                Text("Unacclimatised. You told us \(daysInHeat) "
                     + "\(daysInHeat == 1 ? "day" : "days") in the last two weeks, and "
                     + "acclimatisation takes seven to fourteen. The app will offer to "
                     + "change this once you have logged the days.")
                    .hlFont(.body)
                    .foregroundColor(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func isSelected(_ state: AcclimatisationState) -> Bool {
        (state == .acclimatised) == acclimatised
    }
}
