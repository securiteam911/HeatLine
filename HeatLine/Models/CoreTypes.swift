//
//  CoreTypes.swift
//  Heat Line
//
//  The three things the user turns, the profile state that selects which half
//  of the published table is read, and the honesty markers that travel with
//  every number this app shows.
//

import Foundation

// MARK: - The three turned inputs

/// Metabolic work rate class.
///
/// The UI never shows watts. Each class is described by activity, because a
/// worker knows what shovelling feels like and does not know what 415 W feels
/// like. The wattages stay in the model, where they belong.
enum WorkloadClass: String, Codable, CaseIterable, Identifiable {
    case light, moderate, heavy, veryHeavy

    var id: String { rawValue }

    /// Approximate metabolic rate, W. Model-internal — never rendered.
    var watts: Double {
        switch self {
        case .light: return 180
        case .moderate: return 300
        case .heavy: return 415
        case .veryHeavy: return 520
        }
    }

    var name: String {
        switch self {
        case .light: return "Light"
        case .moderate: return "Moderate"
        case .heavy: return "Heavy"
        case .veryHeavy: return "Very heavy"
        }
    }

    var activity: String {
        switch self {
        case .light: return "Walking, hand tools, light assembly"
        case .moderate: return "Steady carrying, shovelling loose material, framing"
        case .heavy: return "Sustained shovelling, carrying up a ladder, digging"
        case .veryHeavy: return "Axe work, sustained lifting at pace"
        }
    }
}

/// Clothing ensemble. This is a dial and not a buried setting because a sealed
/// suit moves the answer by more than most weather does.
enum ClothingKind: String, Codable, CaseIterable, Identifiable {
    case work, coveralls, doubleWoven, vapourBarrier

    var id: String { rawValue }

    /// Degrees Celsius added to WBGT *before* the table lookup.
    var wbgtAdjustment: Double {
        switch self {
        case .work: return 0
        case .coveralls: return 2
        case .doubleWoven: return 4
        case .vapourBarrier: return 10
        }
    }

    var name: String {
        switch self {
        case .work: return "Work clothes"
        case .coveralls: return "Coveralls"
        case .doubleWoven: return "Double layer"
        case .vapourBarrier: return "Vapour barrier"
        }
    }

    var detail: String {
        switch self {
        case .work: return "Shirt and trousers"
        case .coveralls: return "Single-layer overalls"
        case .doubleWoven: return "Coveralls over work clothes"
        case .vapourBarrier: return "Sealed or coated suit"
        }
    }
}

/// Sun or shade. This selects *which WBGT equation runs*, not a fudge factor.
enum SunExposure: String, Codable, CaseIterable, Identifiable {
    case sun, shade

    var id: String { rawValue }

    var name: String {
        switch self {
        case .sun: return "In the sun"
        case .shade: return "In the shade"
        }
    }
}

/// The three turned inputs together.
struct DialState: Codable, Equatable {
    var workload: WorkloadClass = .moderate
    var clothing: ClothingKind = .work
    var exposure: SunExposure = .sun
}

// MARK: - Profile

/// Unacclimatised is the default for every new user, and the app says why.
enum AcclimatisationState: String, Codable, CaseIterable {
    case unacclimatised, acclimatised

    var name: String {
        switch self {
        case .unacclimatised: return "Unacclimatised"
        case .acclimatised: return "Acclimatised"
        }
    }

    var explanation: String {
        switch self {
        case .unacclimatised:
            return "You need more rest than someone who has been working in this heat all month."
        case .acclimatised:
            return "Built from 7–14 days of progressive exposure, and largely lost after about a week away."
        }
    }
}

enum TemperatureUnit: String, Codable, CaseIterable {
    case celsius, fahrenheit
    var isFahrenheit: Bool { self == .fahrenheit }
    var name: String { self == .celsius ? "°C" : "°F" }
}

enum VolumeUnit: String, Codable, CaseIterable {
    case millilitres, ounces
    var isImperial: Bool { self == .ounces }
    var name: String { self == .millilitres ? "ml" : "oz" }
}

enum ThemePreference: String, Codable, CaseIterable {
    case system, light, dark
    var name: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

// MARK: - Honesty markers

/// Why a result is an estimate rather than a measurement. These travel with the
/// reading all the way into the shift log — a shade estimate is never silently
/// mixed with a measured reading.
enum EstimateReason: String, Codable, CaseIterable {
    /// Manual entry, or no location: no coordinates, so no sun load.
    case noSunLoad
    /// Temperature or humidity outside the band the Stull approximation was
    /// validated for, so an input was clamped.
    case clampedInputs

    var caption: String {
        switch self {
        case .noSunLoad:
            return "Shade estimate — no sun load included."
        case .clampedInputs:
            return "Outside the range these formulas were validated for — treat as an estimate."
        }
    }
}

/// How old a reading is, and what the app is allowed to claim because of it.
///
/// This ladder is the safety-critical part of the whole app. The dangerous
/// state in this category is not "offline" — it is "confidently wrong".
enum Staleness: Equatable {
    case fresh          // 0–30 min
    case ageing         // 30–90 min: the number stands, the marker turns clay
    case stale(minutes: Int)   // >90 min: the ratio is struck through

    static func of(_ age: TimeInterval) -> Staleness {
        let minutes = Int(age / 60)
        if minutes < 30 { return .fresh }
        if minutes < 90 { return .ageing }
        return .stale(minutes: minutes)
    }

    var isStale: Bool { if case .stale = self { return true }; return false }

    /// The arc dims to 40% past 90 minutes, 85% for an estimate.
    var arcOpacity: Double { isStale ? 0.40 : 1.0 }
}

/// Where a reading came from.
enum ReadingSource: String, Codable {
    case network        // measured conditions for the device's coordinates
    case manual         // the user typed temperature and humidity

    var isManual: Bool { self == .manual }
}
