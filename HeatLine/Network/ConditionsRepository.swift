//
//  ConditionsRepository.swift
//  Heat Line
//
//  Cache-first, always. The network is a background refresh and never a gate:
//  no screen in this app waits on it, and the three rings stay live in every
//  offline state.
//
//  The last reading is retained however old, because an old reading carrying an
//  honest age is more useful than nothing — and the staleness ladder in the UI
//  is what stops it being presented as live.
//

import Foundation

actor ConditionsRepository {
    private let client = OpenMeteoClient()
    private var inFlight: [String: Task<ConditionsBundle, Error>] = [:]

    /// Current conditions go stale for refresh purposes after 20 minutes.
    static let currentTTL: TimeInterval = 20 * 60

    enum Outcome {
        case fresh(ConditionsBundle)
        case cached(ConditionsBundle)
        case failed(WeatherError, cached: ConditionsBundle?)
    }

    /// Synchronous cache read, so a screen can render before any await.
    nonisolated func cached(for coordinate: Coordinate) -> ConditionsBundle? {
        ConditionsCache.load(key: coordinate.cacheKey) ?? ConditionsCache.mostRecent()
    }

    nonisolated func anyCached() -> ConditionsBundle? { ConditionsCache.mostRecent() }

    func conditions(for coordinate: Coordinate, force: Bool = false) async -> Outcome {
        let key = coordinate.cacheKey
        let cached = ConditionsCache.load(key: key)

        if !force, let cached,
           Date().timeIntervalSince(cached.fetchedAt) < Self.currentTTL {
            return .cached(cached)
        }

        // Coalesce concurrent requests for the same place — a refresh tap while
        // a fetch is already running should not start a second one.
        let task: Task<ConditionsBundle, Error>
        if let existing = inFlight[key] {
            task = existing
        } else {
            task = Task { [client] in
                try await client.fetch(latitude: coordinate.latitude,
                                       longitude: coordinate.longitude)
            }
            inFlight[key] = task
        }

        do {
            var bundle = try await task.value
            inFlight[key] = nil
            bundle.placeName = cached?.placeName
            ConditionsCache.save(bundle, key: key)
            return .fresh(bundle)
        } catch {
            inFlight[key] = nil
            let weatherError = (error as? WeatherError) ?? .serviceUnavailable
            return .failed(weatherError, cached: cached ?? ConditionsCache.mostRecent())
        }
    }

    /// The day's hourly series, trimmed to the remainder of the local day.
    nonisolated func hourlyForToday(_ bundle: ConditionsBundle,
                                    now: Date = Date()) -> [HourlyPoint] {
        let cal = Calendar.current
        guard let end = cal.date(bySettingHour: 23, minute: 59, second: 59, of: now)
        else { return bundle.hourly }
        return bundle.hourly.filter { $0.time >= cal.startOfDay(for: now) && $0.time <= end }
    }
}
