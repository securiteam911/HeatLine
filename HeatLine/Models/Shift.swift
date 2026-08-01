//
//  Shift.swift
//  Heat Line
//
//  The phase schedule is anchored to absolute `Date`s. It is never a tick
//  counter, never an accumulated elapsed time, and never derived from how long
//  a view has been on screen — a timer that dies with the screen is the known
//  failure mode this whole app is built to avoid.
//

import Foundation

struct Phase: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case work, rest

        var name: String { self == .work ? "work" : "rest" }
    }

    var id: UUID = UUID()
    var kind: Kind
    var startsAt: Date
    var endsAt: Date
    var completed: Bool = false
    /// What this phase was scheduled as, so a mid-session change can say
    /// "this rest is now 40 minutes" rather than silently differing.
    var plannedMinutes: Int

    var duration: TimeInterval { endsAt.timeIntervalSince(startsAt) }
    func contains(_ date: Date) -> Bool { date >= startsAt && date < endsAt }

    init(id: UUID = UUID(), kind: Kind, startsAt: Date, endsAt: Date,
         completed: Bool = false, plannedMinutes: Int) {
        self.id = id
        self.kind = kind
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.completed = completed
        self.plannedMinutes = plannedMinutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .work
        startsAt = try c.decodeIfPresent(Date.self, forKey: .startsAt) ?? Date()
        endsAt = try c.decodeIfPresent(Date.self, forKey: .endsAt) ?? Date()
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false
        plannedMinutes = try c.decodeIfPresent(Int.self, forKey: .plannedMinutes)
            ?? Int(endsAt.timeIntervalSince(startsAt) / 60)
    }
}

/// A drink taken, or planned.
struct FluidTick: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var takenAt: Date
    var millilitres: Double
}

struct PhaseSchedule: Codable, Equatable {
    var shiftID: UUID
    var anchoredAt: Date
    /// Sessions end automatically after 14 hours rather than logging a
    /// 20-hour shift because someone forgot to stop it.
    var horizonEnd: Date
    var workMinutes: Int
    var restMinutes: Int
    var phases: [Phase]
    /// The last phase index the UI has already announced. Boundaries crossed
    /// while the screen was off are replayed from here, in order.
    var acknowledgedThrough: Int
    var endedAutomatically: Bool
    var isPaused: Bool
    var pausedAt: Date?
    var fluidTicks: [FluidTick]
    var dialState: DialState
    var readings: [Reading]

    init(shiftID: UUID, anchoredAt: Date, horizonEnd: Date,
         workMinutes: Int, restMinutes: Int, phases: [Phase],
         acknowledgedThrough: Int = -1, endedAutomatically: Bool = false,
         isPaused: Bool = false, pausedAt: Date? = nil,
         fluidTicks: [FluidTick] = [], dialState: DialState = DialState(),
         readings: [Reading] = []) {
        self.shiftID = shiftID
        self.anchoredAt = anchoredAt
        self.horizonEnd = horizonEnd
        self.workMinutes = workMinutes
        self.restMinutes = restMinutes
        self.phases = phases
        self.acknowledgedThrough = acknowledgedThrough
        self.endedAutomatically = endedAutomatically
        self.isPaused = isPaused
        self.pausedAt = pausedAt
        self.fluidTicks = fluidTicks
        self.dialState = dialState
        self.readings = readings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shiftID = try c.decodeIfPresent(UUID.self, forKey: .shiftID) ?? UUID()
        anchoredAt = try c.decodeIfPresent(Date.self, forKey: .anchoredAt) ?? Date()
        horizonEnd = try c.decodeIfPresent(Date.self, forKey: .horizonEnd)
            ?? anchoredAt.addingTimeInterval(14 * 3600)
        workMinutes = try c.decodeIfPresent(Int.self, forKey: .workMinutes) ?? 40
        restMinutes = try c.decodeIfPresent(Int.self, forKey: .restMinutes) ?? 20
        phases = try c.decodeIfPresent([Phase].self, forKey: .phases) ?? []
        acknowledgedThrough = try c.decodeIfPresent(Int.self, forKey: .acknowledgedThrough) ?? -1
        endedAutomatically = try c.decodeIfPresent(Bool.self, forKey: .endedAutomatically) ?? false
        isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        pausedAt = try c.decodeIfPresent(Date.self, forKey: .pausedAt)
        fluidTicks = try c.decodeIfPresent([FluidTick].self, forKey: .fluidTicks) ?? []
        dialState = try c.decodeIfPresent(DialState.self, forKey: .dialState) ?? DialState()
        readings = try c.decodeIfPresent([Reading].self, forKey: .readings) ?? []
    }

