//
//  PhaseResolver.swift
//  Heat Line
//
//  The whole "returned after lock" story, as one pure function.
//
//  `resolve(schedule, now)` is called identically on appear, on every timer
//  tick, on scenePhase == .active, on significantTimeChange and on relaunch.
//  That is the point: coming back after an hour with the phone in a pocket is
//  not a special case with its own code path — it is the same call with a
//  larger `now`. Every boundary that passed while the screen was off is
//  replayed in order, and the remaining time always comes from the wall clock.
//

import Foundation

struct Replay: Equatable {
    struct Crossing: Equatable {
        let index: Int
        /// The kind of phase that *began* at this boundary.
        let kind: Phase.Kind
        let at: Date
    }

    /// Boundaries crossed since `acknowledgedThrough`, oldest first.
    var crossings: [Replay.Crossing]
    /// Index into `phases` of the phase containing `now`, if any.
    var currentIndex: Int?
    var currentKind: Phase.Kind?
    /// Seconds left in the current phase, from the wall clock.
    var remaining: TimeInterval
    /// 0…1 through the current phase.
    var progress: Double
    var currentEndsAt: Date?
    var didAutoEnd: Bool
    /// "while you were away: rest at 11:41, back to work at 12:21."
    var sentence: String?

    static let empty = Replay(crossings: [], currentIndex: nil, currentKind: nil,
                              remaining: 0, progress: 0, currentEndsAt: nil,
                              didAutoEnd: false, sentence: nil)
}

enum PhaseResolver {
    /// The engine owns its own clock formatter rather than reaching into the
    /// design system, so Engine/ depends on Foundation alone and the numeric
    /// self-check can run without a UI.
    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    static func resolve(_ schedule: PhaseSchedule, now: Date) -> Replay {
        // A paused schedule is frozen at the moment it was paused, and the app
        // says plainly that it is not running.
        let effectiveNow = schedule.isPaused ? (schedule.pausedAt ?? now) : now

        let didAutoEnd = effectiveNow >= schedule.horizonEnd

        var crossings: [Replay.Crossing] = []
        for (i, phase) in schedule.phases.enumerated() {
            guard i > schedule.acknowledgedThrough else { continue }
            // A boundary is "crossed" once its phase has begun.
            if phase.startsAt <= effectiveNow && i > 0 {
                crossings.append(Replay.Crossing(index: i, kind: phase.kind,
                                                 at: phase.startsAt))
            }
        }

        var currentIndex: Int?
        for (i, phase) in schedule.phases.enumerated() where phase.contains(effectiveNow) {
            currentIndex = i
            break
        }

        var remaining: TimeInterval = 0
        var progress = 0.0
        var endsAt: Date?
        var kind: Phase.Kind?
        if let currentIndex {
            let phase = schedule.phases[currentIndex]
            remaining = max(0, phase.endsAt.timeIntervalSince(effectiveNow))
            let total = phase.duration
            progress = total > 0 ? min(max(1 - remaining / total, 0), 1) : 1
            endsAt = phase.endsAt
            kind = phase.kind
        }

        return Replay(crossings: crossings,
                      currentIndex: currentIndex,
                      currentKind: kind,
                      remaining: remaining,
                      progress: progress,
                      currentEndsAt: endsAt,
                      didAutoEnd: didAutoEnd,
                      sentence: sentence(for: crossings))
    }

    /// Only worth saying when more than one boundary went by unseen — a single
    /// boundary the user was present for needs no narration.
    static func sentence(for crossings: [Replay.Crossing]) -> String? {
        guard crossings.count > 1 else { return nil }
        let parts = crossings.map { crossing -> String in
            let time = clock.string(from: crossing.at)
            return crossing.kind == .rest ? "rest at \(time)" : "back to work at \(time)"
        }
        return "While you were away: " + parts.joined(separator: ", ") + "."
    }

    /// How many rest phases were actually completed, for the shift record and
    /// for the single celebration.
    static func restsTaken(in schedule: PhaseSchedule, upTo now: Date) -> Int {
        schedule.phases.filter { $0.kind == .rest && $0.endsAt <= now }.count
    }

    static func restsScheduled(in schedule: PhaseSchedule, upTo now: Date) -> Int {
        schedule.phases.filter { $0.kind == .rest && $0.startsAt <= now }.count
    }
}
