//
//  SessionModel.swift
//  Heat Line
//
//  The running session. `reconcile(now:)` is the only entry point, and it is
//  called identically from five places: on appear, on every timer tick, on
//  scenePhase == .active, on significantTimeChange, and on relaunch.
//
//  That uniformity is the design. "Returned after locking the phone for an
//  hour" is not a special case with its own branch — it is the same call with a
//  larger `now`, and every boundary that went by is replayed in order because
//  `PhaseResolver` walks the schedule rather than counting ticks.
//

import SwiftUI
import Combine

@MainActor
final class SessionModel: ObservableObject {
    @Published private(set) var schedule: PhaseSchedule
    @Published private(set) var replay: Replay = .empty
    /// "While you were away: rest at 11:41, back to work at 12:21." Held until
    /// the user dismisses it.
    @Published var awaySentence: String?
    /// "Cycle updated — this rest is now 40 minutes."
    @Published var ratioChangeNote: String?
    @Published private(set) var notificationsAvailable = true
    /// The reading passed 90 minutes mid-session. Surfaced as a banner, and it
    /// deliberately does NOT alter the running schedule.
    @Published var staleBanner: String?

    private let notifier: PhaseNotifier
    private let onComplete: (Shift) -> Void

    init(schedule: PhaseSchedule, notifier: PhaseNotifier,
         onComplete: @escaping (Shift) -> Void) {
        self.schedule = schedule
        self.notifier = notifier
        self.onComplete = onComplete
        reconcile()
    }

    // MARK: - The single entry point

    func reconcile(now: Date = Date()) {
        let resolved = PhaseResolver.resolve(schedule, now: now)

        // Announce and feel every boundary that has not been acknowledged,
        // oldest first.
        if !resolved.crossings.isEmpty {
            for crossing in resolved.crossings {
                announce(crossing)
            }
            schedule.acknowledgedThrough = resolved.crossings.last?.index
                ?? schedule.acknowledgedThrough
            if let sentence = resolved.sentence { awaySentence = sentence }
            persist()
        }

        replay = resolved

        if resolved.didAutoEnd && !schedule.endedAutomatically {
            schedule.endedAutomatically = true
            end(at: schedule.horizonEnd, automatic: true)
        }
    }

    private func announce(_ crossing: Replay.Crossing) {
        switch crossing.kind {
        case .rest:
            // The rest boundary is the one that must not be ignored.
            Haptics.notify(.warning)
            Haptics.announce("Rest now. \(restMinutes) minutes.")
        case .work:
            Haptics.notify(.success)
            Haptics.announce("Back to work. \(workMinutes) minutes.")
        }
    }

    // MARK: - Derived

    var workMinutes: Int { schedule.workMinutes }
    var restMinutes: Int { schedule.restMinutes }
    var isRest: Bool { replay.currentKind == .rest }
    var isPaused: Bool { schedule.isPaused }
    var currentEndsAt: Date? { replay.currentEndsAt }
    var remaining: TimeInterval { replay.remaining }
    var progress: Double { replay.progress }

    /// "work until 11:41" / "rest until 12:21" — an absolute time survives a
    /// glance better than a duration, so the screen shows both.
    var phraseUntil: String {
        guard let endsAt = replay.currentEndsAt else { return "schedule finished" }
        let verb = isRest ? "rest" : "work"
        return "\(verb) until \(HLFormat.time(endsAt))"
    }

    var fluidTicksTakenThisHour: Int {
        let cutoff = Date().addingTimeInterval(-3600)
        return schedule.fluidTicks.filter { $0.takenAt >= cutoff }.count
    }

    var totalFluidMl: Double { schedule.totalFluidMl }

    // MARK: - Controls

    func togglePause() {
        if schedule.isPaused {
            // Resume by replanning the tail from now — the same code path as a
            // ratio change, so pause cannot drift the schedule.
            let pausedFor = Date().timeIntervalSince(schedule.pausedAt ?? Date())
            schedule.isPaused = false
            schedule.pausedAt = nil
            schedule = shiftTail(by: pausedFor)
        } else {
            schedule.isPaused = true
            schedule.pausedAt = Date()
        }
        persist()
        reconcile()
        Task { await notifier.schedule(schedule) }
        Haptics.impact(.medium)
    }

    /// The worker's judgement overrides the table. Always available.
    func skipToRest() {
        let now = Date()
        guard let index = replay.currentIndex, schedule.phases[index].kind == .work
        else { return }
        schedule.phases[index].endsAt = now
        schedule.phases[index].plannedMinutes =
            max(1, Int(now.timeIntervalSince(schedule.phases[index].startsAt) / 60))
        let tail = PhaseScheduleBuilder.phases(from: now, until: schedule.horizonEnd,
                                               workMinutes: schedule.workMinutes,
                                               restMinutes: schedule.restMinutes,
                                               startingWith: .rest)
        schedule.phases = Array(schedule.phases.prefix(index + 1)) + tail
        persist()
        reconcile()
        Task { await notifier.schedule(schedule) }
        Haptics.impact(.medium)
    }

