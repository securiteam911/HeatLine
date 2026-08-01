//
//  OpenMeteoClient.swift
//  Heat Line
//
//  Plain URLSession. No SDK, no third-party code.
//
//  WIND UNITS — the parameter that must never be dropped.
//
//  Open-Meteo returns wind in km/h by default. Feeding 7.2 (km/h) into the
//  globe model where 2.0 (m/s) belongs gives ΔTg = +5.33 instead of +11.01,
//  which reads WBGT about 1.14 °C too LOW — an error in the unsafe direction.
//  `wind_speed_unit=ms` is therefore not optional, and the response is
//  range-checked below as a second line of defence.
//

import Foundation

enum WeatherError: Error, Equatable {
    case offline
    case serviceUnavailable
    case noDataForLocation
    case decoding

    /// Each error class has its own written message. There is no generic
    /// "something went wrong" anywhere in this app.
    var message: String {
        switch self {
        case .offline:
            return "No connection. Enter temperature and humidity and I'll work from those."
        case .serviceUnavailable:
            return "Couldn't reach conditions. Enter temperature and humidity and I'll work from those."
        case .noDataForLocation:
            return "No conditions for this spot. Enter temperature and humidity instead."
        case .decoding:
            return "The conditions service sent something unexpected. Enter temperature and humidity instead."
        }
    }
}

struct OpenMeteoClient {
    var session: URLSession = .shared

    private struct Response: Decodable {
        struct Current: Decodable {
            let time: String
            let temperature_2m: Double?
            let relative_humidity_2m: Double?
            let wind_speed_10m: Double?
            let cloud_cover: Double?
        }
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]?
            let relative_humidity_2m: [Double?]?
            let wind_speed_10m: [Double?]?
            let cloud_cover: [Double?]?
        }
        let current: Current?
        let hourly: Hourly?
        let utc_offset_seconds: Int?
    }

    func fetch(latitude: Double, longitude: Double) async throws -> ConditionsBundle {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(format: "%.4f", latitude)),
            .init(name: "longitude", value: String(format: "%.4f", longitude)),
            .init(name: "current",
                  value: "temperature_2m,relative_humidity_2m,wind_speed_10m,cloud_cover"),
            .init(name: "hourly",
                  value: "temperature_2m,relative_humidity_2m,wind_speed_10m,cloud_cover"),
            // Not optional. See the header.
            .init(name: "wind_speed_unit", value: "ms"),
            .init(name: "temperature_unit", value: "celsius"),
            .init(name: "timeformat", value: "unixtime"),
            .init(name: "forecast_days", value: "2"),
        ]
        guard let url = components.url else { throw WeatherError.serviceUnavailable }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost,
                 .dataNotAllowed, .internationalRoamingOff:
                throw WeatherError.offline
            default:
                throw WeatherError.serviceUnavailable
            }
        } catch {
            throw WeatherError.serviceUnavailable
        }

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else { throw WeatherError.serviceUnavailable }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data)
        else { throw WeatherError.decoding }

        guard let current = decoded.current,
              let temperature = current.temperature_2m,
              let humidity = current.relative_humidity_2m
        else { throw WeatherError.noDataForLocation }

        // `timeformat=unixtime` makes `time` a number; it decodes as a string
        // only if the API changes shape, in which case fall back to now.
        let observedAt = Double(current.time).map { Date(timeIntervalSince1970: $0) } ?? Date()

        let wind = Self.validatedWindMS(current.wind_speed_10m)

        let conditions = Conditions(temperatureC: temperature,
                                    humidityPercent: humidity,
                                    windSpeedMS: wind,
                                    cloudCoverPercent: current.cloud_cover,
                                    observedAt: observedAt,
                                    source: .network)

        var hourly: [HourlyPoint] = []
        if let h = decoded.hourly {
            for (i, stamp) in h.time.enumerated() {
                guard let seconds = Double(stamp) else { continue }
                guard let t = h.temperature_2m?[safe: i] ?? nil,
                      let rh = h.relative_humidity_2m?[safe: i] ?? nil else { continue }
                hourly.append(HourlyPoint(
                    time: Date(timeIntervalSince1970: seconds),
                    temperatureC: t,
                    humidityPercent: rh,
                    windSpeedMS: Self.validatedWindMS(h.wind_speed_10m?[safe: i] ?? nil),
                    cloudCoverPercent: (h.cloud_cover?[safe: i] ?? nil) ?? 0))
            }
        }

        return ConditionsBundle(current: conditions,
                                hourly: hourly,
                                coordinate: Coordinate(latitude: latitude, longitude: longitude),
                                placeName: nil,
                                fetchedAt: Date())
    }

    /// Second line of defence on the units question. Surface wind above
    /// 60 m/s is a hurricane; anything that high means the API is answering in
    /// km/h despite the parameter, so convert rather than silently under-read
    /// the heat load.
    static func validatedWindMS(_ raw: Double?) -> Double {
        guard let raw, raw.isFinite, raw >= 0 else { return 0 }
        return raw > 60 ? raw / 3.6 : raw
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
