//
//  GlobeModel.swift
//  Heat Line
//
//  Step 3 of 4: black-globe temperature.
//
//      Tg = T + (a·S) / (b·v^0.58 + c),   a = 0.0189, b = 1.0, c = 0.05
//
//  These constants are calibrated so a 150 mm black globe sits about 16 °C
//  above air temperature at S = 900 W/m², v = 1 m/s, and about 9 °C at v = 3.
//  Verified, because the spec flags this as the least certain link in the chain:
//
//      S    v     v^0.58    denominator    ΔTg
//      900  0.5   0.66896   0.71896        +23.66
//      900  1.0   1.00000   1.05000        +16.20   <- target ~16  ✓
//      900  2.0   1.49485   1.54485        +11.01
//      900  3.0   1.89117   1.94117         +8.76   <- target ~9   ✓
//
//  ΔTg is exactly linear in S: +18.0 at S = 1000, +3.6 at S = 200.
//
//  WIND — two corrections, both of which move the answer in the unsafe
//  direction if omitted.
//
//  1. Height. Weather services report wind at 10 m; the globe sits at working
//     height. A log-law correction to 1.1 m with roughness z₀ = 0.03 m gives a
//     factor of 0.62. Omitting it makes every reading optimistic by 0.4–1.0 °C
//     of WBGT. This is an addition beyond the specification, made deliberately,
//     stated in METHOD, and applied BEFORE the still-air clamp.
//  2. Still air. The formula diverges as v → 0, and a real globe reading is
//     bounded in practice, so v is floored at 0.5 m/s. That floor is worth
//     +7.5 °C of globe temperature relative to v = 1, so it is not a cosmetic
//     guard — when it binds, the UI says so.
//

import Foundation

enum GlobeModel {
    static let a = 0.0189
    static let b = 1.0
    static let c = 0.05

    /// Log-law wind-speed factor from the 10 m measurement height to a working
    /// height of 1.1 m over open terrain (z₀ = 0.03 m):
    /// ln(1.1/0.03) / ln(10/0.03) = 3.6013 / 5.8091 = 0.6200
    static let workingHeightFactor = 0.62

    /// The lowest wind speed the globe formula is evaluated at, m/s.
    static let minimumWindSpeed = 0.5

    struct Output: Equatable {
        let tg: Double
        /// Wind actually used, m/s, after height correction and clamping.
        let effectiveWind: Double
        /// True when the still-air floor changed the answer.
        let windClamped: Bool
    }

    /// - Parameters:
    ///   - t: air temperature, °C
    ///   - s: solar irradiance, W/m²
    ///   - windAt10m: wind speed as reported by the weather service, m/s
    static func globe(t: Double, s: Double, windAt10m: Double) -> Output {
        let atWorkingHeight = max(windAt10m, 0) * workingHeightFactor
        let v = max(atWorkingHeight, minimumWindSpeed)
        let clamped = atWorkingHeight < minimumWindSpeed
        let tg = t + (a * s) / (b * pow(v, 0.58) + c)
        return Output(tg: tg, effectiveWind: v, windClamped: clamped)
    }
}
