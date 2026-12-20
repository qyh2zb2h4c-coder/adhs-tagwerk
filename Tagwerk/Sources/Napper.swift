import Foundation
import SwiftUI
import AppIntents
import UserNotifications

// MARK: - Daten

/// Ein Schlaf von Kind, so wie Tagwerk ihn aus Napper mitbekommen hat.
struct LeoSleep: Codable, Hashable {
    var start: Date
    var end: Date? = nil
}

/// Letzter Stand aus Napper. Napper bleibt die Quelle, Tagwerk merkt sich nur das Nötigste.
struct LeoData: Codable, Hashable {
    var state: String? = nil
    var asleep: Bool? = nil
    var since: Date? = nil
    var nextSleep: Date? = nil
    var fetched: Date? = nil
    /// „Since“ des Aufwachens, für das schon gemeldet wurde
    var notifiedSince: Date? = nil
    var sleeps: [LeoSleep]? = nil
    /// Napper „Next sleep“ als Text, so wie es ankommt
    var nextInfo: String? = nil
    /// Geplante Dauer des nächsten Schlafs, falls Napper sie liefert
    var nextPlanMinutes: Int? = nil
}

enum NapperAlert: String, Codable, CaseIterable, Identifiable {
    case immer, termin, nie
    var id: String { rawValue }
    var label: String {
        switch self {
        case .immer: return "Immer"
        case .termin: return "Nur bei Termin"
        case .nie: return "Nie"
        }
    }
}

// MARK: - Kurzbefehle-Aktion

/// Wird vom Kurzbefehl aufgerufen: Napper „Aktueller Schlafstatus“ → diese Aktion.
/// Läuft im Hintergrund, Tagwerk öffnet sich dabei nicht.
struct LeoStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Schlafstatus melden"
    static var description = IntentDescription("Gibt Tagwerk den aktuellen Schlafstatus aus Napper. Tagwerk erkennt daraus, wann dein Kind aufwacht, und plant den Tag danach.")
    static var openAppWhenRun = false

    @Parameter(title: "Status", description: "Napper › Schlafstatus › State")
    var state: String

    @Parameter(title: "Seit", description: "Napper › Schlafstatus › Since")
    var since: Date?

    @Parameter(title: "Nächster Schlaf", description: "Napper › Schlafstatus › Next sleep at")
    var nextSleep: Date?

    @Parameter(title: "Nächster Schlaf (Details)", description: "Napper › Schlafstatus › Next sleep")
    var nextInfo: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Schlafstatus \(\.$state) seit \(\.$since) melden") {
            \.$nextSleep
            \.$nextInfo
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        Store.shared.reportLeo(state: state, since: since, next: nextSleep, nextInfo: nextInfo)
        return .result()
    }
}

// MARK: - Logik

extension Store {
    var napperOn: Bool { settings.napperOn ?? false }
    var kidLabel: String { (settings.kidName?.isEmpty == false) ? settings.kidName! : "Baby" }

    static func isAsleep(_ raw: String) -> Bool {
        // Groß/klein und Umlaute egal: „Schläft“, „Schläfchen“, „Nickerchen“, „Napping“ …
        let s = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        if s.contains("wach") || s.contains("awake") { return false }
        let sleepWords = ["schlaf", "sleep", "nap", "nicker", "ruht"]
        return sleepWords.contains { s.contains($0) }
    }