    func logFluidTick(millilitres: Double) {
        schedule.fluidTicks.append(FluidTick(takenAt: Date(), millilitres: millilitres))
        persist()
        Haptics.impact(.light)
    }

    func end() { end(at: Date(), automatic: false) }

    private func end(at date: Date, automatic: Bool) {
        cancelNotifications()
        var phases = schedule.phases.filter { $0.startsAt < date }
        for i in phases.indices {
            phases[i].completed = phases[i].endsAt <= date
            if phases[i].endsAt > date { phases[i].endsAt = date }
        }
        let restsTaken = phases.filter { $0.kind == .rest && $0.completed }.count
        let restsScheduled = phases.filter { $0.kind == .rest }.count
        let hours = max(0, date.timeIntervalSince(schedule.anchoredAt) / 3600)
        let prescribed = hours * Double(prescribedFluidPerHour)

        let shift = Shift(id: schedule.shiftID,
                          startedAt: schedule.anchoredAt,
                          endedAt: date,
                          phases: phases,
                          readings: schedule.readings,
                          dialState: schedule.dialState,
                          acclimatisation: .unacclimatised,
                          fluidLoggedMl: schedule.totalFluidMl,
                          fluidPrescribedMl: prescribed,
                          restsTaken: restsTaken,
                          restsScheduled: restsScheduled,
                          note: automatic ? "Ended automatically — left running." : "",
                          endedAutomatically: automatic,
                          loggedOnly: false)

        if !automatic { Haptics.impact(.medium) }
        // The single, restrained celebration: every rest taken as scheduled.
        // Never for hours worked.
        if shift.allRestsTaken {
            Haptics.notify(.success)
        }
        onComplete(shift)
    }

    /// Rebuilds the remaining schedule from this instant forward — never
    /// retroactively. Says so when the next phase's length actually changed.
    func replan(workMinutes: Int, restMinutes: Int) {
        guard workMinutes != schedule.workMinutes || restMinutes != schedule.restMinutes
        else { return }
        let now = Date()
        let previousNext = nextPhaseAfter(now)
        schedule = PhaseScheduleBuilder.replan(schedule, at: now,
                                               workMinutes: workMinutes,
                                               restMinutes: restMinutes)
        if let next = nextPhaseAfter(now), next.plannedMinutes != previousNext?.plannedMinutes {
            ratioChangeNote = "Cycle updated — this \(next.kind.name) is now "
                + "\(next.plannedMinutes) minutes."
        }
        persist()
        reconcile()
        Task { await notifier.schedule(schedule) }
    }

    private func nextPhaseAfter(_ date: Date) -> Phase? {
        schedule.phases.first { $0.startsAt > date }
    }

    private func shiftTail(by interval: TimeInterval) -> PhaseSchedule {
        var updated = schedule
        let now = Date()
        for i in updated.phases.indices where updated.phases[i].endsAt > now {
            updated.phases[i].startsAt.addTimeInterval(interval)
            updated.phases[i].endsAt.addTimeInterval(interval)
        }
        return updated
    }

    private var prescribedFluidPerHour: Int {
        // Recorded at end so the shift detail can show logged versus prescribed.
        switch schedule.dialState.workload {
        case .light: return 500
        case .moderate: return 750
        case .heavy, .veryHeavy: return 1000
        }
    }

    func noteReading(_ reading: Reading?) {
        guard let reading else { return }
        schedule.readings.append(reading)
        persist()
    }

    /// A reading passing 90 minutes surfaces a banner and nothing more —
    /// silently changing a schedule under someone is worse than an old number.
    func updateStaleBanner(for staleness: Staleness) {
        if staleness.isStale {
            staleBanner = "Conditions are 90 minutes old — refresh before the next cycle."
        } else {
            staleBanner = nil
        }
    }

    // MARK: - Notifications

    func beginNotifications() async {
        notificationsAvailable = await notifier.requestAuthorizationIfNeeded()
        guard notificationsAvailable else { return }
        await notifier.schedule(schedule)
    }

    func rearmNotifications() async {
        notificationsAvailable = await notifier.isAuthorised()
        guard notificationsAvailable else { return }
        await notifier.rearm(schedule)
    }

    func cancelNotifications() {
        notifier.cancelAll(for: schedule.shiftID)
    }

    private func persist() {
        SessionStore.save(schedule)
    }
}
