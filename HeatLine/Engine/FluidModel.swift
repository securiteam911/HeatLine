//
//  FluidModel.swift
//  Heat Line
//
//  Fluid rate, with ceilings that are part of the model rather than a caption.
//
//  An app that only ever says "drink more" is unsafe: over-drinking in heat
//  carries its own risk (hyponatraemia). So there are two hard ceilings —
//  1500 ml in any one hour and 12 litres in a day — and the app states them
//  when they are approached rather than silently clamping.
//
//  Two facts worth knowing before changing anything here:
//
//  * The hourly ceiling never binds on a *prescription*. The maximum this model
//    prescribes is 1000 + 250 = 1250 ml/h. The 1500 ml ceiling therefore
//    constrains what the user LOGS, which is the case that actually matters.
//  * The daily ceiling does bind: 12000 / 1250 = 9.6 hours. On the 14-hour
//    session horizon a heavy shift will reach it, so the rate is reduced for
//    the remainder of the day and the UI says why.
//

import Foundation

enum FluidModel {
    static let hourlyCeilingMl: Double = 1500
    static let dailyCeilingMl: Double = 12000
    /// Drinks per hour — a mouthful every 15 minutes.
    static let ticksPerHour = 4

    struct Plan: Equatable {
        /// What to drink this hour, ml, after every ceiling is applied.
        let ratePerHourMl: Double
        /// What the table alone asked for, before the daily ceiling.
        let uncappedRatePerHourMl: Double
        /// One mark per planned drink in the hour.
        let millilitresPerTick: Double
        /// True when the daily ceiling reduced the rate.
        let dailyCeilingApplied: Bool
        /// True when the user is within 1.5 L of the daily ceiling.
        let approachingDailyCeiling: Bool
        /// Practical phrasing — a rate nobody can act on is not advice.
        let practicalForm: String
    }

    /// - Parameters:
    ///   - loggedTodayMl: what the user has already logged today, used only for
    ///     the daily ceiling.
    static func plan(workload: WorkloadClass,
                     adjustedWBGT: Double,
                     state: AcclimatisationState,
                     loggedTodayMl: Double) -> Plan {
        let base: Double
        switch workload {
        case .light: base = 500
        case .moderate: base = 750
        case .heavy, .veryHeavy: base = 1000
        }

        var rate = base
        if let bump = WorkRestTable.fluidBumpThreshold(workload: workload, state: state),
           adjustedWBGT > bump {
            rate += 250
        }
        let uncapped = min(rate, hourlyCeilingMl)

        let remainingToday = max(0, dailyCeilingMl - loggedTodayMl)
        let capped = min(uncapped, remainingToday)
        let dailyApplied = capped < uncapped

        let perTick = capped / Double(ticksPerHour)
        return Plan(ratePerHourMl: capped,
                    uncappedRatePerHourMl: uncapped,
                    millilitresPerTick: perTick,
                    dailyCeilingApplied: dailyApplied,
                    approachingDailyCeiling: remainingToday <= 1500,
                    practicalForm: practical(perTick: perTick))
    }

    private static func practical(perTick: Double) -> String {
        switch perTick {
        case ..<1:      return "You have reached the daily ceiling. Stop drinking to a schedule."
        case ..<150:    return "A few mouthfuls every 15 minutes"
        case ..<250:    return "A large mouthful every 15 minutes"
        case ..<350:    return "About a cup every 15 minutes"
        default:        return "A large cup every 15 minutes"
        }
    }
}
