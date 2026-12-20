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
        // Ortsnamen wie „IKEA Fürth“ findet die Ortssuche besser
        if let hit = await search(address, near: nil).first {
            let c = CLLocationCoordinate2D(latitude: hit.lat, longitude: hit.lon)
            placeCache[key] = c
            return c
        }
        return nil
    }

    /// Nürnberg, falls noch keine Zuhause-Adresse eingetragen ist.
    static let fallbackHome = CLLocationCoordinate2D(latitude: 49.4521, longitude: 11.0767)

    func homeCoordinate(_ home: String?) async -> CLLocationCoordinate2D {
        if let home, !home.trimmingCharacters(in: .whitespaces).isEmpty, let c = await coordinate(for: home) { return c }
        return TravelService.fallbackHome
    }

    /// Orte suchen (Apple Karten), nach Entfernung sortiert.
    func search(_ query: String, near: CLLocationCoordinate2D?, radiusKm: Double = 30, limit: Int = 8) async -> [PlaceHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        req.resultTypes = [.pointOfInterest, .address]
        if let near {
            req.region = MKCoordinateRegion(center: near, latitudinalMeters: radiusKm * 1000, longitudinalMeters: radiusKm * 1000)
        }
        do {
            let resp = try await MKLocalSearch(request: req).start()
            var hits: [PlaceHit] = resp.mapItems.map { item in
                let c = item.placemark.coordinate
                var h = PlaceHit(name: item.name ?? q, address: item.placemark.title ?? "", lat: c.latitude, lon: c.longitude)
                if let near {
                    h.km = CLLocation(latitude: c.latitude, longitude: c.longitude)
                        .distance(from: CLLocation(latitude: near.latitude, longitude: near.longitude)) / 1000
                }
                return h
            }
            if near != nil {
                hits = hits.filter { ($0.km ?? 0) <= radiusKm }
                hits.sort { ($0.km ?? 0) < ($1.km ?? 0) }
            }
            return Array(hits.prefix(limit))
        } catch {
            return []
        }
    }

    /// Fahrzeit zwischen zwei Punkten, mit Verkehr. from = nil heißt aktueller Standort.
    func driveMinutes(from: CLLocationCoordinate2D?, to: CLLocationCoordinate2D, departure: Date) async -> Int? {
        let req = MKDirections.Request()
        if let from {
            req.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        } else if locationAllowed {
            req.source = MKMapItem.forCurrentLocation()
        } else {
            return nil
        }
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        req.transportType = .automobile
        req.departureDate = max(departure, Date())
        do {
            let resp = try await MKDirections(request: req).calculateETA()
            return Int((resp.expectedTravelTime / 60).rounded(.up))
        } catch {
            return nil
        }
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

/// Ein gefundener Ort.
struct PlaceHit: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var address: String
    var lat: Double
    var lon: Double
    var km: Double? = nil

    var distanceText: String? {
        guard let km else { return nil }
        return km < 1 ? "\(Int((km * 1000).rounded() / 50) * 50) m" : String(format: "%.1f km", km).replacingOccurrences(of: ".", with: ",")
    }

    var mapsURL: URL? {
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: name), URLQueryItem(name: "ll", value: "\(lat),\(lon)")]
        return c?.url
    }
}
