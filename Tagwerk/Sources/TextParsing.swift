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

    static func whenLabel(_ low: String) -> String? {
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
        let low = when.lowercased()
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
