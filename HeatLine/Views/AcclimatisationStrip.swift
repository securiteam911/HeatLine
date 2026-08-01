//
//  AcclimatisationStrip.swift
//  Heat Line
//
//  The 14-day band. This is not decoration: acclimatisation is computed from
//  these days, and it selects which half of the work/rest table the app reads —
//  worth up to 3 °C of WBGT. Showing the evidence beside the conclusion is what
//  makes the state auditable rather than asserted.
//

import SwiftUI

struct AcclimatisationStrip: View {
    /// Oldest first, 14 entries.
    let days: [Bool]
    let state: AcclimatisationState
    let exposureCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 14 days").hlLabel()
                Spacer(minLength: HLSpace.sm)
                Text(state.name).hlMetric()
            }

            Canvas { context, size in
                let cell = size.width / CGFloat(max(days.count, 1))
                for (index, worked) in days.enumerated() {
                    let rect = CGRect(x: CGFloat(index) * cell + 1, y: 0,
                                      width: cell - 2, height: size.height)
                    if worked {
                        context.fill(Path(rect), with: .color(AppColor.accent))
                    } else {
                        context.stroke(Path(rect), with: .color(AppColor.arcTrack),
                                       style: StrokeStyle(lineWidth: 1))
                    }
                }
            }
            .frame(height: 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(exposureCount) of the last 14 days had logged exposure")

            Text(caption)
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var caption: String {
        let plural = exposureCount == 1 ? "day" : "days"
        if state == .acclimatised {
            return "\(exposureCount) \(plural) logged. Acclimatisation is built over "
                + "7–14 days of progressive exposure and largely lost after about a "
                + "week away from heat."
        }
        if exposureCount >= Acclimatisation.daysRequired {
            return "\(exposureCount) \(plural) logged — enough to switch to acclimatised "
                + "in Setup if that matches how you feel. Unacclimatised is the safer "
                + "of the two."
        }
        return "\(exposureCount) \(plural) logged. Acclimatisation takes 7–14 days of "
            + "progressive exposure, so the app is giving you more rest until then."
    }
}
