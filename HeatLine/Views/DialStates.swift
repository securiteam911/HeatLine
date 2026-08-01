//
//  DialStates.swift
//  Heat Line
//
//  Every state the Dial can be in, written out. There is no bare spinner and no
//  raw error string anywhere: at worst this app is a working instrument asking
//  for two numbers.
//

import SwiftUI

/// The "measured N minutes ago" element. A safety component, not a label —
/// it is what stops a stale WBGT being presented as live.
struct AgeMarker: View {
    let conditions: Conditions
    let staleness: Staleness
    var onRefresh: (() -> Void)?

    var body: some View {
        HStack(spacing: HLSpace.xs) {
            Text(HLFormat.minutesAgo(conditions.age))
                .hlFont(.label)
                .foregroundColor(colour)
            if conditions.source.isManual {
                Text("· entered by hand").hlLabel()
            }
            if let onRefresh {
                Spacer(minLength: HLSpace.xs)
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .foregroundColor(AppColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh conditions")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var colour: Color {
        switch staleness {
        case .fresh: return AppColor.textSecondary
        // Clay at 30–90 minutes. The number still stands.
        case .ageing: return AppColor.accent
        case .stale: return AppColor.accent
        }
    }
}

/// Nothing measured yet — the state a user meets straight out of onboarding.
/// This is where location permission is requested, in context.
struct DialEmptyState: View {
    var onGetReading: () -> Void
    var onManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            WrittenState(
                heading: "Nothing measured yet.",
                body_: "Heat load depends on humidity, wind and sun — not just "
                    + "temperature. Getting a reading uses your location, because sun "
                    + "load cannot be computed without knowing where you are standing.")
            PrimaryControl(title: "GET A READING", action: onGetReading)
            SecondaryControl(title: "ENTER CONDITIONS BY HAND", action: onManual)
        }
    }
}

/// The rings stay live and turnable — nothing about this interface waits on the
/// network.
struct DialLoadingState: View {
    var body: some View {
        WrittenState(heading: "Reading conditions…",
                     body_: "Turn the rings while you wait — the answer will update "
                         + "the moment the reading lands.")
    }
}

/// No network, no cache, no manual entry. Still educational.
struct DialErrorState: View {
    let error: WeatherError
    var onRetry: () -> Void
    var onManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            WrittenState(
                heading: "No conditions yet.",
                body_: error.message + "\n\nTurn the rings to see how workload and "
                    + "clothing change things, then get a reading when you have signal.",
                tone: .warning)
            PrimaryControl(title: "TRY AGAIN", action: onRetry)
            SecondaryControl(title: "ENTER BY HAND", action: onManual)
        }
    }
}

/// Past 90 minutes. The arc dims, the ratio is struck through, and the app
/// refuses to present the number as live.
struct DialStaleState: View {
    let minutes: Int
    var onRefresh: () -> Void
    var onManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.md) {
            WrittenState(
                heading: "This reading is \(minutes) minutes old.",
                body_: "Conditions change fast in the afternoon. The ratio above is "
                    + "struck through because it should not be trusted as it stands.",
                tone: .warning)
            PrimaryControl(title: "REFRESH", action: onRefresh)
            SecondaryControl(title: "ENTER BY HAND", action: onManual)
        }
    }
}

/// Above the published ceiling. Written, never a 0/60 ratio.
struct AllStopState: View {
    var body: some View {
        WrittenState(
            heading: "Stop-work condition.",
            body_: "Above the published limit for this workload and clothing. This is "
                + "a stop-work condition, not a shorter cycle. Reduce the work rate, "
                + "change clothing, or move to shade and re-check — turn the rings "
                + "below and you will see which change brings it back into range.",
            tone: .stop)
    }
}

/// Below the restriction threshold. The app does not invent a ratio to have
/// something to show.
struct NoRestrictionState: View {
    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            Text("No heat restriction today.")
                .hlFont(.title)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Work normally. Drink to thirst.")
                .hlFont(.body)
                .foregroundColor(AppColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The 90-minute banner during a running session. It says the number is old and
/// deliberately does not touch the schedule.
struct SessionStaleBanner: View {
    let message: String

    var body: some View {
        HStack(spacing: HLSpace.sm) {
            Rectangle().fill(AppColor.accent).frame(width: 3)
            Text(message)
                .hlFont(.label)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, HLSpace.xs)
    }
}
