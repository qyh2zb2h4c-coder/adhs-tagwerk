import Foundation

/// Kleine Regex-Hilfe ohne Swift-Regex-Literale.
enum Rx {
    static func match(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }
    /// Alle Treffer, jeweils mit Gruppen
    static func all(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }
    /// Position des ersten Treffers
    static func position(_ pattern: String, in text: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        return re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))?.range.location
    }
    static func test(_ pattern: String, _ text: String) -> Bool {
        match(pattern, in: text) != nil
    }
    static func replace(_ pattern: String, in text: String, with tpl: String = "") -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let ns = text as NSString
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: tpl)
    }
    static func split(_ pattern: String, _ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [text] }
        let ns = text as NSString
        var parts: [String] = []
        var last = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            parts.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = m.range.location + m.range.length
        }
        parts.append(ns.substring(from: last))
        return parts
    }
}

/// Liest Uhrzeiten aus einem Betreff wie „Friseur 14:30“ oder „Arzt um 9 Uhr“.
enum TitleTime {
    static func minute(in title: String) -> Int? {
        let t = title.lowercased()
        let patterns = [
            "\\b([01]?\\d|2[0-3])[:.]([0-5]\\d)\\b",
            "\\b(?:um|ab|gegen)\\s+([01]?\\d|2[0-3])\\s*(?:uhr|h)?\\b",
            "\\b([01]?\\d|2[0-3])\\s*(?:uhr|h)\\b"
        ]
        for p in patterns {
            if let m = Rx.match(p, in: t), let h = Int(m[1]) {
                let mm = m.count > 2 ? Int(m[2]) ?? 0 : 0
                return h * 60 + mm
            }
        }
        return nil
    }

    /// Betreff ohne Uhrzeit, für eine ruhige Anzeige.
    static func cleaned(_ title: String) -> String {
        var t = Rx.replace("\\b(um|ab|gegen)\\s+([01]?\\d|2[0-3])([:.][0-5]\\d)?\\s*(uhr|h)?\\b", in: title)
        t = Rx.replace("\\b([01]?\\d|2[0-3])[:.]([0-5]\\d)\\s*(uhr|h)?\\b", in: t)
        t = Rx.replace("\\b([01]?\\d|2[0-3])\\s*(uhr|h)\\b", in: t)
        t = Rx.replace("\\s{2,}", in: t, with: " ")
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " -–,:"))
        return t.isEmpty ? title : t
    }
}

/// Ein erkannter Eintrag aus „Kopf leeren“.
struct ThoughtItem: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var kind: TaskKind
    var when: String?
    var questions: [String]
    var source: String
    /// Ausflug: Halte in dieser Reihenfolge
    var stops: [TripStop] = []
    var withKid = false
}

/// Regel-Parser: läuft immer, auch ohne Apple Intelligence.
enum RuleThoughtParser {
    static func cap(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + s.dropFirst()
    }

    static func shorten(_ s: String, _ n: Int) -> String {
        s.count > n ? String(s.prefix(n - 3)) + " …" : s
    }

