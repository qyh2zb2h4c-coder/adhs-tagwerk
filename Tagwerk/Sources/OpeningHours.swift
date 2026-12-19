import Foundation
import CoreLocation

// MARK: - Feiertage (Bayern, Raum Nürnberg)

enum Holidays {
    /// Gesetzliche Feiertage in Nürnberg/Fürth. Mariä Himmelfahrt gilt dort nicht.
    static func name(_ date: Date) -> String? {
        let cal = Calendar.german
        let c = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        switch (m, d) {
        case (1, 1): return "Neujahr"
        case (1, 6): return "Heilige Drei Könige"
        case (5, 1): return "Tag der Arbeit"
        case (10, 3): return "Tag der Deutschen Einheit"
        case (11, 1): return "Allerheiligen"
        case (12, 25): return "1. Weihnachtstag"
        case (12, 26): return "2. Weihnachtstag"
        default: break
        }
        guard let easter = easterSunday(y) else { return nil }
        let day = cal.startOfDay(for: date)
        let diff = cal.dateComponents([.day], from: easter, to: day).day ?? 999
        switch diff {
        case -2: return "Karfreitag"
        case 0: return "Ostersonntag"
        case 1: return "Ostermontag"
        case 39: return "Christi Himmelfahrt"
        case 49: return "Pfingstsonntag"
        case 50: return "Pfingstmontag"
        case 60: return "Fronleichnam"
        default: return nil
        }
    }

    /// Tage, an denen viele Läden früher schließen.
    static func shortDay(_ date: Date) -> String? {
        let c = Calendar.german.dateComponents([.month, .day], from: date)
        if c.month == 12 && c.day == 24 { return "Heiligabend" }
        if c.month == 12 && c.day == 31 { return "Silvester" }
        return nil
    }

    static func easterSunday(_ y: Int) -> Date? {
        let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31, day = ((h + l - 7 * m + 114) % 31) + 1
        return Calendar.german.date(from: DateComponents(year: y, month: month, day: day))
    }
}

// MARK: - Öffnungszeiten

/// Öffnungszeiten pro Wochentag (1 = Mo … 7 = So, 8 = Feiertag).
struct OpeningHours: Hashable {
    var days: [Int: [ClosedRange<Int>]] = [:]
    /// Für diese Tage gibt es eine Angabe (auch „zu“)
    var known: Set<Int> = []
    /// Gilt nur für genau diese Daten (Google: Sonderöffnungszeiten), Schlüssel dayKey
    var dates: [String: [ClosedRange<Int>]] = [:]
    var uncertain = false
    var source: String = "OpenStreetMap"

    static func weekdayIndex(_ date: Date) -> Int {
        let wd = Calendar.german.component(.weekday, from: date) // 1 = So
        return wd == 1 ? 7 : wd - 1
    }

    enum State: Equatable {
        case open(until: Int)
        case closed(opensAt: Int?)
        case holiday(String)
        case unknown
    }

    func state(_ day: Date, minute m: Int) -> State {
        let key = TimeFmt.dayKey(day)
        var spans: [ClosedRange<Int>]
        if let special = dates[key] {
            spans = special
        } else if let h = Holidays.name(day) {
            guard known.contains(8) else { return .holiday(h) }
            spans = days[8] ?? []
        } else {
            let wd = OpeningHours.weekdayIndex(day)
            spans = days[wd] ?? []
        }
        if let s = spans.first(where: { $0.contains(m) && m < $0.upperBound }) { return .open(until: s.upperBound) }
        let later = spans.map(\.lowerBound).filter { $0 > m }.min()
        return .closed(opensAt: later)
    }

    /// Lesbarer Satz für die Ankunft zu dieser Zeit, und ob es passt.
    func check(_ day: Date, arrive: Int, stay: Int) -> (text: String, ok: Bool?) {
        let st = state(day, minute: arrive)
        var short = ""
        if let s = Holidays.shortDay(day), dates[TimeFmt.dayKey(day)] == nil { short = " \(s): Viele Läden schließen früher, bitte prüfen." }
        switch st {
        case .open(let until):
            if until < arrive + stay {
                return ("Schließt schon \(TimeFmt.hm(until)), du bist \(TimeFmt.hm(arrive)) da. Knapp." + short, false)
            }
            return ("Offen bis \(TimeFmt.hm(until)).\(short)", short.isEmpty ? true : nil)
        case .closed(let opens):
            if let o = opens { return ("Um \(TimeFmt.hm(arrive)) noch zu, öffnet \(TimeFmt.hm(o)).", false) }
            return ("An dem Tag geschlossen.", false)
        case .holiday(let name):
            return ("\(name): meist geschlossen, bitte prüfen.", nil)
        case .unknown:
            return ("Öffnungszeiten unbekannt, bitte kurz prüfen.", nil)
        }
    }

