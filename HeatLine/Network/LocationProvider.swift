//
//  LocationProvider.swift
//  Heat Line
//
//  Permission is requested in context — on the Dial, the first time the user
//  asks for a reading — and never at launch or during onboarding.
//
//  Declining is a designed path, not a failure: manual entry produces a
//  complete result, labelled as a shade estimate because without coordinates
//  there is no sun load to include.
//

import Foundation
import CoreLocation
import Combine

@MainActor
final class LocationProvider: NSObject, ObservableObject {
    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var coordinate: Coordinate?
    @Published private(set) var placeName: String?
    @Published private(set) var isResolving = false

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var continuations: [CheckedContinuation<Coordinate?, Never>] = []

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    var isAuthorised: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    /// Asks for permission if it has never been asked, then resolves a fix.
    /// Returns nil when permission is refused or no fix arrives — the caller
    /// falls back to manual entry, which is a first-class path.
    func requestFix() async -> Coordinate? {
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
            // The delegate resumes the continuation once the user answers.
            return await withCheckedContinuation { continuation in
                continuations.append(continuation)
            }
        }
        guard isAuthorised else { return nil }
        return await resolve()
    }

    private func resolve() async -> Coordinate? {
        isResolving = true
        defer { isResolving = false }
        manager.requestLocation()
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    private func finish(_ coordinate: Coordinate?) {
        let waiting = continuations
        continuations = []
        waiting.forEach { $0.resume(returning: coordinate) }
    }

    private func reverseGeocode(_ location: CLLocation) {
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let self else { return }
            let name = placemarks?.first?.locality
                ?? placemarks?.first?.subAdministrativeArea
                ?? placemarks?.first?.administrativeArea
            Task { @MainActor in self.placeName = name }
        }
    }
}

extension LocationProvider: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            case .denied, .restricted:
                self.finish(nil)
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let coordinate = Coordinate(latitude: location.coordinate.latitude,
                                    longitude: location.coordinate.longitude)
        Task { @MainActor in
            self.coordinate = coordinate
            self.reverseGeocode(location)
            self.finish(coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