    /// Nur nach Sätzen trennen (wenn die KI aus ist).
    static func sentences(_ text: String) -> [ThoughtItem] {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
        return Rx.split("[.!?\\n]+", clean)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 2 }
            .map { ThoughtItem(title: cap(shorten($0, 60)), kind: .gedanke, when: nil, questions: [], source: $0) }
    }

    /// „heute Morgen“ ist heute, nicht morgen.
    static func normalizeDay(_ s: String) -> String {
        Rx.replace("\\bheute\\s+(morgen|früh|frueh)\\b", in: s.lowercased(), with: "heute vormittag")
    }

    static func whenLabel(_ low0: String) -> String? {
        let low = normalizeDay(low0)
        if let m = Rx.match("(?:um|ab|gegen)\\s+(\\d{1,2})(?:[:.](\\d{2}))?\\s*(?:uhr)?", in: low)
            ?? Rx.match("\\b(\\d{1,2})[:.](\\d{2})\\b", in: low)
            ?? Rx.match("\\b(\\d{1,2})\\s*uhr\\b", in: low) {
            let mm = (m.count > 2 && !m[2].isEmpty) ? m[2] : "00"
            if low.contains("übermorgen") { return "Übermorgen \(m[1]):\(mm)" }
            return (Rx.test("\\bmorgen\\b", low) ? "Morgen " : "Heute ") + "\(m[1]):\(mm)"
        }
        if low.contains("heute abend") { return "Heute Abend" }
        if low.contains("morgen früh") { return "Morgen früh" }
        if low.contains("übermorgen") { return "Übermorgen" }
        if Rx.test("\\bmorgen\\b", low) { return "Morgen" }
        if Rx.test("\\bheute\\b", low) { return "Heute" }
        if Rx.test("\\bwochenende\\b", low) { return "Wochenende" }
        return nil
    }

    static let chores: [(String, String)] = [
        ("bad", "Bad putzen"), ("küche", "Küche aufräumen"), ("wäsche", "Wäsche machen"),
        ("müll", "Müll rausbringen"), ("staubsaugen", "Staubsaugen"), ("keller", "Keller aufräumen"),
        ("spülmaschine", "Spülmaschine ausräumen"), ("auto", "Auto waschen")
    ]

    static func parse(_ text: String) -> [ThoughtItem] {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        let pieces = Rx.split("[.,;!?\\n]+|\\s(?:und dann|und|aber|dann|außerdem|sowie)\\s", clean)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 2 }
        let fill = "^(und\\s+|dann\\s+|außerdem\\s+|aber\\s+)*(ich\\s+)?(muss|müsste|sollte|soll|wollte|will|möchte|hab|habe|darf)?\\s*(ich\\s+)?((noch|ja|auch|mal|unbedingt|endlich)\\s+)*"
        var out: [ThoughtItem] = []
        for raw in pieces {
            let low = raw.lowercased()
            var t = Rx.replace(fill, in: raw).trimmingCharacters(in: .whitespaces)
            let when = whenLabel(low)
            t = Rx.replace("\\b(heute abend|heute|morgen früh|übermorgen|morgen|am wochenende)\\b", in: t)
            t = Rx.replace("\\b(um|ab|gegen)\\s+\\d{1,2}([:.]\\d{2})?\\s*(uhr)?", in: t)
            t = Rx.replace("\\s{2,}", in: t, with: " ").trimmingCharacters(in: .whitespaces)
            var kind: TaskKind = .gedanke
            var q: [String] = []
            var title = t
            let appt = Rx.match("termin\\s+(?:beim|bei der|bei|zum|zur)\\s+([\\wäöüß-]+)", in: low)
                ?? Rx.match("\\b(zahnarzt|arzt|friseur|elternabend|physio|tierarzt|kinderarzt)\\b", in: low)
            if appt != nil || Rx.test("\\btermin\\b", low) {
                kind = .termin
                title = appt.map { cap($0[1]) + "-Termin" } ?? cap(t)
                if when == nil || !(when ?? "").contains(":") { q.append(when == nil ? "Wann genau?" : "Uhrzeit?") }
            } else if Rx.test("\\b(holen|kaufen|besorgen|abholen|bestellen)\\b", low) || Rx.test("\\b(baumarkt|apotheke|supermarkt|drogerie|einkauf|einkaufen)\\b", low) {
                kind = .besorgung
                if let shop = Rx.match("aus (?:dem|der) ([\\wäöüß-]+)", in: low), Rx.test("\\b(was|etwas|irgendwas)\\b", low) {
                    title = cap(shop[1])
                    q.append("Was genau?")
                } else {
                    title = cap(Rx.replace("^(ein|eine|einen|noch)\\s+", in: t))
                }
                if low.contains("geschenk") { q.append("Für wen, bis wann?") }
            } else if let c = chores.first(where: { low.contains($0.0) }), Rx.test("\\b(an|steht|muss|machen|putzen|aufräumen)\\b", low) {
                kind = .aufgabe
                title = c.1
            } else if Rx.test("\\b(anrufen|zahlen|bezahlen|überweisen|putzen|aufräumen|schreiben|antworten|erledigen|machen|reparieren|sortieren|waschen|packen|kündigen|buchen)\\b", low) {
                kind = .aufgabe
                title = cap(t)
            } else {
                kind = .gedanke
                title = cap(t)
                q.append("Unsicher, als Gedanke gemerkt")
            }
            out.append(ThoughtItem(title: shorten(title, 48), kind: kind, when: when, questions: q, source: raw))
        }
        return out
    }

    /// Wandelt eine Zeitangabe in Tag und Minute um.
    static func resolve(_ when: String?, now: Date = Date()) -> (day: Date?, minute: Int?, label: String?) {
        guard let when, !when.isEmpty else { return (nil, nil, nil) }
        let cal = Calendar.german
        let low = normalizeDay(when)
        let today = cal.startOfDay(for: now)
        var day: Date? = nil
        if low.contains("übermorgen") { day = cal.date(byAdding: .day, value: 2, to: today) }
        else if low.contains("morgen") { day = cal.date(byAdding: .day, value: 1, to: today) }
        else if low.contains("heute") { day = today }
        else if low.contains("wochenende") { day = Chore.next(weekday: 7, onOrAfter: today, cal: cal) }
        let minute = TitleTime.minute(in: low)
        if day == nil && minute != nil { day = today }
        var label: String? = nil
        if minute == nil {
            if low.contains("abend") { label = "Abends" }
            else if low.contains("früh") { label = "Früh" }
        }
        return (day, minute, label)
    }
}

