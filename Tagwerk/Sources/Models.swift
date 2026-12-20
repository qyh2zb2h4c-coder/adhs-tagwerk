import Foundation

// MARK: - Aufgaben

enum TaskKind: String, Codable, CaseIterable, Identifiable {
    case aufgabe, termin, besorgung, gedanke
    var id: String { rawValue }
    var label: String {
        switch self {
        case .aufgabe: return "Aufgabe"
        case .termin: return "Termin"
        case .besorgung: return "Besorgung"
        case .gedanke: return "Gedanke"
        }
    }
    var next: TaskKind {
        let all = TaskKind.allCases
        let i = all.firstIndex(of: self) ?? 0
        return all[(i + 1) % all.count]
    }
}

struct Step: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var tip: String = ""
    /// Wartezeit in Sekunden NACH diesem Schritt (z. B. Einwirkzeit). 0 = keine.
    var wait: Int = 0
}

enum Companion: String, Codable, CaseIterable, Identifiable {
    case twitch, youtube, podcast, musik, ruhe
    var id: String { rawValue }
    var label: String {
        switch self {
        case .twitch: return "Twitch-Stream"
        case .youtube: return "YouTube"
        case .podcast: return "Podcast"
        case .musik: return "Musik"
        case .ruhe: return "Ruhe"
        }
    }
    var icon: String {
        switch self {
        case .twitch: return "tv"
        case .youtube: return "play.rectangle.fill"
        case .podcast: return "headphones"
        case .musik: return "music.note"
        case .ruhe: return "moon.zzz"
        }
    }
}

struct TaskItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var kind: TaskKind = .aufgabe
    /// Geschätzte Minuten
    var minutes: Int = 15
    /// Geplanter Tag (Tagesbeginn). nil = noch kein Tag.
    var day: Date? = nil
    /// Feste Uhrzeit als Minute des Tages (Termin, terminierte Besorgung).
    var time: Int? = nil
    /// Vom Planer vorgeschlagene Startzeit (Minute des Tages).
    var slot: Int? = nil
    /// Offene Zeitangabe wie „Heute Abend“
    var whenLabel: String? = nil
    var questions: [String] = []
    var source: String? = nil
    var isPick = false
    var parked = false
    var doneAt: Date? = nil
    var startedAt: Date? = nil
    var actualMinutes: Int? = nil
    var steps: [Step] = []
    var stepsDone = 0
    /// Ende einer Wartezeit (Einwirkzeit) vor dem nächsten Schritt
    var waitUntil: Date? = nil
    var choreID: UUID? = nil
    var isDesk = false
    var companion: Companion? = nil
    var created = Date()
    /// Halte eines Ausflugs, in dieser Reihenfolge. Ein Halt reicht für „Termin mit Adresse“.
    var stops: [TripStop]? = nil
    /// Kind kommt mit
    var withKid: Bool? = nil
    var kidRide: KidRide? = nil
    /// Abgehakt in „Habe ich alles?“
    var packed: [String]? = nil
    /// Startet, sobald Kind aufwacht (Napper), statt zu fester Uhrzeit
    var afterLeo: Bool? = nil
    /// Uhrzeit wurde beim Aufwachen gesetzt
    var leoTimed: Bool? = nil

    var isDone: Bool { doneAt != nil }
}

// MARK: - Anker

struct AnchorTemplate: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    /// Minute des Tages
    var minute: Int
    /// Wochentage nach Calendar (1 = Sonntag … 7 = Samstag)
    var weekdays: [Int]
    /// Weg in Minuten (0 = zu Hause)
    var travel: Int = 0
    /// Wie lange das Anker-Ereignis selbst dauert
    var duration: Int = 15
    /// Gilt nur während der Übergangsphase
    var onlyInPhase = false
    /// Zieladresse für die Fahrzeit mit Verkehr (Apple Karten)
    var address: String? = nil
    /// So viele Minuten vor der Zeit ankommen
    var earlyMinutes: Int? = nil
    /// Gilt erst ab / nur bis (jeweils einschließlich)
    var validFrom: Date? = nil
    var validUntil: Date? = nil
    /// Arbeit: fällt bei „krank / Urlaub“ weg
    var isWork: Bool? = nil
}

/// Wochenkontingent, z. B. Nebenjob 6 Std an freien Tagen.
struct WorkQuota: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var weeklyMinutes: Int
    var address: String? = nil
    var travel: Int = 15
    var validUntil: Date? = nil
}

/// Gebuchter Einsatz eines Kontingents an einem Tag.
struct QuotaBooking: Codable, Identifiable, Hashable {
    var id = UUID()
    var quotaID: UUID
    var day: Date
    var minute: Int
    var minutes: Int
    /// Aus Clocki übernommen (Schicht-ID)
    var clockiID: String? = nil
}

enum AnchorSource { case routine, calendar, termin }

