import Foundation
import CoreLocation

// MARK: - Ausflug: mehrere Halte in einer Reihenfolge

/// Wie das Kind unterwegs ist. Ändert den Kleidungs-Tipp und die Packliste.
enum KidRide: String, Codable, CaseIterable, Identifiable {
    case wagen, trage, laufen
    var id: String { rawValue }
    var label: String {
        switch self {
        case .wagen: return "Kinderwagen"
        case .trage: return "Trage"
        case .laufen: return "Läuft"
        }
    }
}

struct TripStop: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Was du eingetippt oder gesagt hast, z. B. „IKEA Fürth“
    var place: String
    /// Gefundene Adresse aus Apple Karten
    var address: String? = nil
    var lat: Double? = nil
    var lon: Double? = nil
    /// Name des gefundenen Ortes in Apple Karten
    var mapName: String? = nil
    /// Für welchen Text die Adresse gesucht wurde. Ändert sich der Text, wird neu gesucht.
    var resolvedFor: String? = nil
    /// So lange bleibst du dort
    var minutes: Int = 30
    /// Was du dort erledigst, z. B. „Windeln kaufen“
    var todo: String = ""

    var coordinate: CLLocationCoordinate2D? {
        guard let lat, let lon else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    var isResolved: Bool { coordinate != nil && resolvedFor == place }
    /// Suchtext für Apple Karten
    var query: String { (address?.isEmpty == false ? address! : place) }
    var displayName: String { place.isEmpty ? (mapName ?? "Halt") : place }
}

extension TaskItem {
    var tripStops: [TripStop] { stops ?? [] }
    var isTrip: Bool { !(stops ?? []).isEmpty }
    var kidAlong: Bool { withKid ?? false }
    /// Ohne Kind ist es eine Besorgung, mit Kind ein Ausflug.
    var wayLabel: String { kidAlong ? "Ausflug" : "Besorgung" }
}

/// Ein Halt mit errechneten Zeiten.
struct TripLeg: Identifiable, Hashable {
    var id: UUID { stop.id }
    var index: Int
    var stop: TripStop
    /// Fahrzeit hierher
    var drive: Int
    var live: Bool
    var arrive: Int
    var leave: Int
}

struct TripPlan: Hashable {
    /// Losfahren an der Haustür (ohne Fertigmachen)
    var leaveHome: Int
    var firstDrive: Int
    var firstLive: Bool
    /// Minuten zu früh am ersten Halt
    var early: Int
    /// Extra-Puffer wegen Kind
    var kidBuffer: Int
    var legs: [TripLeg]
    var homeDrive: Int
    var homeAt: Int
    var lastLeave: Int
}

enum TripMath {
    static let early = 5
    static let kidBuffer = 10
    static let guessFirst = 20
    static let guessBetween = 15

    static func key(_ id: UUID, _ leg: Int, _ day: Date) -> String {
        "trip|\(id)|\(leg)|\(TimeFmt.dayKey(day))"
    }

    /// Zeitplan eines Ausflugs. Uhrzeit des Termins = Ankunft am ersten Halt.
    static func plan(_ t: TaskItem, day: Date, cache: [String: Int]) -> TripPlan? {
        guard let arrive0 = t.time, t.isTrip else { return nil }
        let stops = t.tripStops
        let kid = t.kidAlong ? kidBuffer : 0
        let k0 = cache[key(t.id, 0, day)]
        let d0 = k0 ?? guessFirst
        var legs: [TripLeg] = []
        var prevLeave = 0
        for (i, s) in stops.enumerated() {
            if i == 0 {
                let leave = arrive0 + s.minutes + kid
                legs.append(TripLeg(index: 0, stop: s, drive: d0, live: k0 != nil, arrive: arrive0, leave: leave))
                prevLeave = leave
            } else {
                let c = cache[key(t.id, i, day)]
                let d = c ?? guessBetween
                let arrive = prevLeave + d
                let leave = arrive + s.minutes + kid
                legs.append(TripLeg(index: i, stop: s, drive: d, live: c != nil, arrive: arrive, leave: leave))
                prevLeave = leave
            }
        }
        let back = cache[key(t.id, stops.count, day)] ?? d0
        return TripPlan(leaveHome: arrive0 - d0 - early - kid, firstDrive: d0, firstLive: k0 != nil,
                        early: early, kidBuffer: kid, legs: legs, homeDrive: back,
                        homeAt: prevLeave + back, lastLeave: prevLeave)
    }
}

