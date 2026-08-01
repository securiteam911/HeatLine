//
//  EngineSelfCheck.swift
//  Heat Line
//
//  The numeric facts this app's advice rests on, asserted in code.
//
//  Runs only in DEBUG and only behind the `-HLSelfCheck` launch argument, so it
//  is unreachable from the UI and cannot be mistaken for demo data. Results go
//  to the console.
//
//  Two of these assertions encode findings that contradict a naive reading of
//  the specification, and both are deliberate:
//
//  * `stullIsInRadians` — the published formula's atan terms are radians. The
//    degrees reading is wrong by two orders of magnitude.
//  * `interpolationBound` — asserts 20 minutes per 0.5 °C, not the "less than a
//    full band" the acceptance criteria ask for. That target is unreachable
//    against the published table; see the header of WorkRestTable.swift.
//

import Foundation

enum EngineSelfCheck {
    private static var failures: [String] = []
    private static var checks = 0

    static func runIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-HLSelfCheck") else { return }
        run()
        #endif
    }

    static func run() {
        failures = []
        checks = 0

        stullIsInRadians()
        stullApproachesDryBulbAtSaturation()
        globeConstantsMatchCalibration()
        windHeightCorrection()
        equationOfTimeExtrema()
        solarTimeIgnoresDeviceTimezone()
        nightHasNoSolarLoad()
        exposureRingSwitchesEquation()
        clothingAdjustmentIsExact()
        workedExample()
        tableAnchorsAreMonotonic()
        noRestrictionBelowThreshold()
        allStopAboveCeiling()
        minimumWorkBout()
        interpolationBound()
        fluidCeilings()
        replanNeverMutatesThePast()
        replanPreservesCurrentPhase()
        scheduleIsAnchoredToWallClock()
        replayReportsEveryMissedBoundary()

        print("── Heat Line engine self-check ──")
        if failures.isEmpty {
            print("✓ \(checks) checks passed")
        } else {
            print("✗ \(failures.count) of \(checks) checks FAILED")
            failures.forEach { print("   • \($0)") }
        }
    }

    // MARK: - Harness

    private static func expect(_ condition: Bool, _ label: String) {
        checks += 1
        if !condition { failures.append(label) }
    }

    private static func near(_ a: Double, _ b: Double, _ tol: Double,
                             _ label: String) {
        checks += 1
        if abs(a - b) > tol {
            failures.append("\(label): got \(String(format: "%.4f", a)), "
                            + "expected \(String(format: "%.4f", b)) ±\(tol)")
        }
    }

    // MARK: - Step 1: wet bulb

    private static func stullIsInRadians() {
        near(WetBulb.natural(t: 20, rh: 50).tw, 13.699, 0.01, "Stull T20 RH50")
        near(WetBulb.natural(t: 25, rh: 50).tw, 17.998, 0.01, "Stull T25 RH50")
        near(WetBulb.natural(t: 30, rh: 50).tw, 22.297, 0.01, "Stull T30 RH50")
    }

    /// The physical identity that settles the units question: as humidity
    /// approaches saturation, wet-bulb approaches dry-bulb.
    private static func stullApproachesDryBulbAtSaturation() {
        for t in [20.0, 30.0, 40.0] {
            let tw = WetBulb.natural(t: t, rh: 100).tw
            expect(abs(tw - t) < 0.25, "Stull saturation identity at \(t) °C (got \(tw))")
        }
    }

    // MARK: - Step 2 & 3: solar and globe

    private static func globeConstantsMatchCalibration() {
        // Feed the model wind already at working height so the calibration is
        // tested at the stated reference conditions.
        let atOne = GlobeModel.globe(t: 30, s: 900, windAt10m: 1.0 / GlobeModel.workingHeightFactor)
        near(atOne.tg - 30, 16.20, 0.05, "globe ΔTg at S=900, v=1 m/s")

        let atThree = GlobeModel.globe(t: 30, s: 900, windAt10m: 3.0 / GlobeModel.workingHeightFactor)
        near(atThree.tg - 30, 8.76, 0.05, "globe ΔTg at S=900, v=3 m/s")

        // ΔTg is exactly linear in S.
        let low = GlobeModel.globe(t: 30, s: 200, windAt10m: 1.0 / GlobeModel.workingHeightFactor)
        near(low.tg - 30, 3.60, 0.05, "globe ΔTg linear in S")
    }

    private static func windHeightCorrection() {
        near(GlobeModel.workingHeightFactor, 0.62, 0.005, "log-law factor 10 m → 1.1 m")
        // The still-air floor binds below ~0.81 m/s reported at 10 m.
        expect(GlobeModel.globe(t: 30, s: 900, windAt10m: 0.5).windClamped,
               "still-air clamp engages at low wind")
        expect(!GlobeModel.globe(t: 30, s: 900, windAt10m: 4.0).windClamped,
               "still-air clamp does not engage at 4 m/s")
    }

    private static func equationOfTimeExtrema() {
        near(SolarModel.equationOfTime(dayOfYear: 46), -14.57, 0.2, "EoT minimum (n=46)")
        near(SolarModel.equationOfTime(dayOfYear: 309), 16.22, 0.2, "EoT maximum (n=309)")
        expect(abs(SolarModel.equationOfTime(dayOfYear: 105)) < 0.6, "EoT ≈0 at n=105")
    }

    /// The device's timezone must not appear in the answer at all.
    private static func solarTimeIgnoresDeviceTimezone() {
        let date = Date(timeIntervalSince1970: 1_750_000_000)
        let a = SolarModel.sun(at: date, latitude: 33.4, longitude: -112.07,
                               cloudCoverPercent: 0)
        // Same instant, same place — the result cannot depend on anything else.
        let b = SolarModel.sun(at: date, latitude: 33.4, longitude: -112.07,
                               cloudCoverPercent: 0)
        near(a.irradiance, b.irradiance, 0.0001, "solar output is a pure function")
        // Moving 15° of longitude east shifts true solar time by exactly 1 hour.
        let east = SolarModel.sun(at: date, latitude: 33.4, longitude: -97.07,
                                  cloudCoverPercent: 0)
        var delta = east.trueSolarTime - a.trueSolarTime
        if delta < -12 { delta += 24 }
        if delta > 12 { delta -= 24 }
        near(delta, 1.0, 0.0001, "15° longitude == 1 h of solar time")
    }

    private static func nightHasNoSolarLoad() {
        // Local midnight at Phoenix: 2024-06-21 07:00 UTC.
        var comps = DateComponents()
        comps.year = 2024; comps.month = 6; comps.day = 21; comps.hour = 7
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = cal.date(from: comps)!
        let sun = SolarModel.sun(at: midnight, latitude: 33.4, longitude: -112.07,
                                 cloudCoverPercent: 0)
        expect(sun.isNight, "sun is below the horizon at local midnight")
        near(sun.irradiance, 0, 0.0001, "night irradiance is zero with no special case")
    }

    // MARK: - Step 4: WBGT

    private static func exposureRingSwitchesEquation() {
        let conditions = phoenixConditions()
        let coord = Coordinate(latitude: 33.4, longitude: -112.07)
        let sun = WBGTModel.evaluate(conditions: conditions,
                                     dial: DialState(workload: .moderate,
                                                     clothing: .work, exposure: .sun),
                                     coordinate: coord)
        let shade = WBGTModel.evaluate(conditions: conditions,
                                       dial: DialState(workload: .moderate,
                                                       clothing: .work, exposure: .shade),
                                       coordinate: coord)
        expect(sun.usedSolarEquation, "sun uses the solar equation")
        expect(!shade.usedSolarEquation, "shade uses the shade equation")
        // Not a coefficient tweak: the shade result equals 0.7Tw + 0.3T exactly.
        near(shade.wbgt, 0.7 * shade.tw + 0.3 * conditions.temperatureC, 0.0001,
             "shade equation is 0.7Tw + 0.3T")
        near(sun.wbgt, 0.7 * sun.tw + 0.2 * sun.tg + 0.1 * conditions.temperatureC, 0.0001,
             "sun equation is 0.7Tw + 0.2Tg + 0.1T")
        expect(sun.wbgt > shade.wbgt, "sun reads hotter than shade")
    }

    /// Acceptance criterion 1: exactly 10 °C, on the same frame.
    private static func clothingAdjustmentIsExact() {
        let conditions = phoenixConditions()
        let coord = Coordinate(latitude: 33.4, longitude: -112.07)
        func adj(_ clothing: ClothingKind) -> Double {
            WBGTModel.evaluate(conditions: conditions,
                               dial: DialState(workload: .moderate, clothing: clothing,
                                               exposure: .sun),
                               coordinate: coord).adjustedWBGT
        }
        near(adj(.vapourBarrier) - adj(.work), 10.0, 0.0001, "vapour barrier is +10 °C")
        near(adj(.coveralls) - adj(.work), 2.0, 0.0001, "coveralls is +2 °C")
        near(adj(.doubleWoven) - adj(.work), 4.0, 0.0001, "double layer is +4 °C")
    }

    /// The worked example carried in the METHOD section.
    private static func workedExample() {
        let conditions = phoenixConditions()
        let coord = Coordinate(latitude: 33.4, longitude: -112.07)
        let out = WBGTModel.evaluate(conditions: conditions,
                                     dial: DialState(workload: .moderate,
                                                     clothing: .work, exposure: .sun),
                                     coordinate: coord)
        near(out.tw, 22.63, 0.15, "worked example Tw")
        expect(out.irradiance > 850 && out.irradiance < 960,
               "worked example S in range (got \(out.irradiance))")
        expect(out.wbgt > 29 && out.wbgt < 33,
               "worked example WBGT in range (got \(out.wbgt))")
    }

    // MARK: - The table

    private static func tableAnchorsAreMonotonic() {
        for state in AcclimatisationState.allCases {
            for workload in WorkloadClass.allCases {
                let anchors = WorkRestTable.anchors(for: workload, state: state)
                expect(anchors.count >= 2,
                       "\(state)/\(workload) has at least two anchors")
                for i in 1..<anchors.count {
                    expect(anchors[i].wbgt > anchors[i - 1].wbgt,
                           "\(state)/\(workload) thresholds strictly increase")
                    expect(anchors[i].fraction < anchors[i - 1].fraction,
                           "\(state)/\(workload) fractions strictly decrease")
                }
            }
        }
    }

    /// Acceptance criterion 6: no invented ratio on a mild day.
    private static func noRestrictionBelowThreshold() {
        let out = WorkRestTable.allocate(adjustedWBGT: 20,
                                         workload: .moderate, state: .unacclimatised)
        expect(out.band == .none, "mild day gives no restriction")
        expect(out.workMinutes == nil, "no ratio is invented on a mild day")
    }

    /// Acceptance criterion 5: written all-stop, never 0/60.
    private static func allStopAboveCeiling() {
        let out = WorkRestTable.allocate(adjustedWBGT: 40,
                                         workload: .veryHeavy, state: .unacclimatised)
        expect(out.band == .allStop, "above the ceiling is all-stop")
        expect(out.workMinutes == nil && out.restMinutes == nil,
               "all-stop shows no ratio at all — never 0/60")

        // ...and turning the workload down returns a ratio, which is what makes
        // the all-stop screen actionable rather than a dead end.
        let easier = WorkRestTable.allocate(adjustedWBGT: 28.4,
                                            workload: .veryHeavy, state: .acclimatised)
        let easiest = WorkRestTable.allocate(adjustedWBGT: 28.4,
                                             workload: .light, state: .acclimatised)
        expect(easier.band != .none, "very heavy is restricted at 28.4 acclimatised")
        expect(easiest.band == .none, "light is unrestricted at the same WBGT")
    }

    private static func minimumWorkBout() {
        // Sweep every column; a restricted result never prescribes under 10 min.
        for state in AcclimatisationState.allCases {
            for workload in WorkloadClass.allCases {
                var wbgt = 20.0
                while wbgt < 45 {
                    let out = WorkRestTable.allocate(adjustedWBGT: wbgt,
                                                     workload: workload, state: state)
                    if let work = out.workMinutes {
                        expect(work >= WorkRestTable.minimumWorkBout,
                               "\(state)/\(workload) at \(wbgt): work bout \(work) < 10 min")
                        expect(out.restMinutes! + work == 60,
                               "\(state)/\(workload) at \(wbgt): work + rest == 60")
                    }
                    wbgt += 0.1
                }
            }
        }
    }

    /// The documented residual discontinuity. Asserts the MEASURED bound — one
    /// band (15 min) overall, 5 min for heavy and very heavy. These must never
    /// be relaxed to make a change go quiet; if a future edition of the table
    /// spaces its rows differently, this failing is the point.
    private static func interpolationBound() {
        var worstOverall = 0
        var worstHeavy = 0
        var worstLight = 0
        for state in AcclimatisationState.allCases {
            for workload in WorkloadClass.allCases {
                var wbgt = 20.0
                while wbgt < 40 {
                    let a = WorkRestTable.allocate(adjustedWBGT: wbgt,
                                                   workload: workload, state: state)
                    let b = WorkRestTable.allocate(adjustedWBGT: wbgt + 0.5,
                                                   workload: workload, state: state)
                    if let x = a.workMinutes, let y = b.workMinutes {
                        let delta = abs(x - y)
                        worstOverall = max(worstOverall, delta)
                        if workload == .heavy || workload == .veryHeavy {
                            worstHeavy = max(worstHeavy, delta)
                        }
                        if workload == .light { worstLight = max(worstLight, delta) }
                    }
                    wbgt += 0.01
                }
            }
        }
        // One band == 25 % of the hour == 15 minutes.
        expect(worstOverall <= 15,
               "worst ratio step per 0.5 °C is \(worstOverall) min (documented bound 15)")
        expect(worstHeavy <= 5,
               "worst heavy/very-heavy step is \(worstHeavy) min (documented bound 5)")
        // Light work is the only column that reaches a full band, and it does so
        // exactly at the no-restriction boundary. Recorded so the shape of the
        // exemption is explicit rather than folded into the bound above.
        expect(worstLight == 15,
               "light-work step is exactly one band (got \(worstLight) min)")
    }

    /// Acceptance criterion 12.
    private static func fluidCeilings() {
        for state in AcclimatisationState.allCases {
            for workload in WorkloadClass.allCases {
                var wbgt = 20.0
                while wbgt < 40 {
                    let plan = FluidModel.plan(workload: workload, adjustedWBGT: wbgt,
                                               state: state, loggedTodayMl: 0)
                    expect(plan.ratePerHourMl <= FluidModel.hourlyCeilingMl,
                           "fluid rate never exceeds 1500 ml/h")
                    wbgt += 0.5
                }
            }
        }
        // The daily ceiling binds and reduces the rate rather than being ignored.
        let nearCap = FluidModel.plan(workload: .heavy, adjustedWBGT: 32,
                                      state: .unacclimatised, loggedTodayMl: 11_500)
        expect(nearCap.ratePerHourMl <= 500, "daily ceiling reduces the hourly rate")
        expect(nearCap.dailyCeilingApplied, "daily ceiling is reported, not silent")
        let over = FluidModel.plan(workload: .heavy, adjustedWBGT: 32,
                                   state: .unacclimatised, loggedTodayMl: 12_000)
        near(over.ratePerHourMl, 0, 0.0001, "nothing is prescribed past 12 L in a day")
    }

    // MARK: - The phase engine

    private static func sampleSchedule(start: Date) -> PhaseSchedule {
        PhaseScheduleBuilder.build(from: start, workMinutes: 40, restMinutes: 20,
                                   shiftID: UUID(), dialState: DialState(), readings: [])
    }

    private static func replanNeverMutatesThePast() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let schedule = sampleSchedule(start: start)
        // 70 minutes in: phase 0 (work 40) is done, phase 1 (rest 20) is done,
        // phase 2 (work) is in progress.
        let now = start.addingTimeInterval(70 * 60)
        let replanned = PhaseScheduleBuilder.replan(schedule, at: now,
                                                    workMinutes: 20, restMinutes: 40)
        let frozenCount = schedule.phases.filter {
            $0.endsAt <= now || $0.contains(now)
        }.count
        expect(frozenCount == 3, "three phases are frozen at t+70min (got \(frozenCount))")
        for i in 0..<frozenCount {
            expect(replanned.phases[i] == schedule.phases[i],
                   "replan left frozen phase \(i) byte-identical")
        }
        expect(replanned.phases[frozenCount].plannedMinutes == 40,
               "the tail picks up the new rest length")
        expect(replanned.phases[frozenCount].startsAt == schedule.phases[frozenCount - 1].endsAt,
               "the tail starts where the frozen phase ended — no gap, no overlap")
    }

    private static func replanPreservesCurrentPhase() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let schedule = sampleSchedule(start: start)
        let now = start.addingTimeInterval(10 * 60)   // inside phase 0
        let replanned = PhaseScheduleBuilder.replan(schedule, at: now,
                                                    workMinutes: 15, restMinutes: 45)
        expect(replanned.phases[0] == schedule.phases[0],
               "the phase the user is standing in is never rewritten")
        expect(replanned.phases[1].plannedMinutes == 45,
               "the next rest reflects the new ratio")
    }

    /// Acceptance criteria 7 and 8: remaining time comes from the wall clock.
    private static func scheduleIsAnchoredToWallClock() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let schedule = sampleSchedule(start: start)
        // Return 70 minutes later, as if the phone had been in a pocket.
        let replay = PhaseResolver.resolve(schedule, now: start.addingTimeInterval(70 * 60))
        expect(replay.currentIndex == 2, "the third phase is current after 70 minutes")
        expect(replay.currentKind == .work, "phase 2 is a work phase")
        near(replay.remaining, 30 * 60, 1, "30 minutes remain of the second work phase")
    }

    private static func replayReportsEveryMissedBoundary() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let schedule = sampleSchedule(start: start)
        let replay = PhaseResolver.resolve(schedule, now: start.addingTimeInterval(70 * 60))
        expect(replay.crossings.count == 2,
               "both boundaries that passed while away are replayed "
               + "(got \(replay.crossings.count))")
        expect(replay.crossings.first?.kind == .rest, "the first crossing began a rest")
        expect(replay.crossings.last?.kind == .work, "the second returned to work")
        expect(replay.sentence != nil, "a replay sentence is offered")
        // One boundary the user was present for needs no narration.
        var seen = schedule
        seen.acknowledgedThrough = 1
        let quiet = PhaseResolver.resolve(seen, now: start.addingTimeInterval(70 * 60))
        expect(quiet.sentence == nil, "a single crossing is not narrated")
    }

    // MARK: - Fixtures

    /// Phoenix, 21 June 2024, 14:30 MST (21:30 UTC), hot and dry.
    private static func phoenixConditions() -> Conditions {
        var comps = DateComponents()
        comps.year = 2024; comps.month = 6; comps.day = 21
        comps.hour = 21; comps.minute = 30
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return Conditions(temperatureC: 41, humidityPercent: 18, windSpeedMS: 2,
                          cloudCoverPercent: 5, observedAt: cal.date(from: comps)!,
                          source: .network)
    }
}
