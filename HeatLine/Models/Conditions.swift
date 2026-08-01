//
//  Conditions.swift
//  Heat Line
//
//  What the models are fed. Derived values are stored alongside the raw inputs
//  on a Reading so a shift can be re-read later without recomputing against
//  code that has since changed.
//

import Foundation

/// A moment's weather, measured or typed.
struct Conditions: Codable, Equatable {
    var temperatureC: Double
    var humidityPercent: Double
    var windSpeedMS: Double
    /// Absent for manual entry — the solar term drops out anyway in that case.
    var cloudCoverPercent: Double?
    var observedAt: Date
    var source: ReadingSource

    var age: TimeInterval { max(0, Date().timeIntervalSince(observedAt)) }
    func age(at now: Date) -> TimeInterval { max(0, now.timeIntervalSince(observedAt)) }
}

/// A stored reading: the inputs plus everything derived from them.
struct Reading: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var conditions: Conditions
    var coordinate: Coordinate?
    var placeName: String?

    // Derived, frozen at the time of the reading.
    var tw: Double
    var irradiance: Double
    var tg: Double
    var wbgt: Double
    var adjustedWBGT: Double
    var estimateReasons: [EstimateReason]

    var isEstimate: Bool { !estimateReasons.isEmpty }
    var observedAt: Date { conditions.observedAt }

    init(conditions: Conditions,
         coordinate: Coordinate?,
         placeName: String?,
         output: WBGTModel.Output) {
        self.conditions = conditions
        self.coordinate = coordinate
        self.placeName = placeName
        self.tw = output.tw
        self.irradiance = output.irradiance
        self.tg = output.tg
        self.wbgt = output.wbgt
        self.adjustedWBGT = output.adjustedWBGT
        self.estimateReasons = Array(output.estimateReasons)
    }

    // Defaulted decode so an older file never fails to open (G3).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        conditions = try c.decode(Conditions.self, forKey: .conditions)
        coordinate = try c.decodeIfPresent(Coordinate.self, forKey: .coordinate)
        placeName = try c.decodeIfPresent(String.self, forKey: .placeName)
        tw = try c.decodeIfPresent(Double.self, forKey: .tw) ?? 0
        irradiance = try c.decodeIfPresent(Double.self, forKey: .irradiance) ?? 0
        tg = try c.decodeIfPresent(Double.self, forKey: .tg) ?? 0
        wbgt = try c.decodeIfPresent(Double.self, forKey: .wbgt) ?? 0
        adjustedWBGT = try c.decodeIfPresent(Double.self, forKey: .adjustedWBGT) ?? wbgt
        estimateReasons = try c.decodeIfPresent([EstimateReason].self,
                                                forKey: .estimateReasons) ?? []
    }
}

/// One hour of the day's forecast, used for the shift curve and to warn when
/// the ratio is about to tighten.
struct HourlyPoint: Codable, Equatable, Identifiable {
    var id: Date { time }
    let time: Date
    let temperatureC: Double
    let humidityPercent: Double
    let windSpeedMS: Double
    let cloudCoverPercent: Double
}

/// What the repository hands back: current conditions plus the rest of the day.
struct ConditionsBundle: Codable, Equatable {
    var current: Conditions
    var hourly: [HourlyPoint]
    var coordinate: Coordinate
    var placeName: String?
    var fetchedAt: Date
}