    var totalFluidMl: Double { fluidTicks.reduce(0) { $0 + $1.millilitres } }
}

/// A completed shift, as it appears in the log.
struct Shift: Codable, Identifiable, Equatable {
    var id: UUID
    var startedAt: Date
    var endedAt: Date
    var phases: [Phase]
    var readings: [Reading]
    var dialState: DialState
    var acclimatisation: AcclimatisationState
    var fluidLoggedMl: Double
    var fluidPrescribedMl: Double
    var restsTaken: Int
    var restsScheduled: Int
    var note: String
    var endedAutomatically: Bool
    /// True when the shift never ran a cycle — logged, not run.
    var loggedOnly: Bool

    init(id: UUID = UUID(), startedAt: Date, endedAt: Date, phases: [Phase] = [],
         readings: [Reading] = [], dialState: DialState = DialState(),
         acclimatisation: AcclimatisationState = .unacclimatised,
         fluidLoggedMl: Double = 0, fluidPrescribedMl: Double = 0,
         restsTaken: Int = 0, restsScheduled: Int = 0, note: String = "",
         endedAutomatically: Bool = false, loggedOnly: Bool = false) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.phases = phases
        self.readings = readings
        self.dialState = dialState
        self.acclimatisation = acclimatisation
        self.fluidLoggedMl = fluidLoggedMl
        self.fluidPrescribedMl = fluidPrescribedMl
        self.restsTaken = restsTaken
        self.restsScheduled = restsScheduled
        self.note = note
        self.endedAutomatically = endedAutomatically
        self.loggedOnly = loggedOnly
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt) ?? startedAt
        phases = try c.decodeIfPresent([Phase].self, forKey: .phases) ?? []
        readings = try c.decodeIfPresent([Reading].self, forKey: .readings) ?? []
        dialState = try c.decodeIfPresent(DialState.self, forKey: .dialState) ?? DialState()
        acclimatisation = try c.decodeIfPresent(AcclimatisationState.self,
                                                forKey: .acclimatisation) ?? .unacclimatised
        fluidLoggedMl = try c.decodeIfPresent(Double.self, forKey: .fluidLoggedMl) ?? 0
        fluidPrescribedMl = try c.decodeIfPresent(Double.self, forKey: .fluidPrescribedMl) ?? 0
        restsTaken = try c.decodeIfPresent(Int.self, forKey: .restsTaken) ?? 0
        restsScheduled = try c.decodeIfPresent(Int.self, forKey: .restsScheduled) ?? 0
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        endedAutomatically = try c.decodeIfPresent(Bool.self, forKey: .endedAutomatically) ?? false
        loggedOnly = try c.decodeIfPresent(Bool.self, forKey: .loggedOnly) ?? false
    }

    var workedSeconds: TimeInterval {
        phases.filter { $0.kind == .work && $0.completed }.reduce(0) { $0 + $1.duration }
    }
    var restedSeconds: TimeInterval {
        phases.filter { $0.kind == .rest && $0.completed }.reduce(0) { $0 + $1.duration }
    }
    /// Hours the season chart draws as bar height.
    ///
    /// Falls back to the shift's elapsed span when no work phase completed — a
    /// shift that was logged rather than run still occupied real time in the
    /// heat, and collapsing it to a zero-height mark would hide it from the one
    /// screen that exists to show it.
    var workedHours: Double {
        let worked = workedSeconds
        if worked > 0 { return worked / 3600 }
        return max(0, endedAt.timeIntervalSince(startedAt)) / 3600
    }

    var peakAdjustedWBGT: Double? {
        readings.map(\.adjustedWBGT).max()
    }

    /// A shift whose readings were all estimates gets an open mark on the
    /// season chart, never a filled one — estimates are never silently mixed
    /// with measured readings.
    var isEstimate: Bool {
        readings.isEmpty || readings.allSatisfy(\.isEstimate)
    }

    /// The single, restrained celebration fires only for this — every rest
    /// taken as scheduled. Never for hours worked.
    var allRestsTaken: Bool {
        restsScheduled > 0 && restsTaken >= restsScheduled
    }
}
