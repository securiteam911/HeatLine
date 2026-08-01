//
//  Acclimatisation.swift
//  Heat Line
//
//  Acclimatisation is computed from logged exposure, not asserted. It selects
//  which half of the work/rest table the app reads from, which can move the
//  answer by 3 °C of WBGT — so it is never changed silently.
//

import Foundation

enum Acclimatisation {
    /// Days of progressive exposure needed, and the window it is judged over.
    static let window = 14
    static let daysRequired = 7
    /// Most people lose heat acclimatisation in about a week away from heat.
    static let lossAfterDays = 7

    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// Distinct calendar days with logged exposure in the trailing 14 days.
    static func exposureDayCount(_ dates: [Date], asOf now: Date) -> Int {
        let cal = calendar
        guard let cutoff = cal.date(byAdding: .day, value: -window, to: cal.startOfDay(for: now))
        else { return 0 }
        let days = dates.filter { $0 >= cutoff && $0 <= now }
            .map { cal.startOfDay(for: $0) }
        return Set(days).count
    }

    /// Acclimatised is not *selectable* until the user has actually built it —
    /// and, per the onboarding gate, not until the 7–14 day rule has been shown.
    static func isAcclimatisedSelectable(exposureDays dates: [Date],
                                         asOf now: Date,
                                         hasSeenRule: Bool) -> Bool {
        hasSeenRule && exposureDayCount(dates, asOf: now) >= daysRequired
    }

    /// The 14-day strip beneath the season chart — the visible evidence for a
    /// number that changes the maths elsewhere.
    static func strip(exposureDays dates: [Date], asOf now: Date) -> [Bool] {
        let cal = calendar
        let today = cal.startOfDay(for: now)
        let logged = Set(dates.map { cal.startOfDay(for: $0) })
        return (0..<window).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return logged.contains(day)
        }
    }

    /// After 7 days with no logged shift, prompt once — pre-selected, but
    /// confirmable. Never switched silently.
    static func shouldPromptRevert(state: AcclimatisationState,
                                   lastExposure: Date?,
                                   lastPromptedAt: Date?,
                                   asOf now: Date) -> Int? {
        guard state == .acclimatised else { return nil }
        guard let lastExposure else { return nil }
        let cal = calendar
        let days = cal.dateComponents([.day],
                                      from: cal.startOfDay(for: lastExposure),
                                      to: cal.startOfDay(for: now)).day ?? 0
        guard days >= lossAfterDays else { return nil }
        // Only once per gap: if the prompt already fired after the last
        // exposure, stay quiet.
        if let lastPromptedAt, lastPromptedAt > lastExposure { return nil }
        return days
    }

    static func revertPrompt(days: Int) -> String {
        "You've been out of the heat for \(days) days. Most people lose heat "
        + "acclimatisation in about a week — switch back to unacclimatised?"
    }
}