    // MARK: OpenStreetMap-Format, z. B. „Mo-Fr 09:00-20:00; Sa 09:00-18:00; PH off“

    private static let dayNames = ["mo": 1, "tu": 2, "we": 3, "th": 4, "fr": 5, "sa": 6, "su": 7, "ph": 8]

    static func parseOSM(_ raw: String) -> OpeningHours? {
        var oh = OpeningHours()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text == "24/7" {
            for d in 1...8 { oh.days[d] = [0...1440]; oh.known.insert(d) }
            return oh
        }
        var rules: [String] = []
        for part in Rx.split(";|\\|\\|", text) {
            rules += Rx.split("(?<=\\d|off|closed),\\s*(?=(?:Mo|Tu|We|Th|Fr|Sa|Su|PH)\\b)", part)
        }
        for r0 in rules {
            let r = r0.trimmingCharacters(in: .whitespaces)
            if r.isEmpty { continue }
            if Rx.test("\\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec|week|easter|sunrise|sunset|sh)\\b|\\[", r) {
                oh.uncertain = true
                continue
            }
            guard let m = Rx.match("^((?:(?:mo|tu|we|th|fr|sa|su|ph)(?:\\s*-\\s*(?:mo|tu|we|th|fr|sa|su))?\\s*,?\\s*)*)(.*)$", in: r) else { continue }
            var set = Set<Int>()
            let sel = m[1].trimmingCharacters(in: .whitespaces)
            if sel.isEmpty {
                set = Set(1...7)
            } else {
                for tok in Rx.split("\\s*,\\s*", sel) where !tok.isEmpty {
                    let ends = Rx.split("\\s*-\\s*", tok.lowercased()).map { $0.trimmingCharacters(in: .whitespaces) }
                    guard let a = dayNames[ends[0]] else { continue }
                    if ends.count > 1, let b = dayNames[ends[1]] {
                        var x = a
                        for _ in 0..<7 { set.insert(x); if x == b { break }; x = x % 7 + 1 }
                    } else {
                        set.insert(a)
                    }
                }
            }
            let rest = m[2].lowercased()
            var spans: [ClosedRange<Int>] = []
            if !Rx.test("\\b(off|closed)\\b", rest) {
                for t in Rx.all("(\\d{1,2}):(\\d{2})\\s*-\\s*(\\d{1,2}):(\\d{2})", in: rest) {
                    guard let h1 = Int(t[1]), let m1 = Int(t[2]), let h2 = Int(t[3]), let m2 = Int(t[4]) else { continue }
                    let s = h1 * 60 + m1
                    var e = h2 * 60 + m2
                    if e <= s { e = 1440 }
                    spans.append(s...min(e, 1440))
                }
                if spans.isEmpty { oh.uncertain = true; continue }
            }
            for d in set {
                oh.days[d] = spans
                oh.known.insert(d)
            }
        }
        return oh.known.isEmpty ? nil : oh
    }
}

// MARK: - Laden

/// Holt Öffnungszeiten: mit eigenem Google-Schlüssel von Google, sonst aus OpenStreetMap.
@MainActor
final class OpeningHoursService {
    static let shared = OpeningHoursService()
    private var cache: [String: OpeningHours?] = [:]

    func hours(name: String, lat: Double, lon: Double) async -> OpeningHours? {
        let key = "\(name.lowercased())|\(String(format: "%.4f,%.4f", lat, lon))"
        if let c = cache[key] { return c }
        var result: OpeningHours? = nil
        if let g = Store.shared.settings.googleKey?.trimmingCharacters(in: .whitespaces), !g.isEmpty {
            result = await google(name: name, lat: lat, lon: lon, key: g)
        }
        if result == nil { result = await osm(name: name, lat: lat, lon: lon) }
        cache[key] = result
        return result
    }

