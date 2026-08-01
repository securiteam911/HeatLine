//
//  WetBulb.swift
//  Heat Line
//
//  Step 1 of 4: natural wet-bulb temperature, Stull (2011).
//
//  UNITS — read before touching this function.
//
//  The atan terms are in RADIANS. Swift's `atan(_:)` already returns radians,
//  so the naive transcription is the correct one and no conversion belongs
//  anywhere in here. "Convert to degrees" is the classic wrong fix; it is wrong
//  by two orders of magnitude and it is easy to prove:
//
//      T = 20, RH = 50   radians -> 13.699   degrees -> 1048.7   published ~13.7
//      T = 25, RH = 50   radians -> 17.998   degrees -> 1295.0   published ~18.0
//      T = 30, RH = 100  radians -> 30.081   degrees -> 1987.3   identity: 30.0
//
//  The last row is the physical check that settles it: as RH approaches 100 %,
//  wet-bulb must approach dry-bulb. Only the radians reading does that.
//

import Foundation

enum WetBulb {
    /// The band Stull's regression was fitted over.
    static let validTemperature: ClosedRange<Double> = 5...50
    static let validHumidity: ClosedRange<Double> = 5...99

    struct Output: Equatable {
        let tw: Double
        /// True when an input had to be clamped into the validity band, which
        /// means the result is an estimate and the UI must say so.
        let clamped: Bool
    }

    /// Natural wet-bulb temperature, °C.
    /// - Parameters:
    ///   - t: dry-bulb air temperature, °C
    ///   - rh: relative humidity, %
    static func natural(t: Double, rh: Double) -> Output {
        let ct = min(max(t, validTemperature.lowerBound), validTemperature.upperBound)
        let crh = min(max(rh, validHumidity.lowerBound), validHumidity.upperBound)
        let clamped = (ct != t) || (crh != rh)

        let tw = ct * atan(0.151977 * (crh + 8.313659).squareRoot())
            + atan(ct + crh)
            - atan(crh - 1.676331)
            + 0.00391838 * pow(crh, 1.5) * atan(0.023101 * crh)
            - 4.686035

        return Output(tw: tw, clamped: clamped)
    }
}
