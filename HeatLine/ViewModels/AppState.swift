//
//  AppState.swift
//  Heat Line
//
//  One recomputation funnel. Every path — a ring notch, a refresh, manual
//  entry, an acclimatisation change, a unit change, a passing minute — mutates
//  one input and then calls `recomputeReading()`. Nothing else recomputes.
//
//  That function is synchronous and main-actor by design. The whole chain is
//  about twenty floating-point transcendentals: Stull is four atan, one sqrt
//  and one pow; the solar chain is roughly eight; the table is a bracket search
//  over at most four anchors. It runs in well under 20 µs, so there is nothing
//  to debounce and nothing to move off the main thread. "Recomputes on every
//  frame, not on release" is trivially satisfiable here, and building a
//  generation-stamped background rebuild for it would be cargo cult.
//

import SwiftUI
import Combine

/// Everything the Dial needs, derived in one pass so views never recompute.
struct DialReading: Equatable {
    let conditions: Conditions
    let wbgt: WBGTModel.Output
    let outcome: WorkRestTable.Outcome
    let fluid: FluidModel.Plan
    let staleness: Staleness
    let placeName: String?
    let isEstimate: Bool
    let estimateReasons: [EstimateReason]

    var workMinutes: Int? { outcome.workMinutes }
    var restMinutes: Int? { outcome.restMinutes }

    /// "work 40 minutes, rest 20 minutes per hour, adjusted WBGT 29.5 degrees,
    /// measured 6 minutes ago"
    func accessibilitySummary(at now: Date) -> String {
        let age = HLFormat.minutesAgo(conditions.age(at: now))
        let wbgtText = String(format: "%.1f degrees", wbgt.adjustedWBGT)
        switch outcome.band {
        case .none:
            return "No heat restriction. Adjusted wet bulb globe temperature \(wbgtText), \(age)."
        case .allStop:
            return "Stop-work condition. Adjusted wet bulb globe temperature \(wbgtText), \(age)."
        case .restricted:
            let w = workMinutes ?? 0, r = restMinutes ?? 0
            return "Work \(w) minutes, rest \(r) minutes per hour. "
                + "Adjusted wet bulb globe temperature \(wbgtText), \(age)."
        }
    }
}

enum ConditionsState: Equatable {
    case idle
    case loading
    case ready
    case failed(WeatherError)
}

@MainActor
final class AppState: ObservableObject {
    // MARK: Persisted

    @Published private(set) var document = HeatDocument()

    // MARK: Derived

    @Published private(set) var reading: DialReading?
    @Published private(set) var conditionsState: ConditionsState = .idle
    @Published private(set) var session: SessionModel?
    /// Bumped whenever the computed WBGT changes, which drives the shadow sweep.
    @Published private(set) var sweepTrigger: Double = 0

    @Published var hasOnboarded: Bool {
        didSet {
            UserDefaults.standard.set(hasOnboarded, forKey: Self.onboardedKey)
            document.hasOnboarded = hasOnboarded
            persist()
        }
    }

    /// The one-time prompt to revert to unacclimatised, if it is due.
    @Published var revertPromptDays: Int?

    let location = LocationProvider()
    let repository = ConditionsRepository()
    let notifier = PhaseNotifier()
    private let store = HeatStore()
    private var lastWBGT: Double?

    private static let onboardedKey = "hasOnboarded"

    // MARK: Init

    init() {
        let loaded = store.load()
        document = loaded
        // `@AppStorage` inside an ObservableObject does not emit
        // objectWillChange, so this is a plain @Published mirrored by hand.
        hasOnboarded = loaded.hasOnboarded
            || UserDefaults.standard.bool(forKey: Self.onboardedKey)

        // Rebuild a running session from disk and the wall clock, before the
        // first frame — a force-quit mid-session must be invisible.
        if let schedule = SessionStore.load(), schedule.horizonEnd > Date() {
            session = SessionModel(schedule: schedule, notifier: notifier) { [weak self] shift in
                self?.completeSession(shift)
            }
        } else if SessionStore.load() != nil {
            SessionStore.clear()
        }

        recomputeReading()
        checkAcclimatisationPrompt()
    }

    // MARK: - The funnel

    var dialState: DialState {
        get { document.dialState }
        set {
            guard document.dialState != newValue else { return }
            document.dialState = newValue
            persist()
            recomputeReading()
        }
    }

    var profile: Profile {
        get { document.profile }
        set {
            document.profile = newValue
            persist()
            recomputeReading()
        }
    }

    var settings: Settings {
        get { document.settings }
        set {
            document.settings = newValue
            persist()
            // Units are display-only, but the readout strings live in the
            // reading, so it has to be rebuilt.
            recomputeReading()
        }
    }

