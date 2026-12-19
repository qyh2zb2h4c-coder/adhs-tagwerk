import SwiftUI

/// Nebenjob & Co.: Stunden für einen Tag buchen, mit Rest der Woche.
struct QuotaDayCard: View {
    @Environment(Store.self) private var store
    let day: Date

    var body: some View {
        let list = store.activeQuotas(on: day)
        if !list.isEmpty && !store.isOff(on: day) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(list) { q in QuotaRow(quota: q, day: day) }
            }
            .card()
        }
    }
}

private struct QuotaRow: View {
    @Environment(Store.self) private var store
    let quota: WorkQuota
    let day: Date
    @State private var start = Date()
    @State private var loaded = false

    var body: some View {
        let booked = store.booking(quota, on: day)
        let week = store.bookedMinutes(quota, week: day)
        let rest = max(0, quota.weeklyMinutes - week)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(quota.title) an diesem Tag?").font(.headline)
                Spacer()
                Text("noch \(TimeFmt.duration(rest)) diese Woche").font(.caption.weight(.bold))
                    .foregroundStyle(rest > 0 ? TW.orangeDark : TW.green)
            }
            if let b = booked, b.clockiID != nil {
                HStack {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(TW.violet)
                    Text("\(TimeFmt.hm(b.minute)) bis \(TimeFmt.hm(b.minute + b.minutes)) · aus Clocki").font(.subheadline.weight(.semibold))
                }
            } else {
            HStack(spacing: 6) {
                ForEach([0, 120, 180, 240, 360], id: \.self) { m in
                    let on = (booked?.minutes ?? 0) == m
                    Button {
                        Haptics.tap()
                        store.setBooking(quota, day: day, minute: TimeFmt.minuteOfDay(start), minutes: m)
                    } label: {
                        Text(m == 0 ? "Nein" : "\(m / 60) Std").font(.subheadline.weight(.bold))
                            .foregroundStyle(on ? .white : TW.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                            .background(on ? TW.ink2 : TW.line, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let b = booked {
                DatePicker("Beginn", selection: $start, displayedComponents: .hourAndMinute)
                    .environment(\.locale, Locale(identifier: "de_DE"))
                    .onChange(of: start) { _, new in
                        store.setBooking(quota, day: day, minute: TimeFmt.minuteOfDay(new), minutes: b.minutes)
                    }
                Text("\(TimeFmt.hm(b.minute)) bis \(TimeFmt.hm(b.minute + b.minutes)), Tagwerk plant drumherum.")
                    .font(.caption).foregroundStyle(TW.muted)
            }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let m = booked?.minute ?? 9 * 60
            start = Calendar.german.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }
    }
}

/// Schichten: feste (dauerhaft), einzelne (spontan), Nebenjob, krank/Urlaub, Clocki.
struct WorkEditor: View {
    @Environment(Store.self) private var store
    @State private var addSingle = false
    @State private var showClocki = false

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle("Krank oder Urlaub", isOn: Binding(
                    get: { store.settings.offUntil.map { $0 >= store.today } ?? false },
                    set: { on in store.settings.offUntil = on ? store.today : nil }))
                .tint(TW.orange)
                if let u = store.settings.offUntil, u >= store.today {
                    DatePicker("bis einschließlich", selection: Binding(
                        get: { u }, set: { store.settings.offUntil = Calendar.german.startOfDay(for: $0) }),
                               in: store.today..., displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                }
            } footer: {
                Text("Solange fallen alle Schichten aus dem Plan. Danach kommen sie von selbst zurück.")
            }
            Section {
                ForEach($store.anchors) { $a in
                    if a.isWork == true && !isSingle(a) {
                        NavigationLink {
                            AnchorDetail(anchor: $a)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(a.title): \(TimeFmt.hm(a.minute)) bis \(TimeFmt.hm(a.minute + a.duration))")
                                Text(daysText(a.weekdays) + validText(a)).font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
                .onDelete { idx in deleteWork(idx, single: false) }
                Button("Feste Schicht hinzufügen") {
                    let next = Chore.next(weekday: 2, onOrAfter: store.today, cal: .german)
                    store.anchors.append(AnchorTemplate(title: "Arbeit", minute: 8 * 60, weekdays: [2], travel: 20, duration: 8 * 60,
                                                        validFrom: next, validUntil: nil, isWork: true))
                }
            } header: {
                Text("Feste Schichten, jede Woche")
            } footer: {
                Text("Zum Beispiel Mo und Di 8 Std. Mit „Nur bis“ endet ein Plan, etwa Ende März. Eine Woche vorher fragt Tagwerk nach dem neuen.")
            }
            Section("Einzelne Schichten") {
                ForEach($store.anchors) { $a in
                    if a.isWork == true && isSingle(a), let d = a.validFrom, Calendar.german.startOfDay(for: d) >= store.today {
                        NavigationLink {
                            AnchorDetail(anchor: $a)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(TimeFmt.longDate(d)): \(TimeFmt.hm(a.minute)) bis \(TimeFmt.hm(a.minute + a.duration))")
                                Text(a.title).font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
                .onDelete { idx in deleteWork(idx, single: true) }
                Button("Einzelne Schicht eintragen") { addSingle = true }
            }
            Section {
                ForEach($store.quotas) { $q in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Name", text: $q.title).font(.headline)
                        Stepper("\(TimeFmt.duration(q.weeklyMinutes)) pro Woche", value: $q.weeklyMinutes, in: 60...2400, step: 30)
                        Stepper("Weg: \(q.travel) Min", value: $q.travel, in: 0...90, step: 5)
                    }
                }
                .onDelete { store.quotas.remove(atOffsets: $0) }
                if store.quotas.isEmpty {
                    Button("Nebenjob hinzufügen") {
                        store.quotas.append(WorkQuota(title: "Nebenjob", weeklyMinutes: 6 * 60))
                    }
                }
            } header: {
                Text("Nebenjob: Stunden pro Woche, Tage flexibel")
            } footer: {
                Text("Welche Tage, entscheidest du in der Planung. Tagwerk zeigt, wie viele Stunden diese Woche noch offen sind.")
            }
            Section {
                if store.settings.clockiEnabled == true {
                    HStack {
                        Text("Clocki")
                        Spacer()
                        Text(clockiStatus).font(.caption).foregroundStyle(TW.muted)
                    }
                    Button("Jetzt abgleichen") {
                        store.settings.clockiLastSync = nil
                        ClockiSync.shared.run()
                    }
                    Button("Neu anmelden") { showClocki = true }
                    Button("Clocki trennen", role: .destructive) { store.settings.clockiEnabled = false }
                    clockiAddress
                } else {
                    clockiAddress
                    Button("Mit Clocki verbinden") { showClocki = true }
                        .disabled(ClockiScript.url(store.settings.clockiURL) == nil)
                }
            } header: {
                Text("Nebenjob-Schichten aus Clocki")
            } footer: {
                Text("Einmal in Clocki anmelden, dann holt Tagwerk beim Öffnen deine veröffentlichten Schichten der nächsten 5 Wochen. Die Anmeldung bleibt nur auf deinem iPhone.")
            }
        }
        .navigationTitle("Schichten")
        .sheet(isPresented: $addSingle) { SingleShiftSheet() }
        .sheet(isPresented: $showClocki) { ClockiLoginView() }
    }

    private var clockiAddress: some View {
        TextField("Clocki-Adresse, z. B. clocki.firma.de", text: Binding(
            get: { store.settings.clockiURL ?? ClockiScript.defaultURL },
            set: { store.settings.clockiURL = $0.isEmpty ? nil : $0 }))
            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            .font(.caption)
    }

    private var clockiStatus: String {
        let when = store.settings.clockiLastSync.map { "\(TimeFmt.weekdayShort($0)) \(TimeFmt.hm(TimeFmt.minuteOfDay($0)))" } ?? "noch nie"
        switch store.settings.clockiStatus {
        case "ok": return "abgeglichen \(when)"
        case "nologin": return "für automatische Schichten einmal einloggen"
        case "error": return "Clocki gerade nicht erreichbar"
        case "nourl": return "Clocki-Adresse fehlt"
        default: return "noch nicht abgeglichen"
        }
    }

    private func isSingle(_ a: AnchorTemplate) -> Bool {
        guard let f = a.validFrom, let u = a.validUntil else { return false }
        return Calendar.german.isDate(f, inSameDayAs: u)
    }

    private func deleteWork(_ idx: IndexSet, single: Bool) {
        // idx bezieht sich auf alle Anker (ForEach über store.anchors)
        store.anchors.remove(atOffsets: idx)
    }

    private func daysText(_ w: [Int]) -> String {
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        return [2, 3, 4, 5, 6, 7, 1].filter { w.contains($0) }.map { names[$0 - 1] }.joined(separator: ", ")
    }

    private func validText(_ a: AnchorTemplate) -> String {
        var s = ""
        if let f = a.validFrom { s += " · ab \(TimeFmt.longDate(f))" }
        if let u = a.validUntil { s += " · bis \(TimeFmt.longDate(u))" }
        return s
    }
}

struct SingleShiftSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = "Arbeit"
    @State private var day = Date()
    @State private var start = Calendar.german.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var end = Calendar.german.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var travel = 20

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $title)
                DatePicker("Tag", selection: $day, in: Calendar.german.startOfDay(for: Date())..., displayedComponents: .date)
                DatePicker("Beginn", selection: $start, displayedComponents: .hourAndMinute)
                DatePicker("Ende", selection: $end, displayedComponents: .hourAndMinute)
                Stepper("Weg: \(travel) Min", value: $travel, in: 0...90, step: 5)
            }
            .environment(\.locale, Locale(identifier: "de_DE"))
            .navigationTitle("Einzelne Schicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let d = Calendar.german.startOfDay(for: day)
                        let s = TimeFmt.minuteOfDay(start)
                        var e = TimeFmt.minuteOfDay(end)
                        if e <= s { e += 1440 }
                        store.anchors.append(AnchorTemplate(title: title, minute: s,
                                                            weekdays: [Calendar.german.component(.weekday, from: d)],
                                                            travel: travel, duration: e - s,
                                                            validFrom: d, validUntil: d, isWork: true))
                        store.refreshNotifications()
                        dismiss()
                    }
                }
            }
        }
    }
}

