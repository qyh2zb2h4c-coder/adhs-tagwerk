import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Zugang zu Apple Intelligence (Foundation Models, auf dem Gerät).
/// Ohne passendes Gerät oder SDK greift immer der Regel-Parser.
enum AppleAI {
    enum Status { case ready, off, notSupported, notReady, unknown }

    static var status: Status {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .ready
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .notSupported
                case .appleIntelligenceNotEnabled: return .off
                case .modelNotReady: return .notReady
                @unknown default: return .unknown
                }
            }
        }
        return .notSupported
        #else
        return .notSupported
        #endif
    }

    static var statusText: String {
        switch status {
        case .ready: return "Bereit, läuft auf dem iPhone ohne Internet"
        case .off: return "Apple Intelligence ist in den iPhone-Einstellungen aus"
        case .notSupported: return "Auf diesem Gerät oder iOS nicht verfügbar, Tagwerk nutzt feste Regeln"
        case .notReady: return "Modell wird noch geladen, Tagwerk nutzt solange feste Regeln"
        case .unknown: return "Status unbekannt, Tagwerk nutzt feste Regeln"
        }
    }

    /// Zerlegt einen Gedanken-Text in einzelne Einträge.
    /// Gibt nil zurück, wenn die KI nicht verfügbar ist oder scheitert.
    static func splitThoughts(_ text: String) async -> [ThoughtItem]? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            do {
                return try await FMThoughts.run(text)
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct KIHalt {
    @Guide(description: "Ort oder Geschäft, so wie im Text genannt, mit Stadt falls genannt, z. B. 'IKEA Fürth' oder 'Selgros'")
    var ort: String
    @Guide(description: "Was dort erledigt wird, kurz, z. B. '2 Bodys fürs Kind' oder 'Einkäufe'. Sonst leerer Text.")
    var zweck: String
}

@available(iOS 26.0, *)
@Generable
struct KIEintrag {
    @Guide(description: "Kurzer Titel auf Deutsch, 2 bis 5 Wörter, als Tätigkeit formuliert, z. B. 'Blumen kaufen' oder 'Bad putzen'")
    var titel: String
    @Guide(description: "Genau eines dieser Wörter: Ausflug, Aufgabe, Termin, Besorgung, Gedanke. Ausflug = man fährt zu einem oder mehreren Orten nacheinander. Besorgung = etwas kaufen oder holen. Termin = Verabredung mit Uhrzeit oder Ort, z. B. Arzt.")
    var art: String
    @Guide(description: "Nur bei Ausflug: die Orte in der Reihenfolge, in der man hinfährt. Sonst leere Liste.")
    var halte: [KIHalt]
    @Guide(description: "true, wenn ein Kind mitkommt (z. B. 'ich nehme die Kleine mit'), sonst false")
    var kindDabei: Bool
    @Guide(description: "Zeitangabe nur wenn im Text genannt: 'heute', 'heute abend', 'morgen', 'morgen früh', 'übermorgen', 'wochenende' oder eine Uhrzeit wie 'heute 14:30'. Sonst leerer Text.")
    var wann: String
    @Guide(description: "Eine kurze Rückfrage, falls etwas Wichtiges fehlt, z. B. 'Was genau?', 'Für wen?' oder 'Uhrzeit?'. Sonst leerer Text. Nicht raten.")
    var frage: String
    @Guide(description: "Der Teil des Originaltextes, aus dem dieser Eintrag stammt, wörtlich")
    var quelle: String
}

@available(iOS 26.0, *)
@Generable
struct KIListe {
    @Guide(description: "Jedes einzelne Ding aus dem Text als eigener Eintrag, in der Reihenfolge des Textes")
    var eintraege: [KIEintrag]
}

@available(iOS 26.0, *)
enum FMThoughts {
    static func run(_ text: String) async throws -> [ThoughtItem] {
        let session = LanguageModelSession(instructions: """
        Du hilfst einem Menschen mit ADHS, den Kopf zu leeren. \
        Er spricht oder schreibt viele Dinge in einem Satz. \
        Zerlege den Text in einzelne Einträge. Jeder Eintrag ist genau eine Sache. \
        Wichtig: Fährt man nacheinander zu mehreren Orten (z. B. erst zu IKEA, danach zu Selgros), \
        ist das EIN Eintrag der Art Ausflug mit allen Orten als Halte. Was man dort kauft oder erledigt, \
        gehört als Zweck zum Halt und wird KEIN eigener Eintrag. Wer mitkommt, ist kein eigener Eintrag. \
        Erfinde nichts dazu, auch nichts wie 'Zu Hause bleiben', wenn es nicht im Text steht. \
        'Heute Morgen' heißt heute. \
        Wenn etwas unklar ist, stelle eine kurze Rückfrage statt zu raten. \
        Antworte auf Deutsch.
        """)
        let response = try await session.respond(to: text, generating: KIListe.self)
        return response.content.eintraege.compactMap { (e: KIEintrag) -> ThoughtItem? in
            let title = e.titel.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let art = e.art.lowercased()
            var kind: TaskKind
            if art.contains("termin") { kind = .termin }
            else if art.contains("besorg") { kind = .besorgung }
            else if art.contains("aufgabe") { kind = .aufgabe }
            else { kind = .gedanke }
            let wann = RuleThoughtParser.normalizeDay(e.wann.trimmingCharacters(in: .whitespacesAndNewlines))
            var when: String? = nil
            if !wann.isEmpty {
                when = RuleThoughtParser.cap(wann)
                if let m = TitleTime.minute(in: wann) {
                    let prefix = wann.lowercased().contains("übermorgen") ? "Übermorgen " : (wann.lowercased().contains("morgen") ? "Morgen " : "Heute ")
                    when = prefix + TimeFmt.hm(m)
                }
            }
            var q: [String] = []
            let frage = e.frage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !frage.isEmpty { q.append(frage) }
            if kind == .termin && (when == nil || !(when ?? "").contains(":")) && q.isEmpty {
                q.append(when == nil ? "Wann genau?" : "Uhrzeit?")
            }
            let src = e.quelle.trimmingCharacters(in: .whitespacesAndNewlines)
            let stops = e.halte.compactMap { h -> TripStop? in
                let o = h.ort.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !o.isEmpty else { return nil }
                return TripStop(place: RuleThoughtParser.cap(o), minutes: 30, todo: RuleThoughtParser.cap(h.zweck.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
            let isTrip = !stops.isEmpty && (art.contains("ausflug") || stops.count >= 2)
            if isTrip {
                kind = (when ?? "").contains(":") ? .termin : .besorgung
                q = q.filter { $0 != "Wann genau?" }
                if !(when ?? "").contains(":") && q.isEmpty { q.append("Uhrzeit?") }
            }
            return ThoughtItem(title: RuleThoughtParser.shorten(RuleThoughtParser.cap(isTrip ? stops.map(\.place).joined(separator: ", dann ") : title), 60),
                               kind: kind, when: when, questions: q,
                               source: src.isEmpty ? title : src,
                               stops: isTrip ? stops : [], withKid: isTrip && e.kindDabei)
        }
    }
}
#endif
