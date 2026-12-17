import Foundation
import MapKit
import CoreLocation

/// Fahrzeit mit Verkehr über Apple Karten.
@MainActor
final class TravelService: NSObject, CLLocationManagerDelegate {
    static let shared = TravelService()
    private let geocoder = CLGeocoder()
    private var placeCache: [String: CLLocationCoordinate2D] = [:]
    private let manager = CLLocationManager()
    private var authCont: CheckedContinuation<Void, Never>? = nil

    var locationAllowed: Bool {
        let s = manager.authorizationStatus
        return s == .authorizedWhenInUse || s == .authorizedAlways
    }

    func requestLocation() async {
        guard manager.authorizationStatus == .notDetermined else { return }
        manager.delegate = self
        await withCheckedContinuation { c in
            authCont = c
            manager.requestWhenInUseAuthorization()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if manager.authorizationStatus != .notDetermined {
                self.authCont?.resume()
                self.authCont = nil
            }
        }
    }

    func coordinate(for address: String) async -> CLLocationCoordinate2D? {
        let key = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let c = placeCache[key] { return c }
        do {
            let marks = try await geocoder.geocodeAddressString(address)
            if let c = marks.first?.location?.coordinate {
                placeCache[key] = c
                return c
            }
        } catch {}
        return nil
    }

    /// Fahrzeit in Minuten (aufgerundet), mit Verkehr zur geplanten Abfahrt.
    /// Start: aktueller Standort (wenn erlaubt und gewünscht), sonst Zuhause-Adresse.
    func driveMinutes(to address: String, from home: String?, useLocation: Bool, departure: Date) async -> Int? {
        guard let dest = await coordinate(for: address) else { return nil }
        let req = MKDirections.Request()
        if useLocation && locationAllowed {
            req.source = MKMapItem.forCurrentLocation()
        } else if let home, let src = await coordinate(for: home) {
            req.source = MKMapItem(placemark: MKPlacemark(coordinate: src))
        } else {
            return nil
        }
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: dest))
        req.transportType = .automobile
        req.departureDate = max(departure, Date())
        do {
            let resp = try await MKDirections(request: req).calculateETA()
            return Int((resp.expectedTravelTime / 60).rounded(.up))
        } catch {
            return nil
        }
    }

    /// Prüft eine Adresse und gibt einen lesbaren Namen zurück.
    func check(_ address: String) async -> String? {
        do {
            let marks = try await geocoder.geocodeAddressString(address)
            guard let p = marks.first else { return nil }
            let parts = [p.name, p.locality].compactMap { $0 }
            return parts.isEmpty ? address : parts.joined(separator: ", ")
        } catch {
            return nil
        }
    }
}