struct DayAnchor: Identifiable, Hashable {
    var id: String
    var title: String
    var minute: Int
    var travel: Int
    var duration: Int
    var source: AnchorSource
    var calendarName: String? = nil
    /// Kann, muss nicht: blockiert keine Zeit
    var optional = false
    var important = false
    /// „Nur Info“ oder „Entfällt“, nur in Planungslisten sichtbar
    var hidden = false
    /// Schlüssel für Korrekturen (overrides)
    var key: String = ""
    var calendarID: String? = nil
    /// Uhrzeit nur aus dem Betreff gelesen
    var rawTitle: String? = nil
    /// Reine Fahrzeit (travel = drive + early)
    var drive: Int = 0
    /// Minuten zu früh ankommen
    var early: Int = 0
    /// Fahrzeit kommt live aus Apple Karten
    var live = false
    /// Gehört zu einem Ausflug mit Halten
    var tripID: UUID? = nil
}

enum AnchorStatus: String, CaseIterable, Identifiable {
    case fix, optional, info
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fix: return "Fix"
        case .optional: return "Optional"
        case .info: return "Nur Info"
        }
    }
}

// MARK: - Haushalt

struct Chore: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    /// Alle x Tage. Bei gesetztem Wochentag wird wöchentlich gezählt.
    var everyDays: Int = 7
    /// Fester Wochentag (1 = So … 7 = Sa) oder nil
    var weekday: Int? = nil
    var minutes: Int = 20
    var steps: [Step] = []
    var lastDone: Date? = nil

    var ruleText: String {
        if let weekday {
            let name = Calendar.german.weekdaySymbols[weekday - 1]
            return everyDays >= 14 ? "alle \(everyDays / 7) Wochen, \(name)" : "jeden \(name)"
        }
        switch everyDays {
        case 1: return "täglich"
        case 7: return "wöchentlich"
        case 14: return "alle 14 Tage"
        default: return "alle \(everyDays) Tage"
        }
    }

    func dueDate(cal: Calendar = .german) -> Date {
        let today = cal.startOfDay(for: Date())
        guard let last = lastDone.map({ cal.startOfDay(for: $0) }) else {
            if let weekday { return Chore.next(weekday: weekday, onOrAfter: today, cal: cal) }
            return today
        }
        let base = cal.date(byAdding: .day, value: everyDays, to: last) ?? today
        if let weekday {
            let earliest = cal.date(byAdding: .day, value: max(everyDays - 6, 1), to: last) ?? today
            return Chore.next(weekday: weekday, onOrAfter: earliest, cal: cal)
        }
        return base
    }

    static func next(weekday: Int, onOrAfter date: Date, cal: Calendar) -> Date {
        var d = cal.startOfDay(for: date)
        for _ in 0..<8 {
            if cal.component(.weekday, from: d) == weekday { return d }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d
        }
        return d
    }
}

// MARK: - Übergangsphase

struct MiniRoutine: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var steps: [String]
}

struct Phase: Codable, Hashable {
    var title: String
    var start: Date
    var end: Date
    var miniRoutines: [MiniRoutine]
    var weeklyGoal: Int = 10

    func dayNumber(_ date: Date = Date()) -> Int {
        let cal = Calendar.german
        return (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: date)).day ?? 0) + 1
    }
    var totalDays: Int {
        let cal = Calendar.german
        return (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0) + 1
    }
    var isActive: Bool {
        let now = Date()
        return now >= Calendar.german.startOfDay(for: start) && now < Calendar.german.date(byAdding: .day, value: 1, to: Calendar.german.startOfDay(for: end))!
    }
}

// MARK: - Tagesprotokoll

struct DayLog: Codable, Hashable {
    var morningDone = false
    var eveningDone = false
    var resetAt: Date? = nil
    var energy: Int? = nil
    var startrampe: String = ""
}

/// Korrektur an einem Kalendereintrag, nur in Tagwerk gespeichert.
struct EventOverride: Codable, Hashable {
    var minute: Int? = nil
    var mine: Bool? = nil
    var optional: Bool? = nil
    var important: Bool? = nil
}

// MARK: - Einstellungen

