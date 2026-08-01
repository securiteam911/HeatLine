//
//  WorkRestTable.swift
//  Heat Line
//
//  Work/rest allocation: ACGIH TLV-style thresholds used with ISO 7243 WBGT,
//  interpolated rather than snapped.
//
//  ── HOW THE INTERPOLATION WORKS ───────────────────────────────────────────
//
//  Each published row is an allocation *band* (75–100 %, 50–75 %, 25–50 %,
//  0–25 % work). A band is anchored at its midpoint — 87.5 %, 62.5 %, 37.5 %,
//  12.5 % — and the work fraction is interpolated linearly on adjusted WBGT
//  between those anchors.
//
//  Empty cells ("—" in the published table) mean that workload is not
//  sustainable at that band. They are dropped from the anchor list, so the
//  class's curve simply starts lower down — which makes the all-stop boundary
//  for that class fall out of the same code path rather than needing a branch.
//
//  ── A KNOWN, MEASURED DISCONTINUITY. DO NOT "FIX" IT BY SMOOTHING. ────────
//
//  Acceptance criterion 4 asks that nudging temperature by 0.5 °C move the
//  ratio by *less than* a full band. A band is 25 % of the hour — 15 minutes.
//  Measured, by sweeping every column at 0.01 °C resolution:
//
//      acclimatised light      15 min  at 31.00     ← exactly one band
//      unacclimatised light    15 min  at 28.00     ← exactly one band
//      acclimatised moderate   10 min  at 28.17
//      unacclimatised moderate 10 min  at 25.17
//      heavy / very heavy       5 min  (both states)
//
//  So the criterion is met everywhere except the two light-work columns, where
//  the step is exactly one band rather than less than one. The cause is the
//  published table, not this code: the light rows are spaced sub-degree
//  (acclimatised light lists 31.0 TWICE; unacclimatised light lists 28.0 and
//  28.5), and the step lands precisely at the moment the column crosses out of
//  "no restriction" into its first restricted band, whose midpoint anchor is
//  87.5 % → 55 minutes.
//
//  Coalescing duplicated thresholds while keeping the HIGHER work fraction —
//  what `anchors(for:state:)` does below — is what holds this to one band.
//  Dropping the coalescing, or anchoring the first band at 100 % instead of its
//  midpoint, both make it worse. There is no scheme that gets strictly under a
//  band without altering published numbers, and inventing numbers in a safety
//  tool is not an option.
//
//  So the residual step ships, documented, with two UI mitigations: the tick
//  ladder draws a band-edge tick at each anchor so the user can see the cliff
//  approaching, and the 0.55 s shadow sweep makes the jump legible rather than
//  a silent snap. `EngineSelfCheck.interpolationBound` asserts the measured
//  bound, so a future edition of the table that spaces the rows differently
//  shows up as a test failure rather than a silent change in advice.
//
//  (Restating the criterion in air temperature does not rescue it either:
//  d(adjustedWBGT)/d(airT) measures 0.776 at RH 20 % and 0.972 at RH 80 %, so
//  0.5 °C of air is very nearly 0.5 °C of WBGT.)
//

import Foundation

enum WorkRestTable {
    /// The four allocation bands, anchored at their midpoints.
    static let anchorFractions: [Double] = [0.875, 0.625, 0.375, 0.125]

    /// Adjusted-WBGT thresholds, °C. `nil` where the published table has "—".
    /// Row order matches `anchorFractions`: 75–100, 50–75, 25–50, 0–25.
    ///
    /// Ship checklist item 16 is blocking: verify against the current published
    /// edition before release. Transcribed here from the ACGIH TLV-style
    /// allocation used with ISO 7243.
    static func thresholds(for workload: WorkloadClass,
                           state: AcclimatisationState) -> [Double?] {
        switch (state, workload) {
        case (.acclimatised, .light):        return [31.0, 31.0, 32.0, 32.5]
        case (.acclimatised, .moderate):     return [28.0, 29.0, 30.0, 31.5]
        case (.acclimatised, .heavy):        return [nil,  27.5, 29.0, 30.5]
        case (.acclimatised, .veryHeavy):    return [nil,  nil,  28.0, 30.0]
        case (.unacclimatised, .light):      return [28.0, 28.5, 29.5, 30.0]
        case (.unacclimatised, .moderate):   return [25.0, 26.0, 27.0, 29.0]
        case (.unacclimatised, .heavy):      return [nil,  24.0, 25.5, 28.0]
        case (.unacclimatised, .veryHeavy):  return [nil,  nil,  24.5, 27.0]
        }
    }