/// Erkennt einen Ausflug: „erst zu IKEA in Fürth, danach zu Selgros“ wird EIN Eintrag mit zwei Halten.
enum RuleTripParser {
    private static let notPlaces: Set<String> = [
        "hause", "haus", "fuß", "fuss", "mir", "dir", "ihm", "ihr", "uns", "euch", "ende", "schluss", "beispiel",
        "arbeit", "schule", "krippe", "kita", "bett", "spät", "früh", "mittag", "abend", "morgen", "zeit", "viel",
        "wenig", "hilfe", "besuch", "anfang", "essen", "tisch", "glück", "dem", "der", "den", "einem", "einer"
    ]

    static func detect(_ text: String, kidName: String?) -> ThoughtItem? {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
        let sentences = Rx.split("[.!?\\n]+", clean).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var stops: [TripStop] = []
        var used: [String] = []
        for s in sentences {
            var found: [(pos: Int, stop: TripStop)] = []
            let ns = s as NSString
            guard let re = try? NSRegularExpression(pattern: "\\b(?:zu|zum|zur|nach|ins)\\s+([\\w&'-]{2,}(?:\\s+[A-ZÄÖÜ][\\w&'-]+)?)", options: [.caseInsensitive]) else { continue }
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                var cand = ns.substring(with: m.range(at: 1))
                // Zweites Wort nur behalten, wenn es kein Verb ist („Ikea fahren“)
                let parts = cand.split(separator: " ").map(String.init)
                if parts.count > 1, Rx.test("^(fahren|gehen|laufen|fahre|gehe)$", parts[1]) || parts[1].first?.isLowercase == true { cand = parts[0] }
                let low = cand.lowercased()
                let first = cand.first.map { String($0) } ?? ""
                if notPlaces.contains(low) { continue }
                if let k = kidName?.lowercased(), !k.isEmpty, low == k { continue }
                // „zu besorgen“, „zu erledigen“: kleingeschriebene Verben sind keine Orte
                if first == first.lowercased() && Rx.test("(en|ern|eln)$", low) { continue }
                var name = RuleThoughtParser.cap(cand)
                if let city = Rx.match("\\bin\\s+([\\wäöüß-]{3,})", in: s), city[1].first?.isUppercase == true,
                   !["der", "die", "den", "dem", "das"].contains(city[1].lowercased()),
                   city[1].lowercased() != low, !name.contains(city[1]) {
                    name += " " + city[1]
                }
                found.append((m.range.location, TripStop(place: name, minutes: 30)))
            }
            if found.isEmpty { continue }
            used.append(s)
            // Was dort erledigt wird: „um (noch) zwei Eulen für Leo zu besorgen“
            let purpose = "\\bum\\s+(?!\\d)(?:noch\\s+|dort\\s+|da\\s+)?(.+?)\\s+zu\\s+(besorgen|kaufen|holen|erledigen|abholen|bestellen|tauschen|zurückgeben|umtauschen)\\b"
            if let p = Rx.match(purpose, in: s), let pos = Rx.position(purpose, in: s) {
                let idx = found.lastIndex(where: { $0.pos < pos }) ?? 0
                found[idx].stop.todo = RuleThoughtParser.cap(p[1])
            }
            for f in found where !stops.contains(where: { $0.place.lowercased() == f.stop.place.lowercased() }) {
                stops.append(f.stop)
            }
        }
        let low = clean.lowercased()
        guard stops.count >= 2 || (stops.count == 1 && Rx.test("\\b(fahren|fahre|hinfahren|rausfahren|losfahren)\\b", low)) else { return nil }
        var kid = false
        if let k = kidName?.lowercased(), !k.isEmpty, low.contains(k), Rx.test("mitnehm|nehm\\w*\\s+.*\\bmit\\b|\\bmit\\b|dabei", low) { kid = true }
        if Rx.test("\\b(kind|kleine|kleinen|tochter|sohn|baby)\\b.*\\b(mit|mitnehm\\w*|dabei)\\b", low) { kid = true }
        let when = RuleThoughtParser.whenLabel(low)
        var q: [String] = []
        if when == nil || !(when ?? "").contains(":") { q.append(when == nil ? "Wann?" : "Uhrzeit?") }
        let title = stops.map(\.place).joined(separator: ", dann ")
        return ThoughtItem(title: RuleThoughtParser.shorten(title, 60), kind: when?.contains(":") == true ? .termin : .besorgung,
                           when: when, questions: q, source: used.joined(separator: ". "), stops: stops, withKid: kid)
    }

    /// Setzt den erkannten Ausflug an die Stelle der losen Einzelteile.
    static func merge(_ text: String, items: [ThoughtItem], kidName: String?) -> [ThoughtItem] {
        if items.contains(where: { !$0.stops.isEmpty }) {
            return items.filter { !$0.stops.isEmpty || !isTripFragment($0, trip: items.first(where: { !$0.stops.isEmpty })!, kidName: kidName) }
        }
        guard let trip = detect(text, kidName: kidName) else { return items }
        let rest = items.filter { !isTripFragment($0, trip: trip, kidName: kidName) }
        return [trip] + rest
    }

    private static func isTripFragment(_ it: ThoughtItem, trip: ThoughtItem, kidName: String?) -> Bool {
        let hay = (it.title + " " + it.source).lowercased()
        if Rx.test("zu hause bleiben|daheim bleiben|mitnehmen", hay) && !trip.source.lowercased().contains("zu hause bleib") { return true }
        for s in trip.stops {
            let w = s.place.lowercased().split(separator: " ").first.map(String.init) ?? ""
            if w.count >= 3 && hay.contains(w) { return true }
            let todo = s.todo.lowercased().split(separator: " ").filter { $0.count >= 4 }
            if let key = todo.first(where: { $0.first?.isLetter == true && !["noch", "dort", "für"].contains(String($0)) }),
               hay.contains(key) { return true }
        }
        if let k = kidName?.lowercased(), !k.isEmpty, hay.contains(k), Rx.test("mit", hay), it.kind == .gedanke { return true }
        return false
    }
}
