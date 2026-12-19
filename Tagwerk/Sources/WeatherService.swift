import Foundation
import Observation

/// Eine Stunde Wettervorhersage.
struct WeatherHour: Codable, Hashable {
    var time: Date
    var temp: Double
    var feels: Double
    var rainProb: Int
    var precip: Double
    var code: Int
    var wind: Double
}

/// Zusammengefasstes Wetter für ein Zeitfenster.
struct WeatherSummary: Hashable {
    var temp: Double
    /// Gefühlt, das Kälteste im Fenster
    var feels: Double
    var rainProb: Int
    var precip: Double
    var code: Int
    var wind: Double

    var rainy: Bool { rainProb >= 50 || precip >= 0.3 || WeatherText.isRain(code) }
    var snowy: Bool { WeatherText.isSnow(code) }
    var text: String { WeatherText.text(code) }
    var symbol: String { WeatherText.symbol(code) }
    var tempText: String { "\(Int(temp.rounded()))°" }
    var feelsText: String { "gefühlt \(Int(feels.rounded()))°" }
}

enum WeatherText {
    static func isRain(_ c: Int) -> Bool { (51...67).contains(c) || (80...82).contains(c) || c >= 95 }
    static func isSnow(_ c: Int) -> Bool { (71...77).contains(c) || (85...86).contains(c) }

    static func text(_ c: Int) -> String {
        switch c {
        case 0: return "Klar"
        case 1: return "Überwiegend klar"
        case 2: return "Teils bewölkt"
        case 3: return "Bewölkt"
        case 45, 48: return "Nebel"
        case 51...55: return "Nieselregen"
        case 56, 57: return "Gefrierender Niesel, glatt"
        case 61...65: return "Regen"
        case 66, 67: return "Gefrierender Regen, glatt"
        case 71...75: return "Schnee"
        case 77: return "Schneegriesel"
        case 80...82: return "Regenschauer"
        case 85, 86: return "Schneeschauer"
        case 95...99: return "Gewitter"
        default: return "Wechselhaft"
        }
    }

    static func symbol(_ c: Int) -> String {
        switch c {
        case 0, 1: return "sun.max.fill"
        case 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    /// Je höher, desto ungemütlicher. Für „schlimmstes Wetter im Fenster“.
    static func severity(_ c: Int) -> Int {
        if c >= 95 { return 9 }
        if (66...67).contains(c) || (56...57).contains(c) { return 8 }
        if isSnow(c) { return 7 }
        if (61...65).contains(c) || (80...82).contains(c) { return 6 }
        if (51...55).contains(c) { return 5 }
        if c == 45 || c == 48 { return 4 }
        return min(c, 3)
    }
}

/// Wetter von Open-Meteo: kostenlos, ohne Konto und Schlüssel.
/// Ort: deine Zuhause-Adresse, sonst Nürnberg.
@Observable
@MainActor
final class WeatherService {
    static let shared = WeatherService()

    var hours: [WeatherHour] = []
    var updated: Date? = nil
    var loading = false
    var failed = false

    private let storeKey = "weatherHours"

    init() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode([WeatherHour].self, from: data) {
            hours = saved
            updated = UserDefaults.standard.object(forKey: storeKey + "At") as? Date
        }
    }

    /// Höchstens alle 30 Minuten neu laden, außer force.
    func refresh(force: Bool = false) async {
        if !force, let u = updated, Date().timeIntervalSince(u) < 1800, !hours.isEmpty { return }
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let c = await TravelService.shared.homeCoordinate(Store.shared.settings.homeAddress)
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", c.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", c.longitude)),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,wind_speed_10m"),
            URLQueryItem(name: "timezone", value: "Europe/Berlin"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh")
        ]
        guard let url = comps.url else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { failed = true; return }
            let om = try JSONDecoder().decode(OMResponse.self, from: data)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Europe/Berlin")
            f.dateFormat = "yyyy-MM-dd'T'HH:mm"
            let h = om.hourly
            var list: [WeatherHour] = []
            for (i, s) in h.time.enumerated() {
                guard let d = f.date(from: s), let t = h.temperature_2m[safe: i] ?? nil else { continue }
                list.append(WeatherHour(time: d, temp: t,
                                        feels: (h.apparent_temperature[safe: i] ?? nil) ?? t,
                                        rainProb: (h.precipitation_probability?[safe: i] ?? nil) ?? 0,
                                        precip: (h.precipitation[safe: i] ?? nil) ?? 0,
                                        code: (h.weather_code[safe: i] ?? nil) ?? 3,
                                        wind: (h.wind_speed_10m[safe: i] ?? nil) ?? 0))
            }
            guard !list.isEmpty else { failed = true; return }
            hours = list
            updated = Date()
            failed = false
            if let data = try? JSONEncoder().encode(list) {
                UserDefaults.standard.set(data, forKey: storeKey)
                UserDefaults.standard.set(updated, forKey: storeKey + "At")
            }
        } catch {
            failed = true
        }
    }

    /// Wetter von from bis to (Minuten des Tages) an einem Tag.
    func summary(_ day: Date, from: Int, to: Int) -> WeatherSummary? {
        guard let start = Calendar.german.date(byAdding: .minute, value: from, to: day),
              let end = Calendar.german.date(byAdding: .minute, value: max(to, from + 60), to: day) else { return nil }
        let list = hours.filter { $0.time >= start.addingTimeInterval(-3599) && $0.time < end }
        guard let first = list.first else { return nil }
        let worst = list.max { WeatherText.severity($0.code) < WeatherText.severity($1.code) } ?? first
        return WeatherSummary(temp: first.temp,
                              feels: list.map(\.feels).min() ?? first.feels,
                              rainProb: list.map(\.rainProb).max() ?? 0,
                              precip: list.map(\.precip).max() ?? 0,
                              code: worst.code,
                              wind: list.map(\.wind).max() ?? 0)
    }

    /// Die nächsten zwei Stunden.
    var now: WeatherSummary? {
        let cal = Calendar.german
        let d = Date()
        let m = TimeFmt.minuteOfDay(d)
        return summary(cal.startOfDay(for: d), from: m, to: m + 120)
    }
}

private struct OMResponse: Decodable {
    struct Hourly: Decodable {
        var time: [String]
        var temperature_2m: [Double?]
        var apparent_temperature: [Double?]
        var precipitation_probability: [Int?]?
        var precipitation: [Double?]
        var weather_code: [Int?]
        var wind_speed_10m: [Double?]
    }
    var hourly: Hourly
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