    /// Nimmt einen neuen Stand aus Napper entgegen und erkennt Schläft → Wach.
    func reportLeo(state raw: String, since rawSince: Date?, next: Date?, nextInfo: String? = nil) {
        let nowDate = Date()
        now = nowDate
        let asleep = Store.isAsleep(raw)
        // Eine reine Uhrzeit landet manchmal auf heute, obwohl sie gestern war
        var since = rawSince
        if let s = since, s > nowDate.addingTimeInterval(120) { since = s.addingTimeInterval(-86400) }

        var d = leo
        let prevAsleep = d.asleep
        let prevSince = d.since
        var sleeps = d.sleeps ?? []
        let at = since ?? nowDate
        if asleep {
            if let i = sleeps.lastIndex(where: { $0.end == nil }) {
                if abs(sleeps[i].start.timeIntervalSince(at)) > 120 {
                    sleeps[i].end = max(sleeps[i].start, at)
                    sleeps.append(LeoSleep(start: at))
                }
            } else if !sleeps.contains(where: { abs($0.start.timeIntervalSince(at)) < 120 }) {
                sleeps.append(LeoSleep(start: at))
            }
        } else if let i = sleeps.lastIndex(where: { $0.end == nil }) {
            sleeps[i].end = max(sleeps[i].start, at)
        }
        let cutoff = nowDate.addingTimeInterval(-21 * 86400)
        sleeps.removeAll { $0.start < cutoff }

        let woke: Bool = {
            guard !asleep else { return false }
            if let s = since, nowDate.timeIntervalSince(s) > 60 * 60 { return false }
            if prevAsleep == true { return true }
            // Unbekannt vorher, oder ein kurzer Schlaf zwischen zwei Abfragen
            guard let s = since, nowDate.timeIntervalSince(s) < 20 * 60 else { return false }
            if let p = prevSince, abs(p.timeIntervalSince(s)) < 60 { return false }
            return true
        }()
        let key = since ?? nowDate
        let already = d.notifiedSince.map { abs($0.timeIntervalSince(key)) < 120 } ?? false

        d.state = raw
        d.asleep = asleep
        d.since = since
        d.nextSleep = next
        d.fetched = nowDate
        d.sleeps = sleeps
        d.nextInfo = nextInfo
        d.nextPlanMinutes = nextInfo.flatMap { Store.planMinutes($0, start: next) }
        if woke && !already && napperOn { d.notifiedSince = key }
        leo = d
        if woke && !already && napperOn { leoWoke() }
    }

    /// Termine, die auf Kindes Aufwachen warten und noch keine Uhrzeit haben
    var waitingForLeo: [TaskItem] {
        tasks.filter { $0.afterLeo == true && $0.leoTimed != true && !$0.isDone && $0.day == today }
    }

    /// Weg + Puffer + Fertigmachen, bis man am Ziel ist
    func leoLeadMinutes(_ t: TaskItem) -> (lead: Int, travel: Int) {
        var x = t
        x.time = nowMinute
        var travel = 0
        if x.isTrip, let p = TripMath.plan(x, day: today, cache: travelCache) {
            travel = p.firstDrive + p.early + p.kidBuffer
        }
        return (5 + prepMinutes + travel, travel)
    }

    var isWorkToday: Bool {
        anchors.contains { $0.isWork == true && applies($0, today) } || bookings.contains { $0.day == today }
    }

    private func leoWoke() {
        var timed: [(TaskItem, Int)] = []
        for t in waitingForLeo {
            var x = t
            let (lead, travel) = leoLeadMinutes(t)
            let arrive = ((nowMinute + lead + 4) / 5) * 5
            x.time = arrive
            x.leoTimed = true
            update(x)
            timed.append((x, arrive - travel))
        }
        if !timed.isEmpty { refreshNotifications() }

        let hour = Calendar.german.component(.hour, from: now)
        if hour >= 19 || hour < 6 { return }
        let mode = settings.napperAlert ?? .immer
        if mode == .nie { return }
        if (settings.napperQuietWork ?? true) && isWorkToday && timed.isEmpty { return }
        let next = fixedAnchors(on: today).first { $0.minute > nowMinute && $0.minute - nowMinute <= 150 }
        if mode == .termin && timed.isEmpty && next == nil { return }

        let body: String
        if let first = timed.first {
            let t = first.0, leave = first.1
            body = t.isTrip
                ? "Mach dich fertig, damit ihr rechtzeitig zu \(t.title) kommt. Los um \(TimeFmt.hm(leave))."
                : "Mach dich fertig für \(t.title). Bereit um \(TimeFmt.hm(leave))."
        } else if let a = next {
            body = "Als Nächstes: \(a.title) um \(TimeFmt.hm(a.minute)). Du hast jetzt etwas Zeit zum Fertigmachen."
        } else {
            body = "Du hast jetzt wieder etwas Planungsspielraum."
        }
        Notify.now(id: "leo-wake", title: "\(kidLabel) ist wach!", body: body)
    }