struct Settings: Codable, Hashable {
    var name: String = ""
    var aiEnabled = true
    var morningHour = 7
    var eveningHour = 19
    var dayStartHour = 7
    var dayEndHour = 21
    var stallMinutes = 10
    var excludedCalendars: [String] = []
    /// Kalender, deren Termine immer optional sind (z. B. Spielpläne)
    var optionalCalendars: [String]? = nil
    var homeAddress: String? = nil
    /// Fahrzeit ab aktuellem Standort statt ab Zuhause
    var useLocation: Bool? = nil
    /// Krankgeschrieben oder Urlaub bis einschließlich
    var offUntil: Date? = nil
    var offReason: String? = nil
    var workSeeded: Bool? = nil
    /// „Schichten eintragen?“ nicht mehr fragen
    var workAskDismissed: Bool? = nil
    var workAskLater: Date? = nil
    var clockiURL: String? = nil
    var clockiEnabled: Bool? = nil
    var clockiLastSync: Date? = nil
    var clockiStatus: String? = nil
    var twitchChannel: String = ""
    var morningReminder = true
    var eveningReminder = true
    var leaveWarnings = true
    /// Kind für Kleidungs-Tipps und Ideen
    var kidName: String? = nil
    var kidBirth: Date? = nil
    var kidRide: KidRide? = nil
    /// Kalte Hände (z. B. Raynaud): warme Ideen zuerst, Handwärmer auf die Liste
    var coldHands: Bool? = nil
    /// Eigener Google-Places-Schlüssel für Öffnungszeiten (optional)
    var googleKey: String? = nil
    /// Napper-Verbindung über Kurzbefehle
    var napperOn: Bool? = nil
    var napperAlert: NapperAlert? = nil
    /// An Arbeitstagen keine Aufwach-Meldung, nur Status
    var napperQuietWork: Bool? = nil
}

// MARK: - Zeit-Helfer

extension Calendar {
    static let german: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2
        return c
    }()
}

enum TimeFmt {
    static func hm(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }
    static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.german.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) Min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) Std" : "\(h):\(String(format: "%02d", m)) Std"
    }
    static func clock(_ minutes: Int) -> String {
        "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }
    static func dayKey(_ date: Date) -> String {
        let c = Calendar.german.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func longDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EE, d. MMMM"
        return f.string(from: date)
    }
    static func weekdayShort(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EE"
        return f.string(from: date).replacingOccurrences(of: ".", with: "")
    }
    static func weekdayLong(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }
}

// MARK: - Freizeit

enum FreeKind: String, Codable, CaseIterable, Identifiable {
    case zocken, video, handy, pause
    var id: String { rawValue }
    var label: String {
        switch self {
        case .zocken: return "Zocken"
        case .video: return "YouTube / Serie"
        case .handy: return "Handy"
        case .pause: return "Einfach Pause"
        }
    }
    var icon: String {
        switch self {
        case .zocken: return "gamecontroller.fill"
        case .video: return "play.tv.fill"
        case .handy: return "iphone"
        case .pause: return "cup.and.saucer.fill"
        }
    }
}

struct Freizeit: Codable, Hashable {
    var kind: FreeKind
    var started: Date
}

/// Texte für den Aufbruch, je nachdem was gerade läuft.
struct LeaveWords {
    var stop: String        // „Controller weg“
    var stopNow: String     // „Controller weg, anziehen.“
    var noNew: String       // „Kein neues Spiel mehr starten.“
    var lastBit: String     // „Runde zu Ende spielen, nicht die nächste.“
    var calm: String        // „Spiel ruhig …“
    var button: String
    var icon: String

    static func of(_ k: FreeKind?) -> LeaveWords {
        switch k {
        case .zocken?:
            return LeaveWords(stop: "Controller weg", stopNow: "Controller weg, anziehen.", noNew: "Kein neues Spiel mehr starten.",
                              lastBit: "Runde zu Ende spielen, nicht die nächste.", calm: "Spiel ruhig. Tagwerk meldet sich rechtzeitig.",
                              button: "Controller weg, ich mach mich fertig", icon: "gamecontroller")
        case .video?:
            return LeaveWords(stop: "Video aus", stopNow: "Video aus, anziehen.", noNew: "Keine neue Folge mehr anfangen.",
                              lastBit: "Video jetzt pausieren, nicht das nächste.", calm: "Schau ruhig. Tagwerk meldet sich rechtzeitig.",
                              button: "Video aus, ich mach mich fertig", icon: "play.slash")
        case .handy?:
            return LeaveWords(stop: "Handy weg", stopNow: "Handy weg, anziehen.", noNew: "Nicht mehr weiterscrollen.",
                              lastBit: "Noch kurz, dann Handy in die Tasche.", calm: "Entspann dich. Tagwerk meldet sich rechtzeitig.",
                              button: "Handy weg, ich mach mich fertig", icon: "iphone.slash")
        case .pause?:
            return LeaveWords(stop: "Aufstehen", stopNow: "Aufstehen, anziehen.", noNew: "Nichts Neues mehr anfangen.",
                              lastBit: "Langsam aufstehen.", calm: "Genieß die Pause. Tagwerk meldet sich rechtzeitig.",
                              button: "Ich mach mich fertig", icon: "figure.walk")
        case nil:
            return LeaveWords(stop: "Fertig machen", stopNow: "Jetzt fertig machen, anziehen.", noNew: "Nichts Neues mehr anfangen.",
                              lastBit: "Angefangenes kurz abschließen.", calm: "Alles im Plan. Tagwerk meldet sich rechtzeitig.",
                              button: "Ich mach mich jetzt fertig", icon: "figure.walk")
        }
    }
}
