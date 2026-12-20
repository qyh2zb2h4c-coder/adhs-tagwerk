import Foundation
import Observation
import CoreLocation
import SwiftUI

enum AppTab: Hashable { case heute, plan, kopf, machen, ich }

private struct Snapshot: Codable {
    var tasks: [TaskItem]
    var anchors: [AnchorTemplate]
    var chores: [Chore]
    var phase: Phase?
    var logs: [String: DayLog]
    var overrides: [String: EventOverride]
    var settings: Settings
    var prepSamples: [Int]
    var ratios: [Double]
    var companions: [String: Companion]
    var travelCache: [String: Int]?
    var freizeit: Freizeit?
    var quotas: [WorkQuota]?
    var bookings: [QuotaBooking]?
    var packMemory: [String: [String]]?
    var leo: LeoData?
}

@Observable
@MainActor
final class Store {
    static let shared = Store()

    // Gespeichert
    var tasks: [TaskItem] = [] { didSet { save() } }
    var anchors: [AnchorTemplate] = [] { didSet { save() } }
    var chores: [Chore] = [] { didSet { save() } }
    var phase: Phase? = nil { didSet { save() } }
    var logs: [String: DayLog] = [:] { didSet { save() } }
    var overrides: [String: EventOverride] = [:] { didSet { save() } }
    var settings = Settings() { didSet { save() } }
    /// Gemessene Minuten fürs Fertigmachen bis ins Auto
    var prepSamples: [Int] = [] { didSet { save() } }
    /// Verhältnis echte Dauer / Schätzung
    var ratios: [Double] = [] { didSet { save() } }
    /// Gemerkte Begleitung pro Aufgabentitel
    var companions: [String: Companion] = [:] { didSet { save() } }
    /// Live-Fahrzeit pro Anker und Tag (Schlüssel routineKey)
    var travelCache: [String: Int] = [:] { didSet { save() } }
    var quotas: [WorkQuota] = [] { didSet { save() } }
    var bookings: [QuotaBooking] = [] { didSet { save() } }
    /// Was du in „Habe ich alles?“ für einen Ort ergänzt hast
    var packMemory: [String: [String]] = [:] { didSet { save() } }
    /// Letzter Stand aus Napper
    var leo = LeoData() { didSet { save() } }
    /// Läuft gerade Freizeit? Dann deutlichere Erinnerungen.
    var freizeit: Freizeit? = nil { didSet { save(); if !loading { refreshNotifications() } } }

    // Nur zur Laufzeit
    var tab: AppTab = .heute
    var activeTaskID: UUID? = nil
    var lastProgress: Date? = nil
    var stallMuted = false
    var calendarVersion = 0
    var now = Date()
    var planning: PlanningKind? = nil
    var showReset = false
    var showAufbruch = false
    var showPhase = false
    var askMiniStep = false
    var lastFinished: TaskItem? = nil
    @ObservationIgnored private var leaveIDs: [String] = []

