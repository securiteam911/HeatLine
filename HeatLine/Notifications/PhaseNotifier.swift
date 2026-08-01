//
//  PhaseNotifier.swift
//  Heat Line
//
//  Deterministic scheduling for phase boundaries.
//
//  ── THE BUG THIS FILE IS SHAPED TO AVOID ──────────────────────────────────
//
//  Cancelling inside a `getPendingNotificationRequests` completion handler
//  while adding in the same function does not work: the callback lands after
//  the adds and deletes them. So `schedule` builds its identifier list
//  SYNCHRONOUSLY from the schedule, removes that whole list, and only then
//  adds. The system is never consulted about what to remove.
//
//  The identifier space is a fixed 32 slots derived from the shift id rather
//  than one id per existing phase. That matters: a replan that shortens the
//  tail would otherwise leave orphaned requests behind, and an orphan fires
//  during a phase that no longer exists — an alarm telling a worker to rest
//  when they are already resting, which is precisely the class of bug that
//  destroys trust in a safety tool.
//
//  `rearm` is the only function that reads pending requests, and it ADDS ONLY.
//

import Foundation
import UserNotifications

@MainActor
final class PhaseNotifier {
    /// 14 h at the shortest sensible cycle needs fewer than this; 32 gives
    /// headroom without ever leaving a gap in the space that gets cleared.
    static let maxPhaseSlots = 32

    private let center = UNUserNotificationCenter.current()

    static func identifierSpace(shiftID: UUID) -> [String] {
        (0..<maxPhaseSlots).map { "phase-\(shiftID.uuidString)-\($0)" }
    }

    /// Requested when the user starts a session — not at launch, not during
    /// onboarding. Returns false if the user declines, and the caller then says
    /// so plainly rather than pretending the app can buzz.
    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge]))
                ?? false
        }
    }

    func isAuthorised() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        default: return false
        }
    }

    /// Removes the entire identifier space, then adds one request per future
    /// boundary. Called at session start and after every ratio change.
    func schedule(_ schedule: PhaseSchedule, now: Date = Date()) async {
        let ids = Self.identifierSpace(shiftID: schedule.shiftID)   // 1. synchronous
        center.removePendingNotificationRequests(withIdentifiers: ids)   // 2. remove all

        guard !schedule.isPaused else { return }

        for (index, phase) in schedule.phases.enumerated() {
            guard index < Self.maxPhaseSlots, index > 0 else { continue }
            guard phase.startsAt > now else { continue }
            let request = UNNotificationRequest(
                identifier: ids[index],
                content: content(for: phase, schedule: schedule, index: index),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second],
                        from: phase.startsAt),
                    repeats: false))
            try? await center.add(request)                            // 3. add
        }
    }

    /// On `scenePhase == .active`: re-arm anything the schedule expects but the
    /// system has lost. Adds only — there are no removals in this function.
    func rearm(_ schedule: PhaseSchedule, now: Date = Date()) async {
        guard !schedule.isPaused else { return }
        let ids = Self.identifierSpace(shiftID: schedule.shiftID)
        let pending = Set(await center.pendingNotificationRequests().map(\.identifier))

        for (index, phase) in schedule.phases.enumerated() {
            guard index < Self.maxPhaseSlots, index > 0 else { continue }
            guard phase.startsAt > now, !pending.contains(ids[index]) else { continue }
            let request = UNNotificationRequest(
                identifier: ids[index],
                content: content(for: phase, schedule: schedule, index: index),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second],
                        from: phase.startsAt),
                    repeats: false))
            try? await center.add(request)
        }
    }

    func cancelAll(for shiftID: UUID) {
        center.removePendingNotificationRequests(
            withIdentifiers: Self.identifierSpace(shiftID: shiftID))
        center.removeDeliveredNotifications(
            withIdentifiers: Self.identifierSpace(shiftID: shiftID))
    }

    /// Test hook for the self-check: how many requests exist for this shift.
    func pendingCount(for shiftID: UUID) async -> Int {
        let ids = Set(Self.identifierSpace(shiftID: shiftID))
        return await center.pendingNotificationRequests()
            .filter { ids.contains($0.identifier) }.count
    }

    // MARK: - Copy

    private func content(for phase: Phase, schedule: PhaseSchedule,
                         index: Int) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        let nextBoundary = index + 1 < schedule.phases.count
            ? schedule.phases[index + 1].startsAt : nil
        let until = nextBoundary.map { HLFormat.time($0) }

        switch phase.kind {
        case .rest:
            content.title = "REST"
            content.body = until.map { "\(phase.plannedMinutes) minutes. Back to work at \($0)." }
                ?? "\(phase.plannedMinutes) minutes. Get into shade if you can."
        case .work:
            content.title = "BACK TO WORK"
            content.body = until.map { "\(phase.plannedMinutes) minutes, then rest at \($0)." }
                ?? "\(phase.plannedMinutes) minutes of work."
        }
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        return content
    }
}