    /// Liest eine Dauer („1 Std 30 Min“, „90 min“, „1h 30m“) oder ein Ende („7:43 – 9:13“) aus Nappers Text
    static func planMinutes(_ text: String, start: Date?) -> Int? {
        let t = text.lowercased()
        func num(_ pattern: String) -> Int? {
            guard let r = try? NSRegularExpression(pattern: pattern),
                  let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let g = Range(m.range(at: 1), in: t) else { return nil }
            return Int(t[g])
        }
        let h = num(#"(\d+)\s*(?:std|stunde|stunden|h\b|hr|hour)"#)
        let mi = num(#"(\d+)\s*(?:min|minute|minuten|m\b)"#)
        if h != nil || mi != nil {
            let total = (h ?? 0) * 60 + (mi ?? 0)
            return (10...300).contains(total) ? total : nil
        }
        // Zwei Uhrzeiten: Beginn und Ende
        if let r = try? NSRegularExpression(pattern: #"(\d{1,2}):(\d{2})"#) {
            let ms = r.matches(in: t, range: NSRange(t.startIndex..., in: t))
            if ms.count >= 2 {
                func minute(_ m: NSTextCheckingResult) -> Int? {
                    guard let a = Range(m.range(at: 1), in: t), let b = Range(m.range(at: 2), in: t),
                          let hh = Int(t[a]), let mm = Int(t[b]) else { return nil }
                    return hh * 60 + mm
                }
                if let a = minute(ms[0]), let b = minute(ms[1]) {
                    let d = (b - a + 1440) % 1440
                    return (10...300).contains(d) ? d : nil
                }
            }
        }
        return nil
    }

    /// Geplante Länge des nächsten Schlafs: von Napper, sonst aus Kindes letzten Tagen
    var nextNapMinutes: Int { leo.nextPlanMinutes ?? typicalNapMinutes }

    /// Übliche Länge eines Tagschlafs aus den letzten zwei Wochen, sonst 90 Minuten
    var typicalNapMinutes: Int {
        let cal = Calendar.german
        let from = now.addingTimeInterval(-14 * 86400)
        let lens = (leo.sleeps ?? []).compactMap { s -> Int? in
            guard let e = s.end, s.start > from else { return nil }
            let h = cal.component(.hour, from: s.start)
            guard h >= 7 && h < 18 else { return nil }
            let m = Int(e.timeIntervalSince(s.start) / 60)
            return (20...240).contains(m) ? m : nil
        }.sorted()
        guard lens.count >= 2 else { return 90 }
        return lens[lens.count / 2]
    }

    /// Schlaf, der abends oder nachts beginnt, ist Nachtschlaf
    static func isNight(_ start: Date) -> Bool {
        let h = Calendar.german.component(.hour, from: start)
        return h >= 18 || h < 4
    }

    var leoNightSleep: Bool {
        guard leo.asleep == true, let s = leo.since else { return false }
        return Store.isNight(s)
    }

    /// Übliche Aufwachzeit am Morgen (Minute des Tages) aus den letzten zwei Wochen, nil ohne Daten
    var typicalMorningWake: Int? {
        let from = now.addingTimeInterval(-14 * 86400)
        let ends = (leo.sleeps ?? []).compactMap { s -> Int? in
            guard let e = s.end, s.start > from, Store.isNight(s.start) else { return nil }
            let m = TimeFmt.minuteOfDay(e)
            return (4 * 60...10 * 60).contains(m) ? m : nil
        }.sorted()
        guard !ends.isEmpty else { return nil }
        return ends[ends.count / 2]
    }

    /// Voraussichtliches Aufwachen, tagsüber und nachts
    var leoExpectedWake: Date? {
        guard leo.asleep == true, let s = leo.since else { return nil }
        if Store.isNight(s) {
            let m = typicalMorningWake ?? (6 * 60 + 30)
            let cal = Calendar.german
            var day = cal.startOfDay(for: s)
            if cal.component(.hour, from: s) >= 18 { day = cal.date(byAdding: .day, value: 1, to: day) ?? day }
            return cal.date(byAdding: .minute, value: m, to: day)
        }
        return s.addingTimeInterval(Double(typicalNapMinutes) * 60)
    }

    /// Schläft Kind deutlich länger als sonst, während ein Termin wartet?
    var leoSleepsLong: Bool {
        guard napperOn, let w = leoExpectedWake, !waitingForLeo.isEmpty else { return false }
        return now > w.addingTimeInterval(20 * 60)
    }

    var leoIsStale: Bool {
        guard let f = leo.fetched else { return true }
        return now.timeIntervalSince(f) > 40 * 60
    }
}

extension Notify {
    static func now(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        center.removeDeliveredNotifications(withIdentifiers: [id])
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
    }
}

// MARK: - Heute: Kind-Karte

struct LeoCard: View {
    @Environment(Store.self) private var store
    @State private var hideLong = false

    var body: some View {
        if store.napperOn {
            VStack(alignment: .leading, spacing: 12) {
                if store.leo.fetched == nil {
                    setupCard
                } else {
                    statusCard
                    if store.leoSleepsLong && !hideLong { longCard }
                    ForEach(store.waitingForLeo) { t in waitingCard(t) }
                    if store.leo.asleep == true && !store.leoNightSleep { sleepIdeas }
                }
            }
        }
    }

    private var setupCard: some View {
        Button { store.tab = .ich } label: {
            HStack(spacing: 12) {
                Image(systemName: "moon.zzz.fill").font(.title2).foregroundStyle(TW.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Napper ist noch nicht verbunden").font(.headline).foregroundStyle(TW.ink)
                    Text("Unter Ich › \(store.kidLabel) & Napper steht, wie der Kurzbefehl geht.").font(.subheadline).foregroundStyle(TW.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(TW.muted)
            }
            .card(TW.blueSoft)
        }
        .buttonStyle(.plain)
    }

    private var statusCard: some View {
        let l = store.leo
        let asleep = l.asleep == true
        let name = store.kidLabel
        let title: String
        let sub: String
        if asleep {
            title = "\(name) schläft" + (l.since.map { " seit \(TimeFmt.hm(TimeFmt.minuteOfDay($0)))" } ?? "")
            if let w = store.leoExpectedWake {
                let at = TimeFmt.hm(TimeFmt.minuteOfDay(w))
                if store.leoNightSleep {
                    sub = "Nachtschlaf · wach ca. \(at)" + (store.typicalMorningWake == nil ? " (geschätzt)" : " · aus den letzten Tagen")
                } else {
                    sub = store.now > w ? "schläft länger als sonst" : "wach ca. ab \(at) · aus den letzten Tagen"
                }
            } else {
                sub = "schläft"
            }
        } else {
            title = "\(name) ist wach" + (l.since.map { " seit \(TimeFmt.hm(TimeFmt.minuteOfDay($0)))" } ?? "")
            if let n = l.nextSleep, n > store.now {
                sub = "nächster Schlaf ca. \(TimeFmt.hm(TimeFmt.minuteOfDay(n))) · Napper-Prognose"
            } else {
                sub = "nächsten Schlaf kennt Napper gerade nicht"
            }
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: asleep ? "moon.zzz.fill" : "sun.max.fill")
                    .font(.title3.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(asleep ? TW.blue : TW.orange, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(TW.ink)
                    Text(sub).font(.subheadline).foregroundStyle(TW.muted)
                }
            }
            LeoStats()
            LeoStrip()
            HStack(spacing: 6) {
                Circle().fill(store.leoIsStale ? TW.orange : Color.green).frame(width: 8, height: 8)
                Text(store.leoIsStale
                     ? "Zuletzt aus Napper um \(TimeFmt.hm(TimeFmt.minuteOfDay(l.fetched ?? store.now))). Läuft der Kurzbefehl?"
                     : "Live aus Napper · zuletzt \(TimeFmt.hm(TimeFmt.minuteOfDay(l.fetched ?? store.now)))")
                    .font(.caption).foregroundStyle(TW.muted)
            }
        }
        .card()
    }

    private var longCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(store.kidLabel) schläft noch. \(store.waitingForLeo.first?.title ?? "Der Termin") wird heute knapp.")
                .font(.subheadline.weight(.semibold))
            Text("Kein Problem, du entscheidest. Tagwerk wartet sonst einfach weiter.")
                .font(.subheadline).foregroundStyle(TW.muted)
            HStack(spacing: 8) {
                Button("Weiter warten") { hideLong = true }
                    .buttonStyle(.borderedProminent).tint(TW.orange).foregroundStyle(TW.ink)
                if let t = store.waitingForLeo.first {
                    Button("Morgen") {
                        var x = t
                        x.day = store.tomorrow
                        store.update(x)
                    }
                    .buttonStyle(.bordered).tint(TW.ink)
                    Button("Auslassen") { store.park(t.id) }
                        .buttonStyle(.bordered).tint(TW.ink)
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .card(TW.orangeSoft)
    }

    private func waitingCard(_ t: TaskItem) -> some View {
        let lead = store.leoLeadMinutes(t)
        let wake = store.leo.asleep == true ? store.leoExpectedWake : nil
        let leaveText: String = {
            if let w = wake {
                let m = TimeFmt.minuteOfDay(w) + lead.lead - lead.travel
                return "Los ca. \(TimeFmt.hm(m))"
            }
            return "Wartet auf \(store.kidLabel)"
        }()
        return VStack(alignment: .leading, spacing: 4) {
            Text("Wenn \(store.kidLabel) wach ist").font(.caption).foregroundStyle(TW.muted)
            Text(t.title).font(.headline)
            Text(leaveText).font(.title2.weight(.heavy))
            Text(lead.travel > 0
                 ? "Fahrt und Puffer \(lead.travel) Min, Fertigmachen \(store.prepMinutes) Min. Die genaue Zeit kommt, sobald \(store.kidLabel) aufwacht."
                 : "Fertigmachen \(store.prepMinutes) Min. Die genaue Zeit kommt, sobald \(store.kidLabel) aufwacht.")
                .font(.subheadline).foregroundStyle(TW.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(TW.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(TW.orange, lineWidth: 2))
    }

    /// Ruhige Aufgaben, die in Kindes Schlaf passen
    @ViewBuilder private var sleepIdeas: some View {
        let left: Int = {
            guard let w = store.leoExpectedWake else { return 45 }
            return max(10, Int(w.timeIntervalSince(store.now) / 60))
        }()
        let list = (store.tasks(on: store.today) + store.inbox)
            .filter { !$0.isDone && $0.kind == .aufgabe && $0.afterLeo != true && $0.time == nil && $0.minutes <= left }
            .sorted { ($0.isDesk ? 0 : 1, $0.minutes) < ($1.isDesk ? 0 : 1, $1.minutes) }
        let unique = list.reduce(into: [TaskItem]()) { acc, t in if !acc.contains(where: { $0.id == t.id }) { acc.append(t) } }
        if store.leoExpectedWake != nil, !unique.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Passt in \(store.kidLabel)s Schlaf", trailing: "ca. \(left) Min")
                VStack(spacing: 0) {
                    ForEach(Array(unique.prefix(2))) { t in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(.body.weight(.semibold))
                                Text("\(t.minutes) Min" + (t.isDesk ? " · am Schreibtisch" : "")).font(.caption).foregroundStyle(TW.muted)
                            }
                            Spacer()
                            Button("Starten") { store.start(t.id) }
                                .buttonStyle(.bordered).tint(TW.orangeDark)
                        }
                        .padding(.vertical, 8)
                    }
                    Text("Nur Vorschläge. Pause machen zählt genauso.")
                        .font(.caption).foregroundStyle(TW.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .card()
            }
        }
    }
}

/// Drei Zahlen: aktuelle Dauer, Wachphase, nächster Schlaf
struct LeoStats: View {
    @Environment(Store.self) private var store

    var body: some View {
        let l = store.leo
        let now = store.now
        let asleep = l.asleep == true
        let mins: (Date) -> Int = { max(0, Int(now.timeIntervalSince($0) / 60)) }
        let current = l.since.map { TimeFmt.duration(mins($0)) } ?? "–"
        let next = l.nextSleep.flatMap { $0 > now ? $0 : nil }
        // Wachphase
        let wakeValue: String
        let wakeSub: String
        if asleep {
            if let w = store.leoExpectedWake {
                wakeValue = "ab ca. \(TimeFmt.hm(TimeFmt.minuteOfDay(w)))"
                let left = Int(w.timeIntervalSince(now) / 60)
                wakeSub = left > 0 ? "in \(TimeFmt.duration(left))" : "schläft länger"
            } else {
                wakeValue = "–"; wakeSub = "unbekannt"
            }
        } else if let n = next, let s = l.since {
            wakeValue = TimeFmt.duration(max(0, Int(n.timeIntervalSince(s) / 60)))
            wakeSub = "noch \(TimeFmt.duration(max(0, Int(n.timeIntervalSince(now) / 60))))"
        } else {
            wakeValue = "–"; wakeSub = "ohne Prognose"
        }
        // Nächster Schlaf
        let nextValue: String
        let nextSub: String
        if let n = next {
            let a = TimeFmt.minuteOfDay(n)
            nextValue = "\(TimeFmt.hm(a))–\(TimeFmt.hm(a + store.nextNapMinutes))"
            nextSub = "ca. \(TimeFmt.duration(store.nextNapMinutes))" + (l.nextPlanMinutes == nil ? " (geschätzt)" : "")
        } else {
            nextValue = "–"; nextSub = asleep ? "nach dem Aufwachen" : "keine Prognose"
        }
        return HStack(spacing: 8) {
            tile(asleep ? "Schläft seit" : "Wach seit", current, l.since.map { "seit \(TimeFmt.hm(TimeFmt.minuteOfDay($0)))" } ?? "")
            tile("Wachphase", wakeValue, wakeSub)
            tile("Nächster Schlaf", nextValue, nextSub)
        }
    }

    private func tile(_ label: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(TW.muted)
            Text(value).font(.subheadline.weight(.heavy)).foregroundStyle(TW.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(sub).font(.caption2).foregroundStyle(TW.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(TW.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Tagesstreifen: wach und schlafen, von Tagesbeginn bis Tagesende
struct LeoStrip: View {
    @Environment(Store.self) private var store

    private struct Seg: Identifiable {
        let id = UUID()
        var from: Int
        var to: Int
        var guess: Bool
    }

    var body: some View {
        let start = store.settings.dayStartHour * 60
        let end = max(store.settings.dayEndHour * 60, start + 60)
        let segs = segments(start: start, end: end)
        let nowM = store.nowMinute
        VStack(spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                let x: (Int) -> CGFloat = { m in CGFloat(min(max(m, start), end) - start) / CGFloat(end - start) * w }
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10).fill(TW.orangeSoft)
                    ForEach(segs) { s in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(s.guess ? TW.blueSoft : TW.blue)
                            .overlay {
                                if s.guess {
                                    RoundedRectangle(cornerRadius: 4).strokeBorder(TW.blue, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                }
                            }
                            .frame(width: max(3, x(s.to) - x(s.from)))
                            .offset(x: x(s.from))
                    }
                    if nowM >= start && nowM <= end {
                        Capsule().fill(TW.ink).frame(width: 3).offset(x: x(nowM) - 1.5)
                    }
                }
            }
            .frame(height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack {
                ForEach(ticks(start: start, end: end), id: \.self) { h in
                    Text("\(h)").font(.caption2).foregroundStyle(TW.muted)
                    if h != ticks(start: start, end: end).last { Spacer() }
                }
            }
            HStack(spacing: 12) {
                legend(TW.orangeSoft, "wach")
                legend(TW.blue, "schläft")
                legend(TW.blueSoft, "ungefähr")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tagesstreifen mit \(store.kidLabel)s Schlaf")
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 12, height: 8)
            Text(t).font(.caption2).foregroundStyle(TW.muted)
        }
    }

    private func ticks(start: Int, end: Int) -> [Int] {
        let a = start / 60, b = end / 60
        let step = max(1, (b - a) / 4)
        var out = Array(stride(from: a, through: b, by: step))
        if out.last != b { out.append(b) }
        return out
    }

    private func segments(start: Int, end: Int) -> [Seg] {
        let cal = Calendar.german
        let day = store.today
        let nowM = store.nowMinute
        func m(_ d: Date) -> Int {
            if d < day { return 0 }
            if !cal.isDate(d, inSameDayAs: day) { return 24 * 60 }
            return TimeFmt.minuteOfDay(d)
        }
        var out: [Seg] = []
        for s in store.leo.sleeps ?? [] {
            let a = m(s.start)
            if let e = s.end {
                let b = m(e)
                if b > start && a < end { out.append(Seg(from: a, to: b, guess: false)) }
            } else {
                // Läuft noch: bis jetzt sicher, danach ungefähr
                out.append(Seg(from: a, to: nowM, guess: false))
                if let w = store.leoExpectedWake, m(w) > nowM {
                    out.append(Seg(from: nowM, to: m(w), guess: true))
                }
            }
        }
        // Nächster Schlaf laut Napper
        if store.leo.asleep != true, let n = store.leo.nextSleep, n > store.now, cal.isDate(n, inSameDayAs: day) {
            let a = m(n)
            out.append(Seg(from: a, to: a + store.nextNapMinutes, guess: true))
        }
        return out
    }
}

// MARK: - Ich: Einstellungen und Einrichtung

struct NapperSection: View {
    @Environment(Store.self) private var store

    var body: some View {
        Section {
            Toggle("Napper-Verbindung", isOn: Binding(
                get: { store.settings.napperOn ?? false },
                set: { store.settings.napperOn = $0 }))
                .tint(TW.orange)
            if store.napperOn {
                Picker("Aufwach-Meldung", selection: Binding(
                    get: { store.settings.napperAlert ?? .immer },
                    set: { store.settings.napperAlert = $0 })) {
                    ForEach(NapperAlert.allCases) { a in Text(a.label).tag(a) }
                }
                Toggle("An Arbeitstagen nur Status", isOn: Binding(
                    get: { store.settings.napperQuietWork ?? true },
                    set: { store.settings.napperQuietWork = $0 }))
                    .tint(TW.orange)
                NavigationLink {
                    NapperSetupView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kurzbefehl einrichten")
                        Text(lastText).font(.caption).foregroundStyle(TW.muted)
                    }
                }
            }
        } header: {
            Text("\(store.kidLabel) & Napper")
        } footer: {
            Text("Tagwerk liest \(store.kidLabel)s Schlafstatus über einen Kurzbefehl aus Napper und plant freie Tage um Schlaf und Wachphasen. Tagwerk trägt nie etwas in Napper ein. Zwischen 19 und 6 Uhr kommt keine Meldung.")
        }
    }

    private var lastText: String {
        guard let f = store.leo.fetched else { return "Noch keine Daten angekommen" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_DE")
        df.dateFormat = "EEE, HH:mm"
        return "Zuletzt: \(df.string(from: f)) · \(store.leo.state ?? "")"
    }
}

struct NapperSetupView: View {
    @Environment(Store.self) private var store

    private let steps: [(String, String)] = [
        ("Kurzbefehl anlegen", "Kurzbefehle öffnen › Plus › neuer Kurzbefehl. Name: „Schlaf für Tagwerk“."),
        ("Napper-Aktion", "Aktion „Aktueller Schlafstatus“ von Napper hinzufügen. „Beim Ausführen anzeigen“ ausschalten."),
        ("Tagwerk-Aktion", "Aktion „Schlafstatus melden“ von Tagwerk darunter hinzufügen. Bei Status die Variable „Schlafstatus“ antippen und „State“ wählen. Bei Seit „Since“, bei Nächster Schlaf „Next sleep at“. Über den Pfeil › bei Nächster Schlaf (Details) „Next sleep“."),
        ("Eine Automation für alles", "Automation › Plus › App › „Wird geöffnet“. Dort Tagwerk UND deine Apps auswählen, die du oft öffnest (z. B. WhatsApp, YouTube, Twitch, Safari, Instagram). „Sofort ausführen“ an, „Bei Ausführung benachrichtigen“ aus › Kurzbefehl „Schlaf für Tagwerk“. Jedes Mal, wenn du eine davon öffnest, holt Tagwerk still den Schlafstatus."),
        ("Optional: feste Zeiten", "Wenn du länger nicht aufs Handy schaust: ein, zwei Automationen „Tageszeit“ zu den üblichen Aufwachzeiten reichen. Kein Muss."),
        ("Testen", "Kurzbefehl einmal antippen. Hier unten steht dann, was angekommen ist.")
    ]

    var body: some View {
        Form {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)")
                            .font(.caption.weight(.heavy)).frame(width: 24, height: 24)
                            .background(TW.orange, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.0).font(.body.weight(.semibold))
                            Text(s.1).font(.subheadline).foregroundStyle(TW.muted)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } footer: {
                Text("Einmal angelegt, läuft alles still im Hintergrund. Napper öffnet sich dabei nicht, und die App, die du öffnen wolltest, startet ganz normal.")
            }
            Section("Angekommen") {
                if let f = store.leo.fetched {
                    LabeledContent("Status", value: store.leo.state ?? "–")
                    LabeledContent("Seit", value: store.leo.since.map { TimeFmt.hm(TimeFmt.minuteOfDay($0)) } ?? "–")
                    LabeledContent("Nächster Schlaf", value: store.leo.nextSleep.map { TimeFmt.hm(TimeFmt.minuteOfDay($0)) } ?? "–")
                    LabeledContent("Next sleep", value: store.leo.nextInfo ?? "–")
                    LabeledContent("Geplante Dauer", value: store.leo.nextPlanMinutes.map { TimeFmt.duration($0) } ?? "nicht erkannt")
                    LabeledContent("Abgerufen", value: TimeFmt.hm(TimeFmt.minuteOfDay(f)))
                    LabeledContent("Erkannt als", value: store.leo.asleep == true ? "schläft" : "wach")
                } else {
                    Text("Noch nichts. Starte den Kurzbefehl einmal.").foregroundStyle(TW.muted)
                }
            }
            Section {
                Button("Test-Meldung schicken") {
                    Notify.now(id: "leo-test", title: "\(store.kidLabel) ist wach!", body: "So sieht die Meldung aus. Echt kommt sie nur, wenn Napper den Wechsel meldet.")
                }
            }
        }
        .navigationTitle("Kurzbefehl einrichten")
        .navigationBarTitleDisplayMode(.inline)
    }
}
