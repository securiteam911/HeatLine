//
//  RuledSection.swift
//  Heat Line
//
//  Setup's ruled-page idiom, and the shared primitives that carry written copy
//  on the advice screens. 0pt radius throughout, chalk rules instead of cards.
//

import SwiftUI

struct RuledSection<Content: View>: View {
    let title: String
    var seed: Int = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .hlFont(.title)
                .foregroundColor(AppColor.textPrimary)
                .padding(.bottom, HLSpace.xs)
            BrokenRule(colour: AppColor.textSecondary, seed: seed)
                .padding(.bottom, HLSpace.sm)
            content()
        }
        .padding(.vertical, HLSpace.sm)
    }
}

/// One row of a ruled section. Not a card — a rule under a line of text.
struct RuledRow<Trailing: View>: View {
    let label: String
    var detail: String?
    var seed: Int = 0
    var showsRule: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: HLSpace.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .hlFont(.body)
                        .foregroundColor(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        Text(detail)
                            .hlLabel()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: HLSpace.xs)
                trailing()
            }
            .padding(.vertical, HLSpace.sm)
            if showsRule { BrokenRule(seed: seed) }
        }
    }
}

extension RuledRow where Trailing == EmptyView {
    init(label: String, detail: String? = nil, seed: Int = 0, showsRule: Bool = true) {
        self.init(label: label, detail: detail, seed: seed,
                  showsRule: showsRule, trailing: { EmptyView() })
    }
}

/// The persistent one-liner. It sits on the advice screens themselves, directly
/// beneath the answer — never in a settings footer.
struct DisclaimerLine: View {
    var body: some View {
        Text("Guidance from published heat-stress tables. Not a workplace heat plan or medical advice.")
            .hlLabel()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// The full form, at the head of Setup's METHOD section.
struct DisclaimerBlock: View {
    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.xs) {
            Text("What this app is, and is not")
                .hlFont(.body)
                .foregroundColor(AppColor.textPrimary)
            Text("""
                 Heat Line computes a work/rest ratio and a fluid rate from published \
                 heat-stress models using the conditions at your location, the work you \
                 say you are doing and what you say you are wearing. It is guidance, not \
                 a workplace heat plan, not an occupational-health assessment and not \
                 medical advice.

                 The models assume a healthy adult who is not taking medication that \
                 affects heat tolerance. Individual tolerance varies widely with fitness, \
                 age, illness, medication, alcohol and sleep. If you feel unwell — \
                 dizzy, confused, nauseated, or you have stopped sweating — stop work and \
                 get help. Do not wait for a timer.

                 Where your employer has a heat plan, that plan governs.
                 """)
                .hlFont(.body)
                .foregroundColor(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A written state composition: a heading, a paragraph and optional controls.
/// Used for every empty, error and edge state — there is no bare spinner and no
/// raw error string anywhere in this app.
struct WrittenState<Controls: View>: View {
    let heading: String
    let body_: String
    var tone: Tone = .neutral
    @ViewBuilder var controls: () -> Controls

    enum Tone { case neutral, warning, stop }

    var body: some View {
        VStack(alignment: .leading, spacing: HLSpace.sm) {
            if tone != .neutral {
                Rectangle()
                    .fill(tone == .stop ? AppColor.ember : AppColor.accent)
                    .frame(height: 3)
                    .accessibilityHidden(true)
            }
            Text(heading)
                .hlFont(.title)
                // Small text never sits in clay or ember — it fails AA against
                // both surfaces. The coloured rule above carries the urgency.
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(body_)
                .hlFont(.body)
                .foregroundColor(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            controls()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension WrittenState where Controls == EmptyView {
    init(heading: String, body_: String, tone: Tone = .neutral) {
        self.init(heading: heading, body_: body_, tone: tone, controls: { EmptyView() })
    }
}

// MARK: - Controls

/// The full-width primary. Hard rectangle, flat fill, no radius.
struct PrimaryControl: View {
    let title: String
    var enabled: Bool = true
    var destructiveTone: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .hlFont(.title)
                .frame(maxWidth: .infinity)
                .padding(.vertical, HLSpace.md)
                .background(background)
                .foregroundColor(foreground)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .frame(minHeight: HLShape.minHitTarget)
        .accessibilityAddTraits(enabled ? [] : .isStaticText)
    }

    private var background: Color {
        guard enabled else { return AppColor.arcTrack }
        return destructiveTone ? AppColor.ember : AppColor.accent
    }

    private var foreground: Color {
        enabled ? AppColor.surface : AppColor.textSecondary
    }
}

/// The quieter sibling: an outlined rectangle.
struct SecondaryControl: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .hlFont(.body)
                .frame(maxWidth: .infinity)
                .padding(.vertical, HLSpace.sm)
                .overlay(Rectangle().stroke(AppColor.textSecondary, lineWidth: 1))
                .foregroundColor(AppColor.textPrimary)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .frame(minHeight: HLShape.minHitTarget)
    }
}