// MARK: - „Habe ich alles?“

struct PackItem: Hashable, Identifiable {
    var id: String { title }
    var title: String
    var note: String = ""
}

struct PackGroup: Identifiable {
    var id: String { title }
    var title: String
    var items: [PackItem]
}

enum PackList {
    static func groups(for t: TaskItem, settings: Settings, feels: Double?, errands: Int, memory: [String: [String]]) -> [PackGroup] {
        var out: [PackGroup] = []
        let kidName = (settings.kidName?.isEmpty == false) ? settings.kidName! : "dein Kind"
        let cold = feels.map { $0 < 10 } ?? isWinter
        if t.kidAlong {
            let ride = t.kidRide ?? settings.kidRide ?? .wagen
            var items: [PackItem] = [
                PackItem(title: "Windeln und Feuchttücher"),
                PackItem(title: "Wechselkleidung, ein Satz"),
                PackItem(title: "Snack und Trinkflasche", note: "Ein halber Vormittag ohne Snack wird lang."),
                PackItem(title: "Schnuller oder Kuscheltier")
            ]
            switch ride {
            case .wagen: items.append(PackItem(title: cold ? "Kinderwagen mit Fußsack" : "Kinderwagen"))
            case .trage: items.append(PackItem(title: cold ? "Trage und Tragecover" : "Trage"))
            case .laufen: items.append(PackItem(title: "Buggy für den Rückweg", note: "Falls die Beine müde werden."))
            }
            if cold {
                items.append(PackItem(title: "Dicke Jacke im Autositz aus", note: "Gurt eng, Decke drüber. Beim Aussteigen wieder an."))
            }
            out.append(PackGroup(title: "Für \(kidName)", items: items))
        }
        var shop: [PackItem] = []
        let names = t.tripStops.map { ($0.place + " " + ($0.mapName ?? "")).lowercased() }
        let todos = t.tripStops.map { $0.todo.lowercased() }.joined(separator: " ")
        if names.contains(where: { $0.contains("selgros") }) {
            shop.append(PackItem(title: "Selgros-Kundenkarte", note: "Ohne Karte kein Einkauf bei Selgros."))
        }
        if names.contains(where: { $0.contains("metro") }) {
            shop.append(PackItem(title: "Metro-Kundenkarte"))
        }
        let isShopping = t.kind == .besorgung || Rx.test("einkauf|besorg|kaufen|holen", todos)
            || names.contains(where: { Rx.test("ikea|selgros|metro|markt|kaufland|edeka|rewe|aldi|lidl|netto|penny|dm|rossmann|baumarkt", $0) })
        if isShopping {
            shop.append(PackItem(title: "Einkaufstaschen oder Kiste"))
            if errands > 0 { shop.append(PackItem(title: "Einkaufsliste (\(errands) \(errands == 1 ? "Sache" : "Sachen"))", note: "Aus deinen Besorgungen in Tagwerk.")) }
        }
        if names.contains(where: { $0.contains("ikea") }) {
            shop.append(PackItem(title: "Maße und Fotos, falls etwas passen muss"))
        }
        if !shop.isEmpty { out.append(PackGroup(title: "Für den Einkauf", items: shop)) }

        var me: [PackItem] = []
        if (settings.coldHands ?? true) && cold {
            me.append(PackItem(title: "Handschuhe und Handwärmer", note: "Hände warm halten, bevor sie kalt werden."))
        }
        me.append(PackItem(title: "Schlüssel, Handy, Geldbeutel"))
        out.append(PackGroup(title: "Für dich", items: me))

        // Was du für einen Ort selbst ergänzt hast
        var extra: [PackItem] = []
        for s in t.tripStops {
            for x in memory[memoryKey(s)] ?? [] where !extra.contains(where: { $0.title == x }) {
                extra.append(PackItem(title: x, note: "Gemerkt für \(s.displayName)"))
            }
        }
        if !extra.isEmpty { out.append(PackGroup(title: "Von dir ergänzt", items: extra)) }
        return out
    }

    static func memoryKey(_ s: TripStop) -> String {
        s.displayName.lowercased().trimmingCharacters(in: .whitespaces)
    }

    static var isWinter: Bool {
        let m = Calendar.german.component(.month, from: Date())
        return m >= 11 || m <= 3
    }
}