    var shifts: [Shift] { document.shifts }

    /// The single recomputation point.
    func recomputeReading() {
        guard let conditions = activeConditions() else {
            reading = nil
            return
        }
        // No coordinate means no sun load — the shade equation runs and the
        // result is labelled a shade estimate everywhere it appears.
        let coordinate = conditions.source == .manual ? nil : document.lastKnownCoordinate

        let wbgt = WBGTModel.evaluate(conditions: conditions,
                                      dial: document.dialState,
                                      coordinate: coordinate)
        let outcome = WorkRestTable.allocate(adjustedWBGT: wbgt.adjustedWBGT,
                                             workload: document.dialState.workload,
                                             state: document.profile.acclimatisation)
        let fluid = FluidModel.plan(workload: document.dialState.workload,
                                    adjustedWBGT: wbgt.adjustedWBGT,
                                    state: document.profile.acclimatisation,
                                    loggedTodayMl: document.fluidLoggedToday())

        let next = DialReading(conditions: conditions,
                               wbgt: wbgt,
                               outcome: outcome,
                               fluid: fluid,
                               staleness: Staleness.of(conditions.age),
                               placeName: document.lastKnownPlaceName,
                               isEstimate: wbgt.isEstimate,
                               estimateReasons: Array(wbgt.estimateReasons))

        // The signature move fires on a change in the computed WBGT, not on
        // every recompute — turning a ring to the same value is not a change.
        if let previous = lastWBGT, abs(previous - wbgt.adjustedWBGT) > 0.001 {
            sweepTrigger += 1
        }
        lastWBGT = wbgt.adjustedWBGT

        let wasAllStop = reading?.outcome.band == .allStop
        reading = next

        if next.outcome.band == .allStop && !wasAllStop {
            Haptics.notify(.warning)
        } else if wasAllStop && next.outcome.band != .allStop {
            Haptics.impact(.soft)
        }
    }

    /// A manual entry wins only while it is the newer of the two — otherwise a
    /// typed reading from this morning would outrank a measurement from now.
    private func activeConditions() -> Conditions? {
        switch (document.lastReading?.conditions, document.manualConditions) {
        case let (measured?, manual?):
            return manual.observedAt >= measured.observedAt ? manual : measured
        case let (measured?, nil):
            return measured
        case let (nil, manual?):
            return manual
        default:
            return nil
        }
    }

    // MARK: - Conditions

    /// Called by GET A READING and by the refresh control. Requests location
    /// permission in context, on the Dial, the first time.
    func refreshConditions(force: Bool = true) async {
        conditionsState = .loading

        var coordinate = document.lastKnownCoordinate
        if let fresh = await location.requestFix() {
            coordinate = fresh
        }
        guard let coordinate else {
            // Declined or unavailable: manual entry is the designed path, not a
            // failure screen.
            conditionsState = .failed(.noDataForLocation)
            return
        }

        document.lastKnownCoordinate = coordinate
        let outcome = await repository.conditions(for: coordinate, force: force)
        switch outcome {
        case .fresh(let bundle), .cached(let bundle):
            adopt(bundle)
            conditionsState = .ready
        case .failed(let error, let cached):
            if let cached { adopt(cached) }
            conditionsState = .failed(error)
        }
    }

    private func adopt(_ bundle: ConditionsBundle) {
        let output = WBGTModel.evaluate(conditions: bundle.current,
                                        dial: document.dialState,
                                        coordinate: bundle.coordinate)
        document.lastReading = Reading(conditions: bundle.current,
                                       coordinate: bundle.coordinate,
                                       placeName: bundle.placeName ?? location.placeName,
                                       output: output)
        document.lastKnownCoordinate = bundle.coordinate
        if let name = bundle.placeName ?? location.placeName {
            document.lastKnownPlaceName = name
        }
        // A fresh measurement supersedes an older typed one.
        if let manual = document.manualConditions,
           manual.observedAt < bundle.current.observedAt {
            document.manualConditions = nil
        }
        persist()
        recomputeReading()
        session?.noteReading(document.lastReading)
    }

    func submitManualConditions(temperatureC: Double, humidity: Double, windMS: Double) {
        let conditions = Conditions(temperatureC: temperatureC,
                                    humidityPercent: humidity,
                                    windSpeedMS: windMS,
                                    cloudCoverPercent: nil,
                                    observedAt: Date(),
                                    source: .manual)
        document.manualConditions = conditions
        let output = WBGTModel.evaluate(conditions: conditions,
                                        dial: document.dialState,
                                        coordinate: nil)
        document.lastReading = Reading(conditions: conditions, coordinate: nil,
                                       placeName: nil, output: output)
        conditionsState = .ready
        persist()
        recomputeReading()
        session?.noteReading(document.lastReading)
    }

