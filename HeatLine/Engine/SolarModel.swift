//
//  SolarModel.swift
//  Heat Line
//
//  Step 2 of 4: solar load, derived.
//
//  No consumer weather API exposes shortwave radiation reliably, so S is
//  modelled from cloud cover, solar elevation and day-of-year rather than
//  measured. That trade is stated in the app's METHOD section, not hidden here.
//
//  TIME — the bug this file exists to avoid.
//
//  Solar position needs *true solar time* at the location, not the device's
//  timezone offset. Writing it out, the offset cancels exactly:
//
//      LST = LT + TC/60,  TC = 4(lon − LSTM) + EoT,  LSTM = 15·ΔT,  LT = UTC + ΔT
//      ⟹  LST = UTC + ΔT + [4·lon − 60·ΔT + EoT]/60 = UTC + lon/15 + EoT/60
//
//  So solar time is computed from UTC seconds and longitude alone. There is no
//  TimeZone lookup and no DST branch in this file, and the app stays correct on
//  a phone whose clock is set to the wrong zone.
//
//  Night needs no special case: below the horizon sin β ≤ 0, so S = 0 falls
//  straight out of the model and the shade equation takes over downstream.
//

import Foundation

enum SolarModel {
    struct Sun: Equatable {
        /// Sine of the solar elevation angle. ≤ 0 means the sun is down.
        let sinBeta: Double
        /// Solar elevation, degrees. Negative at night.
        let elevationDegrees: Double
        /// Clear-sky global horizontal irradiance, W/m² (Haurwitz).
        let clearSkyGHI: Double
        /// Irradiance after cloud attenuation, W/m² (Kasten–Czeplak).
        let irradiance: Double
        /// True solar time, hours 0…24.
        let trueSolarTime: Double
        /// Equation of time, minutes.
        let equationOfTime: Double

        var isNight: Bool { sinBeta <= 0 }
    }

    /// Day of year in UTC. Declination moves ~0.4°/day, so the ±1-day
    /// ambiguity at the date line is immaterial and UTC keeps this consistent
    /// with the solar-time calculation above.
    static func dayOfYear(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.ordinality(of: .day, in: .year, for: date) ?? 1
    }

    /// Solar declination, degrees. Paired with the (n − 81) form of the
    /// equation of time below — the two must use the same convention.
    static func declination(dayOfYear n: Int) -> Double {
        23.44 * sin((360.0 / 365.0) * Double(n - 81) * .pi / 180)
    }

    /// Equation of time, minutes. Checked against the known extrema:
    /// −14.57 min at n = 46, +16.22 min at n = 309, ≈0 at n = 105 and n = 166.
    static func equationOfTime(dayOfYear n: Int) -> Double {
        let b = 2 * Double.pi * Double(n - 81) / 364.0
        return 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
    }

    /// The full solar chain for a moment and a place.
    static func sun(at date: Date, latitude: Double, longitude: Double,
                    cloudCoverPercent: Double) -> Sun {
        let n = dayOfYear(date)
        let decl = declination(dayOfYear: n)
        let eot = equationOfTime(dayOfYear: n)

        // Hours since UTC midnight, as a fraction.
        let utcSeconds = date.timeIntervalSince1970
        let utcHours = (utcSeconds / 3600).truncatingRemainder(dividingBy: 24)
        // The timezone offset cancels — see the header.
        var solarTime = utcHours + longitude / 15.0 + eot / 60.0
        solarTime = solarTime.truncatingRemainder(dividingBy: 24)
        if solarTime < 0 { solarTime += 24 }

        let hourAngle = 15.0 * (solarTime - 12.0)

        let latRad = latitude * .pi / 180
        let decRad = decl * .pi / 180
        let haRad = hourAngle * .pi / 180
        let sinBeta = sin(latRad) * sin(decRad) + cos(latRad) * cos(decRad) * cos(haRad)

        guard sinBeta > 0 else {
            return Sun(sinBeta: sinBeta,
                       elevationDegrees: asin(min(max(sinBeta, -1), 1)) * 180 / .pi,
                       clearSkyGHI: 0, irradiance: 0,
                       trueSolarTime: solarTime, equationOfTime: eot)
        }

        // Haurwitz clear-sky model.
        let ghi = 1098.0 * sinBeta * exp(-0.059 / sinBeta)
        // Kasten–Czeplak cloud attenuation.
        let c = min(max(cloudCoverPercent, 0), 100) / 100.0
        let s = ghi * (1 - 0.75 * pow(c, 3.4))

        return Sun(sinBeta: sinBeta,
                   elevationDegrees: asin(min(sinBeta, 1)) * 180 / .pi,
                   clearSkyGHI: ghi,
                   irradiance: max(s, 0),
                   trueSolarTime: solarTime,
                   equationOfTime: eot)
    }
}
