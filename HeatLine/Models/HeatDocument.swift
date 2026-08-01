//
//  HeatDocument.swift
//  Heat Line
//
//  The persisted root. Every property decodes through `decodeIfPresent(…) ??`
//  a default — a non-optional property without one is what breaks a user's file
//  on the next update, and this file holds their acclimatisation record.
//

import Foundation

struct Profile: Codable, Equatable {
    var acclimatisation: AcclimatisationState = .unacclimatised
    var defaultWorkload: WorkloadClass = .moderate
    var defaultClothing: ClothingKind = .work
    var defaultExposure: SunExposure = .sun
    /// Set by onboarding page 4, which teaches the 7–14 day rule. Acclimatised
    /// is not selectable before this is true.
    var hasSeenAcclimatisationRule: Bool = false
    /// When the app last offered to revert to unacclimatised, so it asks once
    /// per gap rather than on every launch.
    var lastRevertPromptAt: Date?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        acclimatisation = try c.decodeIfPresent(AcclimatisationState.self,
                                                forKey: .acclimatisation) ?? .unacclimatised
        defaultWorkload = try c.decodeIfPresent(WorkloadClass.self,
                                                forKey: .defaultWorkload) ?? .moderate
        defaultClothing = try c.decodeIfPresent(ClothingKind.self,
                                                forKey: .defaultClothing) ?? .work
        defaultExposure = try c.decodeIfPresent(SunExposure.self,
                                                forKey: .defaultExposure) ?? .sun
        hasSeenAcclimatisationRule = try c.decodeIfPresent(
            Bool.self, forKey: .hasSeenAcclimatisationRule) ?? false
        lastRevertPromptAt = try c.decodeIfPresent(Date.self, forKey: .lastRevertPromptAt)
    }
}

struct Settings: Codable, Equatable {
    var temperatureUnit: TemperatureUnit = .celsius
    var volumeUnit: VolumeUnit = .millilitres
    var theme: ThemePreference = .system

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temperatureUnit = try c.decodeIfPresent(TemperatureUnit.self,
                                                forKey: .temperatureUnit) ?? .celsius
        volumeUnit = try c.decodeIfPresent(VolumeUnit.self, forKey: .volumeUnit) ?? .millilitres
        theme = try c.decodeIfPresent(ThemePreference.self, forKey: .theme) ?? .system
    }
}

struct HeatDocument: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int = HeatDocument.currentSchemaVersion
    var profile = Profile()
    var settings = Settings()
    var shifts: [Shift] = []
    var dialState = DialState()
    /// The most recent reading, retained however old — an old reading with an
    /// honest age is more useful than nothing.
    var lastReading: Reading?
    /// Manually entered conditions, kept so the manual path is never a
    /// second-class citizen the user has to retype.
    var manualConditions: Conditions?
    var lastKnownCoordinate: Coordinate?
    var lastKnownPlaceName: String?
    var hasOnboarded: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile) ?? Profile()
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        shifts = try c.decodeIfPresent([Shift].self, forKey: .shifts) ?? []
        dialState = try c.decodeIfPresent(DialState.self, forKey: .dialState) ?? DialState()
        lastReading = try c.decodeIfPresent(Reading.self, forKey: .lastReading)
        manualConditions = try c.decodeIfPresent(Conditions.self, forKey: .manualConditions)
        lastKnownCoordinate = try c.decodeIfPresent(Coordinate.self,
                                                    forKey: .lastKnownCoordinate)
        lastKnownPlaceName = try c.decodeIfPresent(String.self, forKey: .lastKnownPlaceName)
        hasOnboarded = try c.decodeIfPresent(Bool.self, forKey: .hasOnboarded) ?? false
    }

    /// Dates with logged exposure, which is what acclimatisation is computed
    /// from. Derived rather than stored, so deleting a shift cannot leave a
    /// stale day behind.
    var exposureDays: [Date] { shifts.map(\.startedAt) }

    var lastExposure: Date? { shifts.map(\.startedAt).max() }

    func fluidLoggedToday(_ now: Date = Date()) -> Double {
        let cal = Calendar.current
        return shifts
            .filter { cal.isDate($0.startedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.fluidLoggedMl }
    }
}