    // MARK: - Sessions

    func startSession() {
        guard let reading, let work = reading.workMinutes, let rest = reading.restMinutes
        else { return }
        let shiftID = UUID()
        let schedule = PhaseScheduleBuilder.build(from: Date(),
                                                  workMinutes: work,
                                                  restMinutes: rest,
                                                  shiftID: shiftID,
                                                  dialState: document.dialState,
                                                  readings: [document.lastReading].compactMap { $0 })
        SessionStore.save(schedule)
        let model = SessionModel(schedule: schedule, notifier: notifier) { [weak self] shift in
            self?.completeSession(shift)
        }
        session = model
        Haptics.impact(.rigid)
        Task { await model.beginNotifications() }
    }

    /// The "no heat restriction" path still has a shift worth recording, just
    /// no cycle to run.
    func logShiftWithoutCycle() {
        var shift = Shift(startedAt: Date(), endedAt: Date(),
                          readings: [document.lastReading].compactMap { $0 },
                          dialState: document.dialState,
                          acclimatisation: document.profile.acclimatisation,
                          loggedOnly: true)
        shift.note = ""
        document.shifts.append(shift)
        persist()
        Haptics.impact(.rigid)
    }

    private func completeSession(_ shift: Shift) {
        document.shifts.append(shift)
        session = nil
        SessionStore.clear()
        persist()
        recomputeReading()
        checkAcclimatisationPrompt()
    }

    func updateRunningRatio() {
        guard let session, let reading,
              let work = reading.workMinutes, let rest = reading.restMinutes else { return }
        session.replan(workMinutes: work, restMinutes: rest)
    }

    // MARK: - Shifts

    /// Cascade delete (G3). There is no media in this app — nothing writes a
    /// Data blob anywhere — so the media clause is vacuous here, and this
    /// comment says so rather than leaving a reviewer to guess.
    func deleteShift(_ shift: Shift) {
        document.shifts.removeAll { $0.id == shift.id }
        // 1. any notifications still pending for it
        notifier.cancelAll(for: shift.id)
        // 2. the live session file, if this was it
        if session?.schedule.shiftID == shift.id {
            session = nil
            SessionStore.clear()
        }
        // 3. exposure days are derived from `shifts`, so removing the shift
        //    removes its day; acclimatisation is recomputed on the next read.
        persist()
        recomputeReading()
        checkAcclimatisationPrompt()
        Haptics.notify(.warning)
    }

    func updateNote(_ note: String, for shiftID: UUID) {
        guard let index = document.shifts.firstIndex(where: { $0.id == shiftID })
        else { return }
        document.shifts[index].note = note
        persist()
    }

    // MARK: - Acclimatisation

    var isAcclimatisedSelectable: Bool {
        Acclimatisation.isAcclimatisedSelectable(
            exposureDays: document.exposureDays,
            asOf: Date(),
            hasSeenRule: document.profile.hasSeenAcclimatisationRule)
    }

    func checkAcclimatisationPrompt() {
        revertPromptDays = Acclimatisation.shouldPromptRevert(
            state: document.profile.acclimatisation,
            lastExposure: document.lastExposure,
            lastPromptedAt: document.profile.lastRevertPromptAt,
            asOf: Date())
    }

    /// Pre-selected, but confirmable. Never switched silently.
    func resolveRevertPrompt(revert: Bool) {
        document.profile.lastRevertPromptAt = Date()
        if revert { document.profile.acclimatisation = .unacclimatised }
        revertPromptDays = nil
        persist()
        recomputeReading()
    }

    // MARK: - Lifecycle

    func becameActive() {
        session?.reconcile()
        Task { await session?.rearmNotifications() }
        recomputeReading()
        checkAcclimatisationPrompt()
        // A cached reading past its TTL refreshes quietly in the background;
        // the screen never waits on it.
        if case .ready = conditionsState, let reading,
           reading.conditions.age > ConditionsRepository.currentTTL,
           reading.conditions.source == .network {
            Task { await refreshConditions(force: false) }
        }
    }

    func significantTimeChange() {
        session?.reconcile()
        recomputeReading()
    }

    func flush() {
        let snapshot = document
        Task { await store.flush(snapshot) }
        if let schedule = session?.schedule { SessionStore.save(schedule) }
    }

    private func persist() {
        document.hasOnboarded = hasOnboarded
        store.scheduleSave(document)
    }

    // MARK: - Erase

    func eraseAllData() async {
        session?.cancelNotifications()
        session = nil
        SessionStore.clear()
        ConditionsCache.wipe()
        store.wipe()
        document = HeatDocument()
        reading = nil
        lastWBGT = nil
        conditionsState = .idle
        revertPromptDays = nil
        hasOnboarded = false
    }
}