/// Kurzer Clocki-Status für Heute.
struct ClockiStatusLine: View {
    @Environment(Store.self) private var store
    var body: some View {
        if store.settings.clockiEnabled == true {
            let s = store.settings
            let when = s.clockiLastSync.map { TimeFmt.hm(TimeFmt.minuteOfDay($0)) } ?? ""
            let text: String = {
                switch s.clockiStatus {
                case "ok": return "Nebenjob-Schichten aus Clocki · \(when) Uhr"
                case "nologin": return "Für automatische Schichten einmal in Clocki einloggen (Ich › Schichten)"
                case "error": return "Clocki gerade nicht erreichbar"
                case "nourl": return "Clocki-Adresse unter Ich › Schichten eintragen"
                default: return "Clocki wird abgeglichen …"
                }
            }()
            Label(text, systemImage: "arrow.triangle.2.circlepath")
                .font(.caption).foregroundStyle(TW.muted).padding(.horizontal, 4)
        }
    }
}

/// Fragt nach Schichten: wenn noch keine da sind, oder wenn ein fester Plan bald endet.
struct WorkAskCard: View {
    @Environment(Store.self) private var store

    private var endingSoon: AnchorTemplate? {
        let soon = Calendar.german.date(byAdding: .day, value: 7, to: store.today) ?? store.today
        return store.anchors.first { a in
            guard a.isWork == true, let u = a.validUntil, let f = a.validFrom, !Calendar.german.isDate(f, inSameDayAs: u) else { return false }
            let ud = Calendar.german.startOfDay(for: u)
            return ud >= store.today && ud <= soon
        }
    }