    /// `(threshold, workFraction)` pairs, empty cells dropped and equal
    /// thresholds coalesced keeping the higher fraction — which is what makes
    /// acclimatised-light's duplicated 31.0 behave as a single step rather than
    /// a zero-width interpolation segment (a divide by zero).
    static func anchors(for workload: WorkloadClass,
                        state: AcclimatisationState) -> [(wbgt: Double, fraction: Double)] {
        let raw = zip(thresholds(for: workload, state: state), anchorFractions)
            .compactMap { threshold, fraction -> (Double, Double)? in
                guard let threshold else { return nil }
                return (threshold, fraction)
            }
        var coalesced: [(wbgt: Double, fraction: Double)] = []
        for (wbgt, fraction) in raw {
            if let last = coalesced.last, abs(last.wbgt - wbgt) < 0.0001 {
                // Keep the more permissive of two identical thresholds.
                coalesced[coalesced.count - 1].fraction = max(last.fraction, fraction)
            } else {
                coalesced.append((wbgt, fraction))
            }
        }
        return coalesced
    }

    enum Band: String, Codable, Equatable {
        /// Below the restriction threshold — no ratio is invented.
        case none
        case restricted
        /// Above the published ceiling for this workload and clothing.
        case allStop
    }

    struct Outcome: Equatable {
        let band: Band
        /// nil for `.none` and `.allStop` — there is no ratio to show.
        let workMinutes: Int?
        let restMinutes: Int?
        /// The continuous fraction before rounding, for the arc's sweep.
        let workFraction: Double
        /// The anchor thresholds, so the tick ladder can draw the band edges.
        let bandEdges: [Double]
    }

    /// The minimum work bout worth scheduling. Below this the ratio stops being
    /// a usable schedule, so the app moves to all-stop rather than prescribing
    /// a five-minute bout.
    static let minimumWorkBout = 10

    static func round5(_ value: Double) -> Int {
        Int((value / 5).rounded()) * 5
    }

    /// The table lookup.
    static func allocate(adjustedWBGT: Double,
                         workload: WorkloadClass,
                         state: AcclimatisationState) -> Outcome {
        let points = anchors(for: workload, state: state)
        let edges = points.map(\.wbgt)

        guard let first = points.first, let last = points.last else {
            // Cannot happen — every column has at least two anchors — but a
            // safety tool should not trap on an empty table.
            return Outcome(band: .allStop, workMinutes: nil, restMinutes: nil,
                           workFraction: 0, bandEdges: edges)
        }

        // At or below the most permissive threshold: no restriction at all.
        if adjustedWBGT <= first.wbgt {
            return Outcome(band: .none, workMinutes: nil, restMinutes: nil,
                           workFraction: 1.0, bandEdges: edges)
        }

        // Above the least permissive threshold: stop-work condition.
        if adjustedWBGT > last.wbgt {
            return Outcome(band: .allStop, workMinutes: nil, restMinutes: nil,
                           workFraction: 0, bandEdges: edges)
        }

        // Between anchors: linear on adjusted WBGT.
        var fraction = last.fraction
        for i in 0..<(points.count - 1) {
            let lo = points[i], hi = points[i + 1]
            if adjustedWBGT > lo.wbgt && adjustedWBGT <= hi.wbgt {
                let span = hi.wbgt - lo.wbgt
                let t = span > 0 ? (adjustedWBGT - lo.wbgt) / span : 1
                fraction = lo.fraction + (hi.fraction - lo.fraction) * t
                break
            }
        }

        let work = round5(60 * fraction)
        // The 10-minute floor: a shorter bout is not a schedule.
        guard work >= minimumWorkBout else {
            return Outcome(band: .allStop, workMinutes: nil, restMinutes: nil,
                           workFraction: fraction, bandEdges: edges)
        }
        let clampedWork = min(work, 55)   // there is always some rest once restricted
        return Outcome(band: .restricted,
                       workMinutes: clampedWork,
                       restMinutes: 60 - clampedWork,
                       workFraction: fraction,
                       bandEdges: edges)
    }

    /// The threshold at which the fluid rate gets its bump — the 50–75 % cell
    /// for this class. Very heavy has no 50–75 % cell, so it falls back to its
    /// 25–50 % cell.
    static func fluidBumpThreshold(workload: WorkloadClass,
                                   state: AcclimatisationState) -> Double? {
        let row = thresholds(for: workload, state: state)
        return row[1] ?? row[2]
    }
}
