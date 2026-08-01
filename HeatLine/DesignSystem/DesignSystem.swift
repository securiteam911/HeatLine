//
//  DesignSystem.swift
//  Heat Line
//
//  Tokens only — no inline colours, fonts, radii or durations anywhere in the
//  screens. Mood: arid, exposed, measured.
//
//  Three rules this file enforces that are easy to break later:
//
//  1. NO GREEN. Positive is shade blue. A traffic light in a heat-stress tool
//     trains exactly the wrong reflex — a worker glancing at green does not
//     think "you are still allowed 40 minutes", they think "fine".
//  2. 0pt corner radius everywhere, flat fills, no shadow, no translucency.
//     Under direct sun a phone screen loses every subtlety, so depth is carried
//     by hard value contrast between chalk and clay.
//  3. Labels are 13pt sentence case. Not uppercase, not letterspaced — the copy
//     in this app is plain-spoken instruction and shouting it would undercut it.
//

import SwiftUI
import UIKit

// MARK: - Colour

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: s).scanHexInt64(&rgb)
        self.init(red: CGFloat((rgb & 0xFF0000) >> 16) / 255,
                  green: CGFloat((rgb & 0x00FF00) >> 8) / 255,
                  blue: CGFloat(rgb & 0x0000FF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(hex: String) { self.init(UIColor(hex: hex)) }

    /// Resolves per colour scheme. Built on a dynamic `UIColor` rather than an
    /// asset colorset because this form also honours a forced
    /// `.preferredColorScheme`, which asset colours do not do reliably.
    static func chalk(light: String, dark: String) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// The "chalk & clay" palette.
///
/// Contrast note, measured, load-bearing: clay on chalk is 3.55:1 and ember on
/// the dark surface is 3.21:1 — both below AA for small text. **Clay and ember
/// are fills, rules, arc sectors and 72pt display only.** Small-text emphasis
/// (the stop-work copy, the staleness line) uses `textPrimary` beside an ember
/// rule instead of ember text.
///
/// On "ember keeps its luminance in dark mode": literal equal luminance (0.077)
/// would be invisible on `#191714`. The intent is honoured as *the most
/// saturated, lowest-value chromatic in both schemes*, so a stop-work condition
/// never becomes subtler at night — which is when a night-shift roofer is most
/// likely to see it.
enum AppColor {
    static let surface         = Color.chalk(light: "F0EBE1", dark: "191714")
    static let surfaceElevated = Color.chalk(light: "F8F5EE", dark: "232019")
    static let accent          = Color.chalk(light: "C0603C", dark: "D87550")   // clay
    static let accentMuted     = Color.chalk(light: "DCA98F", dark: "8A4A2E")
    static let textPrimary     = Color.chalk(light: "2E2A26", dark: "F0EBE1")
    static let textSecondary   = Color.chalk(light: "6C645B", dark: "A79E92")
    /// Positive is *shade*, never "go".
    static let positive        = Color.chalk(light: "3E5C6B", dark: "6E93A4")
    /// All-stop. Never used for small text.
    static let ember           = Color.chalk(light: "8C2F1D", dark: "B34428")
    static let arcTrack        = Color.chalk(light: "DDD5C7", dark: "332E27")   // bone
    static let rule            = Color.chalk(light: "D6CDBD", dark: "3A342C")
}

/// The heat scale: shade blue → clay → ember. Used by the season chart marks
/// and by the arc's sector fill. Interpolates inside a trait-aware `UIColor`
/// block so the ramp is correct in both schemes without two code paths.
enum HeatScale {
    /// `t` is 0 at the bottom of the scale, 1 at the top.
    static func colour(_ t: Double) -> Color {
        let x = min(max(t, 0), 1)
        return Color(UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let cold = UIColor(hex: dark ? "6E93A4" : "3E5C6B")
            let mid  = UIColor(hex: dark ? "D87550" : "C0603C")
            let hot  = UIColor(hex: dark ? "B34428" : "8C2F1D")
            return x < 0.5 ? lerp(cold, mid, x * 2) : lerp(mid, hot, (x - 0.5) * 2)
        })
    }

    /// Position of an adjusted WBGT on the scale. 22 °C reads as the bottom and
    /// 34 °C as the top — chosen to span the whole published table rather than
    /// any one row, so a mark's colour means the same thing on every screen.
    static func position(adjustedWBGT: Double) -> Double {
        (adjustedWBGT - 22.0) / 12.0
    }

    private static func lerp(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar + (br - ar) * t,
                       green: ag + (bg - ag) * t,
                       blue: ab + (bb - ab) * t,
                       alpha: 1)
    }
}

// MARK: - Type