    private var hasWork: Bool {
        store.anchors.contains { $0.isWork == true } || !store.quotas.isEmpty
    }

    private var snoozed: Bool {
        if let l = store.settings.workAskLater, l > store.now { return true }
        return false
    }

    var body: some View {
        if !snoozed {
            if let e = endingSoon, let u = e.validUntil {
                card(title: "Deine Schichten ändern sich bald",
                     text: "„\(e.title)“ gilt nur bis \(TimeFmt.longDate(u)). Möchtest du die neuen Schichten eintragen?")
            } else if !hasWork && store.settings.workAskDismissed != true {
                card(title: "Möchtest du deine Schichten eintragen?",
                     text: "Dann plant Tagwerk drumherum: feste Schichten, einzelne Schichten oder Nebenjob-Stunden.")
            }
        }
    }

    private func card(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(TW.muted)
            HStack(spacing: 8) {
                NavigationLink {
                    WorkEditor()
                } label: {
                    Text("Eintragen").font(.subheadline.weight(.heavy)).foregroundStyle(TW.ink)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(TW.orange, in: Capsule())
                }
                Button("Später") {
                    store.settings.workAskLater = Calendar.german.date(byAdding: .day, value: 1, to: store.now)
                }
                .font(.subheadline.weight(.bold)).foregroundStyle(TW.ink)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(TW.line, in: Capsule())
                if !hasWork {
                    Button("Brauche ich nicht") { store.settings.workAskDismissed = true }
                        .font(.subheadline.weight(.bold)).foregroundStyle(TW.muted)
                }
            }
        }
        .card(TW.orangeSoft)
    }
}
