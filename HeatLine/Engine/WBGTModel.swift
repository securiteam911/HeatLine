//
//  WBGTModel.swift
//  Heat Line
//
//  Step 4 of 4: wet-bulb globe temperature, ISO 7243 weighting, plus the
//  clothing adjustment that is added before the table is read.
//
//      outdoors with solar load:  WBGT = 0.7·Tw + 0.2·Tg + 0.1·T
//      shade or night (S = 0):    WBGT = 0.7·Tw + 0.3·T
//
//  The exposure ring switches between these two *equations*. Choosing shade is
//  not a fudge factor applied to one number — it selects the other formula, and
//  the two do not differ by a constant.
//

import Foundation

enum WBGTModel {
    struct Output: Equatable {
        /// Natural wet-bulb, °C.
        let tw: Double
        /// Black-globe, °C. Equal to air temperature when there is no sun load.
        let tg: Double
        /// Solar irradiance actually used, W/m².
        let irradiance: Double
        /// Wind used by the globe model, m/s, after height correction/clamping.
        let effectiveWind: Double
        /// WBGT before the clothing adjustment, °C.
        let wbgt: Double
        /// WBGT + clothing adjustment — this is what the table is read with.
        let adjustedWBGT: Double
        /// Which equation ran.
        let usedSolarEquation: Bool
        let estimateReasons: Set<EstimateReason>
        let windClamped: Bool

        var isEstimate: Bool { !estimateReasons.isEmpty }
    }

    /// The whole chain, in one call.
    ///
    /// - Parameters:
    ///   - conditions: measured or manually entered conditions
    ///   - dial: the three turned inputs
    ///   - coordinate: nil when there is no location — the solar term drops out
    ///     entirely and the shade equation is used, which the caller labels as a
    ///     shade estimate everywhere it appears.
    static func evaluate(conditions: Conditions,
                         dial: DialState,
                         coordinate: Coordinate?) -> Output {
        let wet = WetBulb.natural(t: conditions.temperatureC, rh: conditions.humidityPercent)

        var reasons = Set<EstimateReason>()
        if wet.clamped { reasons.insert(.clampedInputs) }

        // Solar load. Absent coordinates, or standing in shade, S is zero — and
        // at night sin β ≤ 0 gives the same result with no special case.
        var irradiance = 0.0
        if let coordinate, dial.exposure == .sun {
            let sun = SolarModel.sun(at: conditions.observedAt,
                                     latitude: coordinate.latitude,
                                     longitude: coordinate.longitude,
                                     cloudCoverPercent: conditions.cloudCoverPercent ?? 0)
            irradiance = sun.irradiance
        }
        if coordinate == nil { reasons.insert(.noSunLoad) }

        let globe = GlobeModel.globe(t: conditions.temperatureC,
                                     s: irradiance,
                                     windAt10m: conditions.windSpeedMS)

        // The equation switch. S == 0 covers night, shade and no-location
        // alike, so there is exactly one condition here rather than three.
        let usesSolar = irradiance > 0
        let wbgt = usesSolar
            ? 0.7 * wet.tw + 0.2 * globe.tg + 0.1 * conditions.temperatureC
            : 0.7 * wet.tw + 0.3 * conditions.temperatureC

        return Output(tw: wet.tw,
                      tg: usesSolar ? globe.tg : conditions.temperatureC,
                      irradiance: irradiance,
                      effectiveWind: globe.effectiveWind,
                      wbgt: wbgt,
                      adjustedWBGT: wbgt + dial.clothing.wbgtAdjustment,
                      usedSolarEquation: usesSolar,
                      estimateReasons: reasons,
                      windClamped: globe.windClamped && usesSolar)
    }
}

/// A place. Kept minimal so nothing in the engine depends on CoreLocation.
struct Coordinate: Codable, Equatable {
    let latitude: Double
    let longitude: Double

    /// Cache key at roughly 1 km resolution — fine enough that a walk across a
    /// site does not refetch, coarse enough not to store a movement trail.
    var cacheKey: String {
        String(format: "%.2f_%.2f", latitude, longitude)
    }
}