/// The differentiating axis in this app is **optical size at a calm weight**:
/// the ratio is set at 72pt in `.medium`, because a number that large does not
/// need to shout.
enum HLFontRole {
    case display          // the ratio "40 / 20"
    case displayCompact   // the ratio once Dynamic Type pushes it below the arc
    case countdown        // monospaced digits, so a running clock cannot jitter
    case title
    case body
    case label            // sentence case, never uppercase
    case metric           // monospaced digits, aligned to the tick ladder
    case tab

    var size: CGFloat {
        switch self {
        case .display, .countdown: return 72
        case .displayCompact:      return 48
        case .title:               return 20
        case .body:                return 16
        case .label:               return 13
        case .metric:              return 15
        case .tab:                 return 15
        }
    }

    var weight: Font.Weight {
        switch self {
        case .display, .displayCompact, .countdown: return .medium
        case .title:                                return .semibold
        case .tab:                                  return .medium
        default:                                    return .regular
        }
    }

    var tracking: CGFloat {
        switch self {
        case .display, .countdown: return -2.0
        case .displayCompact:      return -1.2
        default:                   return 0
        }
    }

    var monospacedDigit: Bool {
        switch self {
        case .countdown, .metric: return true
        default:                  return false
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .display, .displayCompact, .countdown: return .largeTitle
        case .title:                                return .title3
        case .body:                                 return .body
        case .label:                                return .footnote
        case .metric, .tab:                         return .subheadline
        }
    }
}

/// G7: every font goes through `UIFontMetrics` via `@ScaledMetric(relativeTo:)`
/// so Dynamic Type actually scales, rather than baking a fixed `Font`.
private struct HLFontModifier: ViewModifier {
    let role: HLFontRole
    @ScaledMetric private var scaled: CGFloat

    init(role: HLFontRole) {
        self.role = role
        _scaled = ScaledMetric(wrappedValue: role.size, relativeTo: role.textStyle)
    }

    func body(content: Content) -> some View {
        // Font.system carries the design on 16.0; `.fontDesign(_:)` is 16.1.
        var font = Font.system(size: scaled, weight: role.weight, design: .default)
        if role.monospacedDigit { font = font.monospacedDigit() }
        return content.font(font).tracking(role.tracking)
    }
}

extension View {
    func hlFont(_ role: HLFontRole) -> some View { modifier(HLFontModifier(role: role)) }

    /// Sentence-case caption. Deliberately no `.textCase(.uppercase)` and no
    /// tracking — see the header.
    func hlLabel(_ colour: Color = AppColor.textSecondary) -> some View {
        hlFont(.label).foregroundColor(colour)
    }

    func hlMetric(_ colour: Color = AppColor.textPrimary) -> some View {
        hlFont(.metric).foregroundColor(colour)
    }

    /// Global Dynamic Type ceiling (G7). Applied once at the root and once at
    /// the splash, which is outside the root's hierarchy.
    func hlTypeCap() -> some View { dynamicTypeSize(...DynamicTypeSize.accessibility2) }
}

// MARK: - Shape

enum HLShape {
    /// Zero. Everywhere. There is not a rounded corner in this app.
    static let radius: CGFloat = 0
    static let hairline: CGFloat = 1
    static let arcTrackWidth: CGFloat = 26
    static let ringWidth: CGFloat = 34
    /// Gloves and glare: a ring notch target is never smaller than this, at any
    /// Dynamic Type size.
    static let minHitTarget: CGFloat = 60
}

enum HLSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

/// The arc is 240°, open at the bottom — a sundial gnomon shadow, not a gauge
/// dial, and specifically not a closed radial disc.
enum HLArc {
    static let sweep: Double = 240
    /// SwiftUI angles: 0° is right, positive is clockwise (y grows downward).
    /// A 120° gap centred on 90° (straight down) leaves the arc open at the
    /// bottom and symmetric about vertical.
    static let start: Double = 150
    static let end: Double = 30       // == start + sweep, modulo 360

    static func angle(atFraction f: Double) -> Angle {
        .degrees(start + sweep * min(max(f, 0), 1))
    }

    /// Distance from the arc's outer edge to the frame edge: half the track,
    /// plus the tick ladder, plus a hair.
    static func margin(trackWidth: CGFloat = HLShape.arcTrackWidth) -> CGFloat {
        trackWidth / 2 + HLTick.majorLength + 4
    }