    private func osm(name: String, lat: Double, lon: Double) async -> OpeningHours? {
        let q = "[out:json][timeout:20];nwr(around:250,\(lat),\(lon))[\"opening_hours\"];out tags center 40;"
        guard let url = URL(string: "https://overpass-api.de/api/interpreter") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("Tagwerk-iOS", forHTTPHeaderField: "User-Agent")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        req.httpBody = ("data=" + (q.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")).data(using: .utf8)
        req.timeoutInterval = 25
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONDecoder().decode(OverpassResponse.self, from: data) else { return nil }
        let here = CLLocation(latitude: lat, longitude: lon)
        let want = OpeningHoursService.norm(name)
        var best: (Double, String)? = nil
        for el in json.elements {
            guard let oh = el.tags?["opening_hours"] else { continue }
            let elat = el.lat ?? el.center?.lat, elon = el.lon ?? el.center?.lon
            guard let elat, let elon else { continue }
            let dist = CLLocation(latitude: elat, longitude: elon).distance(from: here)
            let n = OpeningHoursService.norm(el.tags?["name"] ?? el.tags?["brand"] ?? "")
            let match = !n.isEmpty && !want.isEmpty && (n.contains(want) || want.contains(n)
                || OpeningHoursService.firstWord(n) == OpeningHoursService.firstWord(want))
            // Name passt: bis 250 m. Ohne Namen nur, wenn ganz nah.
            let score = match ? dist : (dist < 40 ? dist + 1000 : nil)
            if let score, best == nil || score < best!.0 { best = (score, oh) }
        }
        guard let raw = best?.1 else { return nil }
        return OpeningHours.parseOSM(raw)
    }

    private func google(name: String, lat: Double, lon: Double, key: String) async -> OpeningHours? {
        guard let url = URL(string: "https://places.googleapis.com/v1/places:searchText") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "X-Goog-Api-Key")
        req.setValue("places.displayName,places.currentOpeningHours,places.regularOpeningHours", forHTTPHeaderField: "X-Goog-FieldMask")
        let body: [String: Any] = [
            "textQuery": name,
            "languageCode": "de",
            "maxResultCount": 1,
            "locationBias": ["circle": ["center": ["latitude": lat, "longitude": lon], "radius": 300.0]]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 20
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONDecoder().decode(GoogleResponse.self, from: data),
              let place = json.places?.first else { return nil }
        guard let regular = place.regularOpeningHours ?? place.currentOpeningHours else { return nil }
        var oh = OpeningHours()
        oh.source = "Google"
        // Google: 0 = Sonntag
        for d in 1...7 { oh.known.insert(d) }
        for p in regular.periods ?? [] {
            guard let o = p.open else { continue }
            let d = o.day == 0 ? 7 : o.day
            let s = o.hour * 60 + (o.minute ?? 0)
            var e = p.close.map { $0.hour * 60 + ($0.minute ?? 0) } ?? 1440
            if p.close == nil { for x in 1...8 { oh.days[x] = [0...1440] }; oh.known.insert(8); continue }
            if let c = p.close, c.day != o.day || e <= s { e = 1440 }
            oh.days[d, default: []].append(s...e)
        }
        // Sonderzeiten (Feiertage) der nächsten Tage
        for p in place.currentOpeningHours?.periods ?? [] {
            guard let o = p.open, let date = o.date else { continue }
            let k = String(format: "%04d-%02d-%02d", date.year, date.month, date.day)
            let s = o.hour * 60 + (o.minute ?? 0)
            var e = p.close.map { $0.hour * 60 + ($0.minute ?? 0) } ?? 1440
            if e <= s { e = 1440 }
            oh.dates[k, default: []].append(s...e)
        }
        // Tage der aktuellen Woche ohne Zeiten sind dort geschlossen (z. B. Feiertag)
        if let cur = place.currentOpeningHours {
            let open = Set((cur.periods ?? []).compactMap { $0.open?.date }.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) })
            if !open.isEmpty {
                let today = Calendar.german.startOfDay(for: Date())
                for i in 0..<7 {
                    guard let d = Calendar.german.date(byAdding: .day, value: i, to: today) else { continue }
                    let k = TimeFmt.dayKey(d)
                    if !open.contains(k) { oh.dates[k] = [] }
                }
            }
        }
        return oh
    }

    static func norm(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "ss", with: "s")
            .filter { $0.isLetter || $0 == " " }
            .trimmingCharacters(in: .whitespaces)
    }

    static func firstWord(_ s: String) -> String {
        let w = s.split(separator: " ").first.map(String.init) ?? s
        return w.count >= 4 ? w : "\u{0}" + w
    }
}

private struct OverpassResponse: Decodable {
    struct Center: Decodable { var lat: Double; var lon: Double }
    struct Element: Decodable {
        var lat: Double?
        var lon: Double?
        var center: Center?
        var tags: [String: String]?
    }
    var elements: [Element]
}

private struct GoogleResponse: Decodable {
    struct DateParts: Decodable { var year: Int; var month: Int; var day: Int }
    struct Point: Decodable { var day: Int; var hour: Int; var minute: Int?; var date: DateParts? }
    struct Period: Decodable { var open: Point?; var close: Point? }
    struct Hours: Decodable { var periods: [Period]? }
    struct Place: Decodable {
        var regularOpeningHours: Hours?
        var currentOpeningHours: Hours?
    }
    var places: [Place]?
}
