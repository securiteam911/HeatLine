//
//  PhaseScheduleBuilder.swift
//  Heat Line
//
//  Builds the phase schedule forward from an absolute instant, and replans it
//  without ever touching the past.
//
//  `replan` is the function most likely to be got wrong. The naive version
//  rebuilds everything from `now`, which either discards completed phases —
//  losing the rests-taken tally the celebration depends on — or retroactively
//  rewrites the rest the user is currently standing in. Neither is acceptable:
//  silently changing a schedule under someone is worse than an out-of-date one.
//
//  So `replan` freezes every phase that has already ended AND the phase
//  containing `now`, and rebuilds only the tail.
//

import Foundation

enum PhaseScheduleBuilder {
    /// A session left running overnight ends itself rather than logging a
    /// 20-hour shift.
    static let autoEndAfter: TimeInterval = 14 * 3600

    static func build(from start: Date,
                      workMinutes: Int,
                      restMinutes: Int,
                      shiftID: UUID,
                      dialState: DialState,
                      readings: [Reading]) -> PhaseSchedule {
        let horizon = start.addingTimeInterval(autoEndAfter)
        let phases = phases(from: start, until: horizon,
                            workMinutes: workMinutes, restMinutes: restMinutes,
                            startingWith: .work)
        return PhaseSchedule(shiftID: shiftID,
                             anchoredAt: start,
                             horizonEnd: horizon,
                             workMinutes: workMinutes,
                             restMinutes: restMinutes,
                             phases: phases,
                             dialState: dialState,
                             readings: readings)
    }

    /// Rebuilds the tail only. The prefix — everything already ended, plus the
    /// phase in progress — is returned byte-identical.
    static func replan(_ schedule: PhaseSchedule,
                       at now: Date,
                       workMinutes: Int,
                       restMinutes: Int) -> PhaseSchedule {
        var updated = schedule
        updated.workMinutes = workMinutes
        updated.restMinutes = restMinutes

        // Freeze: everything that ended, plus the one containing `now`.
        var frozen: [Phase] = []
        for phase in schedule.phases {
            if phase.endsAt <= now || phase.contains(now) {
                frozen.append(phase)
            }
        }

        // If `now` is past every phase there is nothing sensible to extend.
        guard let last = frozen.last else {
            updated.phases = phases(from: now, until: schedule.horizonEnd,
                                    workMinutes: workMinutes, restMinutes: restMinutes,
                                    startingWith: .work)
            return updated
        }

        // The tail alternates from whatever the frozen phase was.
        let nextKind: Phase.Kind = last.kind == .work ? .rest : .work
        let tail = phases(from: last.endsAt, until: schedule.horizonEnd,
                          workMinutes: workMinutes, restMinutes: restMinutes,
                          startingWith: nextKind)
        updated.phases = frozen + tail
        return updated
    }

    /// Extends a schedule that has run out of phases before its horizon.
    static func phases(from start: Date,
                       until horizon: Date,
                       workMinutes: Int,
                       restMinutes: Int,
                       startingWith firstKind: Phase.Kind) -> [Phase] {
        // Defensive: a zero-length cycle would loop forever.
        let work = max(workMinutes, 1)
        let rest = max(restMinutes, 0)
        guard work + rest > 0 else { return [] }

        var result: [Phase] = []
        var cursor = start
        var kind = firstKind
        // 14 h of 1-minute cycles is the theoretical worst case; the bound
        // stops a malformed ratio from spinning.
        var guardCount = 0
        while cursor < horizon && guardCount < 512 {
            guardCount += 1
            let minutes = kind == .work ? work : rest
            if minutes == 0 { kind = kind == .work ? .rest : .work; continue }
            let end = min(cursor.addingTimeInterval(Double(minutes) * 60), horizon)
            result.append(Phase(kind: kind, startsAt: cursor, endsAt: end,
                                plannedMinutes: minutes))
            cursor = end
            kind = kind == .work ? .rest : .work
        }
        return result
    }
}