    /// A 240° arc open at the bottom does not fill a square. Its drawn content
    /// spans from the top of the circle down only as far as the leg ends, which
    /// sit at y = centre + R·sin(30°) = centre + 0.5·R:
    ///
    ///     width  needed = 2(R + m)
    ///     height needed = (R + m) + 0.5R + m = 1.5R + 2m
    ///
    /// Solving both for R and taking the smaller fits the arc snugly into
    /// whatever box it is handed, whichever dimension is the binding one. That
    /// is what stops a block of dead space opening under the arc — and it means
    /// callers can give a plain height without having to know the ratio.
    static func geometry(in size: CGSize,
                         trackWidth: CGFloat = HLShape.arcTrackWidth)
    -> (radius: CGFloat, centre: CGPoint) {
        let m = margin(trackWidth: trackWidth)
        let radius = max(min(size.width / 2 - m, (size.height - 2 * m) / 1.5), 1)
        return (radius, CGPoint(x: size.width / 2, y: radius + m))
    }

    /// The snug height for a given width, for callers that want no slack.
    static func height(forWidth width: CGFloat,
                       trackWidth: CGFloat = HLShape.arcTrackWidth) -> CGFloat {
        let m = margin(trackWidth: trackWidth)
        return 0.75 * width + 0.5 * m
    }
}

/// The repeated geometry of the whole app: major ticks every 5 units, minors
/// between. Used identically on the arc, the fluid scale and the hourly curve,
/// so every number in the app is read against the same ruler.
enum HLTick {
    static let majorEvery: Int = 5
    static let minorLength: CGFloat = 6
    static let majorLength: CGFloat = 12
    static let minorWidth: CGFloat = 1
    static let majorWidth: CGFloat = 1.5
    /// Work and rest sectors carry different tick densities as well as
    /// different hues, so the arc's meaning is never colour-only.
    static let workDensity: Int = 1     // a tick per unit
    static let restDensity: Int = 3     // a tick every third unit
}

// MARK: - Motion

enum HLMotion {
    /// Heat makes everything slower; nothing in this app snaps.
    static let base = Animation.spring(response: 0.50, dampingFraction: 0.90)
    static let quick = Animation.spring(response: 0.32, dampingFraction: 0.92)
    /// The signature move: a hard-edged shadow band crossing the arc.
    static let sweepDuration: Double = 0.55
    /// The ratio digits rolling to a new value.
    static let digitRoll: Double = 0.35
    /// Season-chart marks drawing left→right.
    static let chartStagger: Double = 0.04

    static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Reduce Motion turns the sweep into a cross-fade and removes the roll —
    /// but the arc still redraws, because the redraw *is* the information.
    static func sweep(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : .easeInOut(duration: sweepDuration)
    }

    static func staggerDelay(_ index: Int, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : Double(index) * chartStagger
    }
}

// MARK: - Formatters (G7: static let, never rebuilt in a body)

enum HLFormat {
    static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    static let clockShort: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    static let dayMonth: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("d MMM")
        return f
    }()

    static let fullDate: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    /// Wall-clock time of a phase boundary. Absolute time survives a glance
    /// better than a duration, which is why the session screen shows both.
    static func time(_ date: Date) -> String { clock.string(from: date) }

    static func mmss(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// Temperature for display only. The tables and the whole engine stay in
    /// °C — conversion happens here, at the boundary, and never re-tabulates a
    /// threshold.
    static func temperature(_ celsius: Double, fahrenheit: Bool, decimals: Int = 1) -> String {
        let v = fahrenheit ? celsius * 9 / 5 + 32 : celsius
        return String(format: "%.\(decimals)f°\(fahrenheit ? "F" : "C")", v)
    }

    /// A temperature *difference* — converting a delta uses the ratio only, not
    /// the offset. Getting this wrong turns "+10 °C" into "+50 °F".
    static func temperatureDelta(_ celsius: Double, fahrenheit: Bool) -> String {
        let v = fahrenheit ? celsius * 9 / 5 : celsius
        return String(format: "%+.0f°\(fahrenheit ? "F" : "C")", v)
    }

    static func volume(_ ml: Double, imperial: Bool) -> String {
        if imperial {
            return String(format: "%.0f oz", ml / 29.5735)
        }
        return ml >= 1000
            ? String(format: "%.1f L", ml / 1000)
            : String(format: "%.0f ml", ml)
    }

    static func minutesAgo(_ interval: TimeInterval) -> String {
        let m = Int(interval / 60)
        if m < 1 { return "measured just now" }
        if m == 1 { return "measured 1 minute ago" }
        if m < 90 { return "measured \(m) minutes ago" }
        let h = m / 60
        return h == 1 ? "measured 1 hour ago" : "measured \(h) hours ago"
    }
}

// MARK: - Haptics

enum Haptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    /// VoiceOver users get the phase change spoken, not only felt.
    /// `AccessibilityNotification.Announcement` is iOS 17.
    static func announce(_ message: String) {
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