    private var loading = true
    private let url: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("tagwerk2.json")
    }()

    init() {
        load()
        loading = false
        save()
        rollOver()
    }

    // MARK: Speichern

    private func load() {
        if let data = try? Data(contentsOf: url) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            if let s = try? dec.decode(Snapshot.self, from: data) {
                tasks = s.tasks; anchors = s.anchors; chores = s.chores; phase = s.phase
                logs = s.logs; overrides = s.overrides; settings = s.settings
                prepSamples = s.prepSamples; ratios = s.ratios; companions = s.companions
                travelCache = s.travelCache ?? [:]
                freizeit = s.freizeit
                quotas = s.quotas ?? []
                bookings = s.bookings ?? []
                packMemory = s.packMemory ?? [:]
                leo = s.leo ?? LeoData()
                return
            }
            // Nicht lesbar: Sicherung behalten statt Daten zu verlieren
            let backup = url.deletingLastPathComponent().appendingPathComponent("tagwerk2-\(Int(Date().timeIntervalSince1970)).bak")
            try? data.write(to: backup)
        }
        seed()
    }

    private func save() {
        guard !loading else { return }
        let s = Snapshot(tasks: tasks, anchors: anchors, chores: chores, phase: phase, logs: logs,
                         overrides: overrides, settings: settings, prepSamples: prepSamples,
                         ratios: ratios, companions: companions, travelCache: travelCache, freizeit: freizeit, quotas: quotas, bookings: bookings,
                         packMemory: packMemory, leo: leo)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(s) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func seed() {
        let wk = [2, 3, 4, 5, 6]
        anchors = [
            AnchorTemplate(title: "Bringen Krippe", minute: 7 * 60 + 45, weekdays: wk, travel: 15, duration: 15),
            AnchorTemplate(title: "Abholen Krippe", minute: 11 * 60, weekdays: wk, travel: 15, duration: 15, onlyInPhase: true),
            AnchorTemplate(title: "Mittagessen", minute: 12 * 60, weekdays: [1, 2, 3, 4, 5, 6, 7], travel: 0, duration: 45),
            AnchorTemplate(title: "Abendessen", minute: 17 * 60 + 30, weekdays: [1, 2, 3, 4, 5, 6, 7], travel: 0, duration: 45)
        ]
        let bad: [Step] = [
            Step(title: "Fenster öffnen", tip: "Erst lüften, dann sprühen. Alles Putzzeug einmal ins Bad holen."),
            Step(title: "Waschbecken einsprühen", tip: "Wenig Spray reicht, Wasserhahn zuletzt."),
            Step(title: "Duschscheibe mit Bref einsprühen", tip: "Von oben nach unten, nicht auf eine warme Scheibe.", wait: 300),
            Step(title: "Duschscheibe abwischen", tip: "Mikrofasertuch in Bahnen von oben nach unten, trocken nachpolieren."),
            Step(title: "WC reinigen", tip: "Erst Spülrand, dann Brille, zuletzt außen. Eigenes Tuch."),
            Step(title: "Boden wischen", tip: "Von der hintersten Ecke Richtung Tür."),
            Step(title: "Lüften, Putzzeug wegräumen", tip: "Tücher direkt in die Wäsche.")
        ]
        chores = [
            Chore(title: "Bad putzen", everyDays: 7, weekday: 4, minutes: 25, steps: bad),
            Chore(title: "Spülmaschine ausräumen", everyDays: 1, minutes: 10, steps: [
                Step(title: "Unterer Korb ausräumen"), Step(title: "Oberer Korb und Besteck ausräumen")]),
            Chore(title: "Wäsche aufhängen", everyDays: 3, minutes: 15, steps: [
                Step(title: "Wäscheständer aufstellen"), Step(title: "Wäsche aufhängen"), Step(title: "Korb wegräumen")]),
            Chore(title: "Kinderzimmer aufräumen", everyDays: 3, minutes: 15, steps: [
                Step(title: "Spielzeug in die Kisten"), Step(title: "Bücher ins Regal"), Step(title: "Wäsche in den Korb"), Step(title: "Boden frei")]),
            Chore(title: "Gelben Sack rausstellen", everyDays: 14, weekday: 5, minutes: 5, steps: [Step(title: "Sack an die Straße")]),
            Chore(title: "Bett frisch beziehen", everyDays: 14, minutes: 20, steps: [
                Step(title: "Bettwäsche abziehen"), Step(title: "Neue Bettwäsche holen"), Step(title: "Bezüge aufziehen"),
                Step(title: "Laken spannen"), Step(title: "Alte Wäsche in die Maschine")])
        ]
        let cal = Calendar.german
        let start = cal.date(byAdding: .day, value: -3, to: cal.startOfDay(for: Date())) ?? Date()
        let end = cal.date(byAdding: .day, value: 13, to: start) ?? Date()
        phase = Phase(title: "Eingewöhnung Krippe", start: start, end: end, miniRoutines: [
            MiniRoutine(name: "Morgen-Mini", steps: ["Zähne", "Anziehen", "Krippentasche"]),
            MiniRoutine(name: "Haushalt-Mini", steps: ["Spülmaschine", "Eine Fläche frei"]),
            MiniRoutine(name: "Abend-Mini", steps: ["Tasche an die Tür", "Handy laden"])
        ], weeklyGoal: 10)
    }

    var isOff: Bool { isOff(on: today) }
    func isOff(on day: Date) -> Bool {
        guard let u = settings.offUntil else { return false }
        return day <= Calendar.german.startOfDay(for: u)
    }

    func applies(_ a: AnchorTemplate, _ day: Date) -> Bool {
        let cal = Calendar.german
        guard a.weekdays.contains(cal.component(.weekday, from: day)) else { return false }
        if a.onlyInPhase && !phaseCovers(day) { return false }
        if let f = a.validFrom, day < cal.startOfDay(for: f) { return false }
        if let u = a.validUntil, day > cal.startOfDay(for: u) { return false }
        if a.isWork == true && isOff(on: day) { return false }
        return true
    }

    // MARK: Nebenjob

    func weekStart(_ day: Date) -> Date {
        Calendar.german.dateInterval(of: .weekOfYear, for: day)?.start ?? day
    }

    func bookedMinutes(_ q: WorkQuota, week day: Date) -> Int {
        let s = weekStart(day)
        let e = Calendar.german.date(byAdding: .day, value: 7, to: s) ?? s
        return bookings.filter { $0.quotaID == q.id && $0.day >= s && $0.day < e }.reduce(0) { $0 + $1.minutes }
    }

    func booking(_ q: WorkQuota, on day: Date) -> QuotaBooking? {
        bookings.first { $0.quotaID == q.id && $0.day == day }
    }

    func setBooking(_ q: WorkQuota, day: Date, minute: Int, minutes: Int) {
        bookings.removeAll { $0.quotaID == q.id && $0.day == day }
        if minutes > 0 { bookings.append(QuotaBooking(quotaID: q.id, day: day, minute: minute, minutes: minutes)) }
        refreshNotifications()
    }

    func activeQuotas(on day: Date) -> [WorkQuota] {
        quotas.filter { q in q.validUntil.map { day <= Calendar.german.startOfDay(for: $0) } ?? true }
    }

    // MARK: Tage

    var today: Date { Calendar.german.startOfDay(for: now) }
    var tomorrow: Date { Calendar.german.date(byAdding: .day, value: 1, to: today) ?? today }
    var nowMinute: Int { TimeFmt.minuteOfDay(now) }

    func log(_ day: Date) -> DayLog { logs[TimeFmt.dayKey(day)] ?? DayLog() }
    func updateLog(_ day: Date, _ change: (inout DayLog) -> Void) {
        var l = log(day)
        change(&l)
        logs[TimeFmt.dayKey(day)] = l
    }

    /// Offene Aufgaben von gestern wandern still auf heute.
    func rollOver() {
        let t = today
        var changed = false
        var list = tasks
        for i in list.indices where !list[i].isDone {
            if let d = list[i].day, d < t, list[i].kind != .termin {
                list[i].day = t
                list[i].time = nil
                list[i].leoTimed = nil
                changed = true
            }
        }
        if changed { tasks = list }
    }

    var phaseActive: Bool { phase?.isActive ?? false }

    // MARK: Kalender

    func calendarItems(_ day: Date) -> [CalItem] {
        _ = calendarVersion
        return CalendarService.shared.items(on: day, excluded: settings.excludedCalendars).map { item in
            var i = item
            if let o = overrides[item.id], let m = o.minute { i.minute = m }
            return i
        }
    }

    func isMine(_ item: CalItem) -> Bool {
        overrides[item.id]?.mine ?? true
    }

    func isCorrected(_ item: CalItem) -> Bool {
        overrides[item.id]?.minute != nil
    }

    func setOverride(_ id: String, minute: Int?) {
        var o = overrides[id] ?? EventOverride()
        o.minute = minute
        overrides[id] = o
    }

    func setMine(_ id: String, _ mine: Bool) {
        var o = overrides[id] ?? EventOverride()
        o.mine = mine
        overrides[id] = o
    }

    // MARK: Anker und Plan

    /// Feste Punkte eines Tages. Ohne includeHidden fehlen „Nur Info“ und entfallene Anker.
    func anchors(on day: Date, includeHidden: Bool = false) -> [DayAnchor] {
        let wd = Calendar.german.component(.weekday, from: day)
        var out: [DayAnchor] = []
        for a in anchors where applies(a, day) {
            let key = routineKey(a.id, day)
            let o = overrides[key]
            let liveDrive = a.address == nil ? nil : travelCache[key]
            let drive = liveDrive ?? a.travel
            let early = drive > 0 ? (a.earlyMinutes ?? 5) : 0
            var d = DayAnchor(id: a.id.uuidString, title: a.title, minute: o?.minute ?? a.minute, travel: drive + early,
                              duration: a.duration, source: .routine)
            d.drive = drive
            d.early = early
            d.live = liveDrive != nil
            d.key = key
            d.important = o?.important ?? false
            d.optional = o?.optional ?? false
            d.hidden = o?.mine == false
            out.append(d)
        }
        for b in bookings where b.day == day && !isOff(on: day) {
            guard let q = quotas.first(where: { $0.id == b.quotaID }) else { continue }
            let key = "job|\(b.id)"
            let o = overrides[key]
            let liveDrive = q.address == nil ? nil : travelCache[key]
            let drive = liveDrive ?? q.travel
            var d = DayAnchor(id: b.id.uuidString, title: q.title, minute: o?.minute ?? b.minute, travel: drive + (drive > 0 ? 5 : 0),
                              duration: b.minutes, source: .routine)
            d.drive = drive
            d.early = drive > 0 ? 5 : 0
            d.live = liveDrive != nil
            d.key = key
            d.important = o?.important ?? false
            d.hidden = o?.mine == false
            out.append(d)
        }
        for c in calendarItems(day) {
            guard let m = c.minute else { continue }
            var d = DayAnchor(id: c.id, title: c.title, minute: m, travel: 0, duration: c.duration,
                              source: .calendar, calendarName: c.calendarName)
            d.key = c.id
            d.calendarID = c.calendarID
            d.rawTitle = c.found == .subject ? c.rawTitle : nil
            d.important = overrides[c.id]?.important ?? false
            d.optional = isOptional(c)
            d.hidden = !isMine(c)
            out.append(d)
        }
        for t in tasks where t.isTrip && !t.isDone && t.day == day {
            guard let p = TripMath.plan(t, day: day, cache: travelCache), let m = t.time else { continue }
            var d = DayAnchor(id: t.id.uuidString, title: t.title, minute: m,
                              travel: p.firstDrive + p.early + p.kidBuffer,
                              duration: max(p.lastLeave - m, 15), source: .termin)
            d.drive = p.firstDrive
            d.early = p.early + p.kidBuffer
            d.live = p.firstLive
            d.key = t.id.uuidString
            d.important = t.isPick
            d.tripID = t.id
            out.append(d)
        }
        for t in tasks where t.kind == .termin && !t.isDone && t.day == day && !t.isTrip {
            if let m = t.time {
                var d = DayAnchor(id: t.id.uuidString, title: t.title, minute: m, travel: 0, duration: max(t.minutes, 30), source: .termin)
                d.key = t.id.uuidString
                d.important = t.isPick
                out.append(d)
            }
        }
        if !includeHidden { out = out.filter { !$0.hidden } }
        return out.sorted { $0.minute < $1.minute }
    }

    /// Anker, die wirklich Zeit blockieren
    func fixedAnchors(on day: Date) -> [DayAnchor] {
        anchors(on: day).filter { !$0.optional }
    }

    /// Holt die Fahrzeit mit Verkehr für heute und morgen neu.
    func refreshTravel() async {
        let home = settings.homeAddress?.trimmingCharacters(in: .whitespaces)
        let useLoc = settings.useLocation ?? false
        var changed = false
        for day in [today, tomorrow] {
            let wd = Calendar.german.component(.weekday, from: day)
            for a in anchors where applies(a, day) {
                guard let addr = a.address, !addr.isEmpty else { continue }
                let key = routineKey(a.id, day)
                let minute = overrides[key]?.minute ?? a.minute
                guard let arrive = Calendar.german.date(byAdding: .minute, value: minute, to: day), arrive > now else { continue }
                let guess = travelCache[key] ?? a.travel
                let depart = arrive.addingTimeInterval(-Double(guess + (a.earlyMinutes ?? 5)) * 60)
                // Standort nur kurz vor dem Losfahren sinnvoll, sonst ab Zuhause
                let soon = depart.timeIntervalSince(now) < 90 * 60
                if let m = await TravelService.shared.driveMinutes(to: addr, from: home, useLocation: useLoc && soon, departure: depart) {
                    if travelCache[key] != m { travelCache[key] = m; changed = true }
                }
            }
        }
        if await refreshTrips() { changed = true }
        let keep = Set([TimeFmt.dayKey(today), TimeFmt.dayKey(tomorrow)])
        let old = travelCache.keys.filter { k in !keep.contains(where: { k.hasSuffix($0) }) }
        if !old.isEmpty { for k in old { travelCache.removeValue(forKey: k) }; changed = true }
        if changed { refreshNotifications() }
        scheduleBackgroundRefresh()
    }

    // MARK: Ausflüge

    func trip(_ id: UUID?) -> TaskItem? {
        guard let id else { return nil }
        return tasks.first { $0.id == id && $0.isTrip }
    }

    func tripPlan(_ t: TaskItem) -> TripPlan? {
        guard let day = t.day else { return nil }
        return TripMath.plan(t, day: day, cache: travelCache)
    }

    /// Sucht für Halte ohne Adresse den passenden Ort in Apple Karten,
    /// jeweils in der Nähe des vorigen Halts (sonst Zuhause bzw. Nürnberg).
    func resolveStops() async {
        let home = await TravelService.shared.homeCoordinate(settings.homeAddress)
        for t in tasks where t.isTrip && !t.isDone {
            var stops = t.tripStops
            var near = home
            var changed = false
            for i in stops.indices {
                if stops[i].isResolved, let c = stops[i].coordinate { near = c; continue }
                let q = stops[i].address?.isEmpty == false && stops[i].resolvedFor == stops[i].place ? stops[i].address! : stops[i].place
                if let hit = await TravelService.shared.search(q, near: near, radiusKm: 60, limit: 1).first {
                    stops[i].address = hit.address
                    stops[i].lat = hit.lat
                    stops[i].lon = hit.lon
                    stops[i].mapName = hit.name
                    stops[i].resolvedFor = stops[i].place
                    near = CLLocationCoordinate2D(latitude: hit.lat, longitude: hit.lon)
                    changed = true
                }
            }
            if changed, let i = index(t.id) {
                tasks[i].stops = stops
            }
        }
    }

    /// Fahrzeiten aller Etappen von Ausflügen heute und morgen. true, wenn sich etwas geändert hat.
    private func refreshTrips() async -> Bool {
        if tasks.contains(where: { $0.isTrip && !$0.isDone && $0.tripStops.contains { !$0.isResolved } }) {
            await resolveStops()
        }
        let homeText = settings.homeAddress?.trimmingCharacters(in: .whitespaces)
        let hasHome = !(homeText ?? "").isEmpty
        var home: CLLocationCoordinate2D? = nil
        if hasHome { home = await TravelService.shared.coordinate(for: homeText!) }
        let useLoc = settings.useLocation ?? false
        var changed = false
        for day in [today, tomorrow] {
            for t in tasks where t.isTrip && !t.isDone && t.day == day && t.time != nil {
                guard let p = TripMath.plan(t, day: day, cache: travelCache) else { continue }
                let stops = t.tripStops
                // Hinfahrt
                if let dest = stops[0].coordinate,
                   let depart = Calendar.german.date(byAdding: .minute, value: p.leaveHome, to: day), depart > now.addingTimeInterval(-600) {
                    let soon = depart.timeIntervalSince(now) < 90 * 60
                    let src: CLLocationCoordinate2D? = (useLoc && soon && TravelService.shared.locationAllowed) ? nil : home
                    if src != nil || (useLoc && soon) {
                        if let m = await TravelService.shared.driveMinutes(from: src, to: dest, departure: depart) {
                            let k = TripMath.key(t.id, 0, day)
                            if travelCache[k] != m { travelCache[k] = m; changed = true }
                        }
                    }
                }
                // Zwischen den Halten
                for i in 1..<max(stops.count, 1) where i < stops.count {
                    guard let a = stops[i - 1].coordinate, let b = stops[i].coordinate,
                          let depart = Calendar.german.date(byAdding: .minute, value: p.legs[i - 1].leave, to: day) else { continue }
                    if let m = await TravelService.shared.driveMinutes(from: a, to: b, departure: depart) {
                        let k = TripMath.key(t.id, i, day)
                        if travelCache[k] != m { travelCache[k] = m; changed = true }
                    }
                }
                // Heimweg
                if let home, let last = stops.last?.coordinate,
                   let depart = Calendar.german.date(byAdding: .minute, value: p.lastLeave, to: day) {
                    if let m = await TravelService.shared.driveMinutes(from: last, to: home, departure: depart) {
                        let k = TripMath.key(t.id, stops.count, day)
                        if travelCache[k] != m { travelCache[k] = m; changed = true }
                    }
                }
            }
        }
        return changed
    }

    /// Fester Anker, der vor der Rückkehr eines Ausflugs liegt (z. B. Mittagessen).
    func tripConflict(_ t: TaskItem) -> DayAnchor? {
        guard let day = t.day, let p = tripPlan(t), let start = t.time else { return nil }
        return fixedAnchors(on: day).first { $0.tripID != t.id && $0.minute > start && $0.minute - $0.travel < p.homeAt }
    }

    /// Nächster Zeitpunkt, an dem eine Neuberechnung im Hintergrund hilft.
    func scheduleBackgroundRefresh() {
        var best: Date? = nil
        for day in [today, tomorrow] {
            for a in fixedAnchors(on: day) where a.live {
                let away = a.minute - a.travel - prepMinutes
                guard let base = Calendar.german.date(byAdding: .minute, value: away - 40, to: day), base > now else { continue }
                if best == nil || base < best! { best = base }
            }
        }
        BackgroundRefresh.schedule(at: best)
    }

    /// Freizeit von gestern oder seit über 6 Stunden gilt als beendet.
    var activeFreizeit: Freizeit? {
        guard let f = freizeit else { return nil }
        if !Calendar.german.isDate(f.started, inSameDayAs: now) || now.timeIntervalSince(f.started) > 6 * 3600 { return nil }
        return f
    }

    var words: LeaveWords { LeaveWords.of(activeFreizeit?.kind) }

    func startFreizeit(_ k: FreeKind) {
        freizeit = Freizeit(kind: k, started: Date())
        Haptics.tap()
    }

    func endFreizeit() {
        freizeit = nil
    }

    func routineKey(_ id: UUID, _ day: Date) -> String { "routine|\(id)|\(TimeFmt.dayKey(day))" }

    /// Sport, Spiele, Übertragungen: kann man, muss man nicht.
    static func looksOptional(_ title: String) -> Bool {
        let t = title.lowercased()
        if ["⚽", "🏀", "🏈", "🏒", "🎾", "🏎", "📺"].contains(where: { title.contains($0) }) { return true }
        if Rx.test("\\b(vs\\.?|gegen)\\b", t) { return true }
        if Rx.test("\\b(fc|sv|vfl|vfb|tsv|bvb|fsv|sc|spvgg|borussia|eintracht|bayern|hertha|union)\\b.*\\s[-–:]\\s", t) { return true }
        if Rx.test("\\b(livestream|übertragung|formel 1|grand prix|bundesliga|champions league)\\b", t) { return true }
        return false
    }

    func isOptional(_ item: CalItem) -> Bool {
        if let o = overrides[item.id]?.optional { return o }
        if (settings.optionalCalendars ?? []).contains(item.calendarID) { return true }
        return Store.looksOptional(item.rawTitle)
    }

    func status(of a: DayAnchor) -> AnchorStatus {
        if a.hidden { return .info }
        return a.optional ? .optional : .fix
    }

    func setStatus(_ s: AnchorStatus, for a: DayAnchor) {
        var o = overrides[a.key] ?? EventOverride()
        o.mine = s != .info
        o.optional = s == .optional
        overrides[a.key] = o
    }

    func setImportant(_ on: Bool, for a: DayAnchor) {
        if a.source == .termin, let id = UUID(uuidString: a.key), let i = index(id) {
            tasks[i].isPick = on
            return
        }
        var o = overrides[a.key] ?? EventOverride()
        o.important = on
        overrides[a.key] = o
    }

    func setMinute(_ m: Int?, for a: DayAnchor) {
        if a.source == .termin, let id = UUID(uuidString: a.key), let i = index(id) {
            tasks[i].time = m
            return
        }
        setOverride(a.key, minute: m)
    }

    func setCalendarOptional(_ id: String, _ on: Bool) {
        var list = settings.optionalCalendars ?? []
        list.removeAll { $0 == id }
        if on { list.append(id) }
        settings.optionalCalendars = list
    }

    func phaseCovers(_ day: Date) -> Bool {
        guard let p = phase else { return false }
        let cal = Calendar.german
        return day >= cal.startOfDay(for: p.start) && day <= cal.startOfDay(for: p.end)
    }

    func tasks(on day: Date) -> [TaskItem] {
        tasks.filter { !$0.isDone && !$0.parked && $0.day == day && $0.kind != .gedanke }
    }

    func doneTasks(on day: Date) -> [TaskItem] {
        tasks.filter { t in
            guard let d = t.doneAt else { return false }
            return Calendar.german.isDate(d, inSameDayAs: day)
        }
    }

    var bufferFactor: Double {
        let recent = ratios.suffix(20)
        guard recent.count >= 3 else { return 1.2 }
        let avg = recent.reduce(0, +) / Double(recent.count)
        return min(1.8, max(1.0, avg))
    }

    var prepMinutes: Int {
        let recent = prepSamples.suffix(5)
        guard !recent.isEmpty else { return 12 }
        return Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded())
    }

    func plan(_ day: Date, extra: [TaskItem] = []) -> DayPlanResult {
        let isToday = day == today
        let list = tasks(on: day) + extra
        let fixed = list.filter { $0.time != nil && $0.kind != .termin && !$0.isTrip }
        let flexible = list.filter { $0.time == nil && $0.afterLeo != true }
        let startMin = isToday ? max(settings.dayStartHour * 60, nowMinute) : settings.dayStartHour * 60
        return DayPlanner.plan(anchors: anchors(on: day), fixed: fixed, flexible: flexible,
                               buffer: bufferFactor, prep: prepMinutes,
                               from: startMin, to: settings.dayEndHour * 60,
                               now: isToday ? nowMinute : nil)
    }

    // MARK: Haushalt

    func dueChores(on day: Date) -> [Chore] {
        chores.filter { c in
            c.dueDate() <= day && !tasks.contains { $0.choreID == c.id && !$0.isDone }
        }
    }

    func task(for chore: Chore, day: Date?) -> TaskItem {
        TaskItem(title: chore.title, kind: .aufgabe, minutes: chore.minutes, day: day, steps: chore.steps, choreID: chore.id)
    }

    func planChore(_ chore: Chore, day: Date) {
        if let i = tasks.firstIndex(where: { $0.choreID == chore.id && !$0.isDone }) {
            tasks[i].day = day
            tasks[i].parked = false
        } else {
            tasks.append(task(for: chore, day: day))
        }
    }

    // MARK: Aufgaben

    func index(_ id: UUID) -> Int? { tasks.firstIndex { $0.id == id } }

    func task(_ id: UUID?) -> TaskItem? {
        guard let id else { return nil }
        return tasks.first { $0.id == id }
    }

    func add(_ t: TaskItem) { tasks.append(t) }

    func update(_ t: TaskItem) {
        if let i = index(t.id) { tasks[i] = t }
    }

    func delete(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        if activeTaskID == id { activeTaskID = nil }
    }

    func start(_ id: UUID) {
        guard let i = index(id) else { return }
        if tasks[i].startedAt == nil { tasks[i].startedAt = Date() }
        activeTaskID = id
        lastProgress = Date()
        stallMuted = false
        tab = .machen
        scheduleStallCheck()
    }

    func progress() {
        lastProgress = Date()
        scheduleStallCheck()
    }

    func complete(_ id: UUID) {
        guard let i = index(id) else { return }
        var t = tasks[i]
        t.doneAt = Date()
        if let s = t.startedAt {
            let mins = max(1, Int(Date().timeIntervalSince(s) / 60))
            t.actualMinutes = mins
            if t.minutes > 0 && mins < 600 {
                ratios.append(Double(mins) / Double(max(t.minutes, 1)))
                if ratios.count > 40 { ratios.removeFirst(ratios.count - 40) }
            }
        }
        tasks[i] = t
        if let cid = t.choreID, let ci = chores.firstIndex(where: { $0.id == cid }) {
            chores[ci].lastDone = Date()
        }
        if activeTaskID == id {
            activeTaskID = nil
            lastFinished = t
            Notify.cancel(["stall"])
        }
        Haptics.success()
    }

    func park(_ id: UUID) {
        guard let i = index(id) else { return }
        tasks[i].parked = true
        tasks[i].day = nil
        tasks[i].slot = nil
        if activeTaskID == id { activeTaskID = nil }
    }

    var parkedTasks: [TaskItem] { tasks.filter { $0.parked && !$0.isDone } }
    var inbox: [TaskItem] { tasks.filter { !$0.isDone && !$0.parked && $0.day == nil && $0.kind == .aufgabe } }
    var errands: [TaskItem] { tasks.filter { !$0.isDone && $0.kind == .besorgung } }
    var thoughts: [TaskItem] { tasks.filter { !$0.isDone && $0.kind == .gedanke } }

    func companion(for t: TaskItem) -> Companion {
        t.companion ?? companions[t.title.lowercased()] ?? (t.isDesk ? .youtube : .podcast)
    }

    func setCompanion(_ c: Companion, for t: TaskItem) {
        var t2 = t
        t2.companion = c
        update(t2)
        companions[t.title.lowercased()] = c
    }

    // MARK: Hängen geblieben

    func scheduleStallCheck() {
        Notify.cancel(["stall"])
        guard !stallMuted, let id = activeTaskID, let t = task(id), let last = lastProgress else { return }
        let at = last.addingTimeInterval(Double(settings.stallMinutes) * 60)
        Notify.schedule(id: "stall", title: "Läuft's noch mit \(t.title)?",
                        body: "Kurze Nachfrage, weil sich gerade nichts bewegt. Deine Begleitung darf weiterlaufen.", at: at)
    }

    var isStalled: Bool {
        guard !stallMuted, activeTaskID != nil, let last = lastProgress else { return false }
        return now.timeIntervalSince(last) >= Double(settings.stallMinutes) * 60
    }

    // MARK: Erinnerungen

    func refreshNotifications() {
        Notify.cancel(["morning", "evening"])
        if settings.morningReminder {
            Notify.daily(id: "morning", title: "Morgen-Planung",
                         body: "Eine Minute: Termine prüfen, Tag verteilen. Dann ist der Kopf frei.", hour: settings.morningHour)
        }
        if settings.eveningReminder {
            Notify.daily(id: "evening", title: "Abend-Planung",
                         body: "Zwei Minuten für morgen: Anker, drei Dinge, Startrampe.", hour: settings.eveningHour)
        }
        Notify.cancel(leaveIDs)
        leaveIDs = []
        guard settings.leaveWarnings else { return }
        for day in [today, tomorrow] {
            let nextFree = day == today && activeFreizeit != nil
                ? fixedAnchors(on: day).first { $0.minute > nowMinute }?.id : nil
            for a in fixedAnchors(on: day) where a.travel > 0 || a.id == nextFree {
                // Ohne Weg: 5 Minuten vorher bereit sein
                let away = a.travel > 0 ? a.minute - a.travel - prepMinutes : a.minute - 5
                guard let base = Calendar.german.date(byAdding: .minute, value: away, to: day) else { continue }
                // In der Freizeit gibt es mehr und deutlichere Hinweise
                let free = a.id == nextFree
                let w = LeaveWords.of(free ? activeFreizeit?.kind : nil)
                var steps: [(Int, String)] = [
                    (-15, "Noch 15 Minuten, dann \(w.stop.lowercasedFirst). \(w.noNew)"),
                    (-5, "Noch 5 Minuten. \(w.lastBit)"),
                    (0, "Jetzt: \(a.travel > 0 ? w.stopNow : w.stop + ".") \(a.title) um \(TimeFmt.hm(a.minute))" + (a.live ? ", Fahrt gerade \(a.drive) Min." : ".")),
                ]
                if a.travel > 0 {
                    steps.append((prepMinutes, "Jetzt losfahren. Dann bist du \(a.early > 0 ? "\(a.early) Min vor" : "pünktlich um") \(TimeFmt.hm(a.minute)) da."))
                }
                if let t = trip(a.tripID) {
                    steps.insert((-10, "Zeit für „Habe ich alles?“. Die Liste für \(t.title) liegt in Tagwerk bereit."), at: 1)
                    // Unterwegs: rechtzeitig weiter zum nächsten Halt
                    if let p = tripPlan(t) {
                        for leg in p.legs.dropFirst() {
                            let prev = p.legs[leg.index - 1]
                            guard let at = Calendar.german.date(byAdding: .minute, value: prev.leave - 5, to: day) else { continue }
                            let nid = "leave-\(TimeFmt.dayKey(day))-\(a.id)-stop\(leg.index)"
                            leaveIDs.append(nid)
                            Notify.schedule(id: nid, title: "Gleich weiter: \(leg.stop.displayName)",
                                            body: "In 5 Minuten los, \(leg.drive) Min Fahrt. Dann bist du um \(TimeFmt.hm(leg.arrive)) dort." + (leg.stop.todo.isEmpty ? "" : " Dort: \(leg.stop.todo)."),
                                            at: at)
                        }
                    }
                }
                if free {
                    steps.insert((-30, "Freizeit läuft. In 30 Minuten heißt es \(w.stop.lowercasedFirst) für \(a.title)."), at: 0)
                    steps.append((2, "Noch dran? \(w.stopNow) Jede Minute fehlt dir bei \(a.title)."))
                    steps.append((4, "Jetzt wirklich: \(w.stopNow) Sonst wird es knapp."))
                }
                for (off, text) in steps {
                    let date = base.addingTimeInterval(Double(off) * 60)
                    let nid = "leave-\(TimeFmt.dayKey(day))-\(a.id)-\(off)"
                    leaveIDs.append(nid)
                    Notify.schedule(id: nid,
                                    title: "Aufbruch: \(a.title)", body: text, at: date)
                }
            }
        }
    }
}
