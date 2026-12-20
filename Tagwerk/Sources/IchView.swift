import SwiftUI
import EventKit

struct IchView: View {
    @Environment(Store.self) private var store

    private var weekDone: Int {
        guard let start = Calendar.german.dateInterval(of: .weekOfYear, for: store.now)?.start else { return 0 }
        return store.tasks.filter { ($0.doneAt ?? .distantPast) >= start }.count
    }

    private var timeSense: String {
        let done = store.tasks.filter { $0.actualMinutes != nil && $0.minutes > 0 }
        let short = done.filter { $0.minutes < 15 }.map { Double($0.actualMinutes!) / Double($0.minutes) }
        let long = done.filter { $0.minutes >= 30 }.map { Double($0.actualMinutes!) / Double($0.minutes) }
        guard short.count + long.count >= 3 else {
            return "Zeitgefühl: Sobald du ein paar Aufgaben mit Start und Erledigt gemacht hast, zeigt Tagwerk hier, wie gut deine Schätzungen passen."
        }
        var parts: [String] = []
        if !short.isEmpty {
            let r = short.reduce(0, +) / Double(short.count)
            parts.append(r < 1.25 ? "Bei Aufgaben unter 15 Minuten schätzt du gut." : String(format: "Bei kurzen Aufgaben brauchst du im Schnitt %.1f-mal so lange.", r))
        }
        if !long.isEmpty {
            let r = long.reduce(0, +) / Double(long.count)
            parts.append(String(format: "Bei allem über 30 Minuten brauchst du im Schnitt %.1f-mal so lange.", r))
        }
        return "Zeitgefühl: " + parts.joined(separator: " ")
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        stat("\(weekDone)", "diese Woche geschafft")
                        stat("+\(Int(((store.bufferFactor - 1) * 100).rounded())) %", "dein Puffer")
                        stat("\(store.prepMinutes) Min", "Anziehen bis Auto")
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    Text(timeSense).font(.subheadline).foregroundStyle(TW.muted)
                }
                Section {
                    NavigationLink {
                        WorkEditor()
                    } label: {
                        HStack {
                            Image(systemName: "briefcase.fill").foregroundStyle(TW.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Schichten eintragen").foregroundStyle(TW.ink)
                                Text("Feste, einzelne, Nebenjob, krank/Urlaub").font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
                Section {
                    Button {
                        store.showPhase = true
                    } label: {
                        HStack {
                            Image(systemName: "leaf.fill").foregroundStyle(TW.orange)
                            if let p = store.phase, p.isActive {
                                Text("Übergangsphase: \(p.title), Tag \(p.dayNumber()) von \(p.totalDays)").foregroundStyle(TW.ink)
                            } else {
                                Text("Übergangsphase starten").foregroundStyle(TW.ink)
                            }
                        }
                    }
                }
                Section {
                    TextField("Name des Kindes", text: Binding(
                        get: { store.settings.kidName ?? "" },
                        set: { store.settings.kidName = $0.isEmpty ? nil : $0 }))
                    DatePicker("Geburtsdatum", selection: Binding(
                        get: { store.settings.kidBirth ?? Calendar.german.date(byAdding: .month, value: -18, to: Date())! },
                        set: { store.settings.kidBirth = Calendar.german.startOfDay(for: $0) }),
                               in: ...Date(), displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                    if let age = KidWear.ageText(store.settings.kidBirth) {
                        Text("Gerade \(age) alt").font(.caption).foregroundStyle(TW.muted)
                    }
                    Picker("Meist unterwegs im", selection: Binding(
                        get: { store.settings.kidRide ?? .wagen },
                        set: { store.settings.kidRide = $0 })) {
                        ForEach(KidRide.allCases) { r in Text(r.label).tag(r) }
                    }
                    Toggle("Kalte Hände beachten (z. B. Raynaud)", isOn: Binding(
                        get: { store.settings.coldHands ?? true },
                        set: { store.settings.coldHands = $0 }))
                    .tint(TW.orange)
                    NavigationLink("Anziehen nach Wetter") { KidWearView() }
                    NavigationLink("Ideen für euch zwei") { IdeasView() }
                } header: {
                    Text("Kind")
                } footer: {
                    Text("Für den Kleidungs-Tipp nach Wetter und Alter, die Packliste bei Ausflügen und Ideen, die zum Wetter passen. Warme Ideen kommen zuerst, wenn „Kalte Hände“ an ist.")
                }
                NapperSection()
                Section {
                    SecureField("Google-Places-Schlüssel (optional)", text: Binding(
                        get: { store.settings.googleKey ?? "" },
                        set: { store.settings.googleKey = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.trimmingCharacters(in: .whitespaces) }))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Öffnungszeiten")
                } footer: {
                    Text("Ohne Schlüssel kommen die Öffnungszeiten aus OpenStreetMap, kostenlos. Mit eigenem Schlüssel aus der Google Cloud (Places API) nimmt Tagwerk die genaueren Zeiten von Google, auch an Feiertagen. Der Schlüssel bleibt nur auf deinem iPhone.")
                }
                Section("Planung") {
                    TextField("Dein Name", text: $store.settings.name)
                    Stepper("Morgen-Planung ab \(store.settings.morningHour):00", value: $store.settings.morningHour, in: 4...11)
                    Stepper("Abend-Planung ab \(store.settings.eveningHour):00", value: $store.settings.eveningHour, in: 16...23)
                    Stepper("Tag beginnt \(store.settings.dayStartHour):00", value: $store.settings.dayStartHour, in: 4...12)
                    Stepper("Tag endet \(store.settings.dayEndHour):00", value: $store.settings.dayEndHour, in: 16...24)
                    TextField("Zuhause-Adresse (Start für Fahrzeiten)", text: Binding(
                        get: { store.settings.homeAddress ?? "" },
                        set: { store.settings.homeAddress = $0.isEmpty ? nil : $0 }))
                    Toggle("Kurz vor dem Losfahren ab Standort rechnen", isOn: Binding(
                        get: { store.settings.useLocation ?? false },
                        set: { on in
                            store.settings.useLocation = on
                            if on { Task { await TravelService.shared.requestLocation() } }
                        }))
                    .tint(TW.orange)
                    NavigationLink("Feste Anker") { AnchorsEditor() }
                    NavigationLink("Haushalt") { ChoresEditor() }
                    NavigationLink("Kalender") { CalendarsEditor() }
                }
                Section {
                    Toggle("Apple Intelligence nutzen", isOn: $store.settings.aiEnabled).tint(TW.orange)
                    Text(AppleAI.statusText).font(.caption).foregroundStyle(TW.muted)
                } header: {
                    Text("Apple Intelligence")
                } footer: {
                    Text("Läuft komplett auf dem iPhone, ohne Internet und ohne Kosten. Ausgeschaltet trennt Tagwerk Gedanken nur grob nach Sätzen.")
                }
                Section {
                    Stepper("Nachfragen nach \(store.settings.stallMinutes) Min Stillstand", value: $store.settings.stallMinutes, in: 5...30, step: 5)
                    TextField("Twitch-Kanal (optional)", text: $store.settings.twitchChannel)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: {
                    Text("Begleitung")
                } footer: {
                    Text("Tagwerk blockiert nichts. Deine Begleitung darf laufen, Tagwerk fragt nur nach, wenn sich nichts bewegt.")
                }
                Section("Erinnerungen") {
                    Toggle("Morgen-Planung", isOn: $store.settings.morningReminder).tint(TW.orange)
                    Toggle("Abend-Planung", isOn: $store.settings.eveningReminder).tint(TW.orange)
                    Toggle("Aufbruch-Hinweise", isOn: $store.settings.leaveWarnings).tint(TW.orange)
                    Text("Mit dem normalen iPhone-Ton und der Standard-Vibration.").font(.caption).foregroundStyle(TW.muted)
                }
                Section("Messwerte") {
                    Button("Gemessene Anziehzeiten zurücksetzen (\(store.prepSamples.count))") { store.prepSamples = [] }
                    Button("Schätz-Puffer zurücksetzen (\(store.ratios.count))") { store.ratios = [] }
                }
                SetupExportSection()
            }
            .navigationTitle("Ich")
            .onChange(of: store.settings) { _, _ in store.refreshNotifications() }
            .onChange(of: store.anchors) { _, _ in Task { await store.refreshTravel() } }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.weight(.heavy)).foregroundStyle(TW.ink).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(TW.muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TW.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Anker

struct AnchorsEditor: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        List {
            Section {
                ForEach($store.anchors) { $a in
                    NavigationLink {
                        AnchorDetail(anchor: $a)
                    } label: {
                        HStack {
                            Text(TimeFmt.hm(a.minute)).monospacedDigit().bold().frame(width: 50, alignment: .leading)
                            VStack(alignment: .leading) {
                                Text(a.title)
                                Text(weekdayText(a.weekdays) + (a.address != nil ? " · Fahrzeit live" : (a.travel > 0 ? " · \(a.travel) Min Weg" : "")) + (a.onlyInPhase ? " · nur in Übergangsphase" : ""))
                                    .font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
                .onDelete { store.anchors.remove(atOffsets: $0) }
            } footer: {
                Text("Anker sind feste Punkte im Tag. Mit Weg rechnet Tagwerk rückwärts, wann du aufhören musst.")
            }
            Button("Anker hinzufügen") {
                store.anchors.append(AnchorTemplate(title: "Neuer Anker", minute: 9 * 60, weekdays: [2, 3, 4, 5, 6]))
            }
        }
        .navigationTitle("Feste Anker")
    }

    private func weekdayText(_ w: [Int]) -> String {
        if Set(w) == Set(1...7) { return "täglich" }
        if Set(w) == Set([2, 3, 4, 5, 6]) { return "Mo bis Fr" }
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        return [2, 3, 4, 5, 6, 7, 1].filter { w.contains($0) }.map { names[$0 - 1] }.joined(separator: ", ")
    }
}

struct AnchorDetail: View {
    @Binding var anchor: AnchorTemplate
    @State private var checking = false
    @State private var checked: String? = nil

    var body: some View {
        Form {
            TextField("Name", text: $anchor.title)
            DatePicker("Uhrzeit", selection: Binding(
                get: { Calendar.german.date(bySettingHour: anchor.minute / 60, minute: anchor.minute % 60, second: 0, of: Date()) ?? Date() },
                set: { anchor.minute = TimeFmt.minuteOfDay($0) }), displayedComponents: .hourAndMinute)
                .environment(\.locale, Locale(identifier: "de_DE"))
            Section {
                TextField("Adresse, z. B. Kita Sonnenschein, Musterstraße 1, Nürnberg", text: Binding(
                    get: { anchor.address ?? "" },
                    set: { anchor.address = $0.isEmpty ? nil : $0; checked = nil }), axis: .vertical)
                if let a = anchor.address, !a.isEmpty {
                    Button(checking ? "Prüfe …" : "Adresse prüfen") {
                        checking = true
                        Task {
                            let r = await TravelService.shared.check(a)
                            checked = r.map { "Gefunden: \($0)" } ?? "Nicht gefunden, bitte genauer"
                            checking = false
                        }
                    }
                    if let checked { Text(checked).font(.caption).foregroundStyle(TW.muted) }
                }
                Stepper("\(anchor.earlyMinutes ?? 5) Min vor der Zeit ankommen", value: Binding(
                    get: { anchor.earlyMinutes ?? 5 }, set: { anchor.earlyMinutes = $0 }), in: 0...30)
                Stepper(anchor.address == nil ? "Weg: \(anchor.travel) Min" : "Weg ohne Karten: \(anchor.travel) Min", value: $anchor.travel, in: 0...90, step: 5)
            } header: {
                Text("Weg")
            } footer: {
                Text("Mit Adresse rechnet Tagwerk die Fahrzeit mit Verkehr über Apple Karten aus und richtet den Aufbruch danach. Ohne Netz gilt die feste Minutenzahl. Start ist deine Zuhause-Adresse unter Ich › Planung.")
            }
            Stepper("Dauer: \(TimeFmt.duration(anchor.duration)) (bis \(TimeFmt.hm(anchor.minute + anchor.duration)))", value: $anchor.duration, in: 0...720, step: anchor.duration >= 60 ? 15 : 5)
            Toggle("Ist Arbeit (fällt bei krank/Urlaub weg)", isOn: Binding(get: { anchor.isWork ?? false }, set: { anchor.isWork = $0 })).tint(TW.orange)
            Section("Gültig") {
                Toggle("Erst ab", isOn: Binding(get: { anchor.validFrom != nil }, set: { anchor.validFrom = $0 ? Calendar.german.startOfDay(for: Date()) : nil })).tint(TW.orange)
                if let f = anchor.validFrom {
                    DatePicker("ab", selection: Binding(get: { f }, set: { anchor.validFrom = $0 }), displayedComponents: .date)
                }
                Toggle("Nur bis", isOn: Binding(get: { anchor.validUntil != nil }, set: { anchor.validUntil = $0 ? Calendar.german.date(byAdding: .month, value: 3, to: Date()) : nil })).tint(TW.orange)
                if let u = anchor.validUntil {
                    DatePicker("bis", selection: Binding(get: { u }, set: { anchor.validUntil = $0 }), displayedComponents: .date)
                }
            }
            .environment(\.locale, Locale(identifier: "de_DE"))
            Toggle("Nur in der Übergangsphase", isOn: $anchor.onlyInPhase).tint(TW.orange)
            Section("Tage") {
                let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                    Toggle(names[d - 1], isOn: Binding(
                        get: { anchor.weekdays.contains(d) },
                        set: { on in
                            if on { anchor.weekdays.append(d) } else { anchor.weekdays.removeAll { $0 == d } }
                        }))
                    .tint(TW.orange)
                }
            }
        }
        .navigationTitle(anchor.title)
    }
}

// MARK: - Haushalt

struct ChoresEditor: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        List {
            Section {
                ForEach($store.chores) { $c in
                    NavigationLink {
                        ChoreDetail(chore: $c)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(c.title)
                            Text("\(c.ruleText) · \(c.steps.count) Schritte").font(.caption).foregroundStyle(TW.muted)
                        }
                    }
                }
                .onDelete { store.chores.remove(atOffsets: $0) }
            } footer: {
                Text("Jede Routine läuft als Checkliste ohne Countdown. Eine Uhr gibt es nur bei echten Wartezeiten wie Einwirkzeit.")
            }
            Button("Routine hinzufügen") {
                store.chores.append(Chore(title: "Neue Routine", everyDays: 7, minutes: 15, steps: [Step(title: "Erster Schritt")]))
            }
        }
        .navigationTitle("Haushalt")
    }
}

struct ChoreDetail: View {
    @Binding var chore: Chore
    @State private var newStep = ""

    var body: some View {
        Form {
            TextField("Name", text: $chore.title)
            Picker("Rhythmus", selection: $chore.everyDays) {
                Text("täglich").tag(1)
                Text("alle 2 Tage").tag(2)
                Text("alle 3 Tage").tag(3)
                Text("wöchentlich").tag(7)
                Text("alle 14 Tage").tag(14)
                Text("alle 4 Wochen").tag(28)
            }
            Picker("Fester Wochentag", selection: $chore.weekday) {
                Text("keiner").tag(Int?.none)
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                    Text(Calendar.german.weekdaySymbols[d - 1]).tag(Int?.some(d))
                }
            }
            Stepper("Etwa \(chore.minutes) Min", value: $chore.minutes, in: 5...180, step: 5)
            Section("Schritte") {
                ForEach($chore.steps) { $s in
                    HStack {
                        TextField("Schritt", text: $s.title)
                        Menu {
                            Button("Keine Wartezeit") { s.wait = 0 }
                            Button("Danach 2 Min warten") { s.wait = 120 }
                            Button("Danach 5 Min warten") { s.wait = 300 }
                            Button("Danach 10 Min warten") { s.wait = 600 }
                        } label: {
                            Image(systemName: s.wait > 0 ? "hourglass.circle.fill" : "hourglass.circle").foregroundStyle(TW.muted)
                        }
                    }
                }
                .onDelete { chore.steps.remove(atOffsets: $0) }
                .onMove { chore.steps.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Neuer Schritt", text: $newStep)
                    Button {
                        let s = newStep.trimmingCharacters(in: .whitespaces)
                        guard !s.isEmpty else { return }
                        chore.steps.append(Step(title: s))
                        newStep = ""
                    } label: { Image(systemName: "plus.circle.fill").foregroundStyle(TW.orange) }
                }
            }
            if let last = chore.lastDone {
                Section { Text("Zuletzt erledigt: \(TimeFmt.longDate(last))").foregroundStyle(TW.muted) }
            }
        }
        .navigationTitle(chore.title)
    }
}

// MARK: - Kalender

struct CalendarsEditor: View {
    @Environment(Store.self) private var store

    var body: some View {
        let cals = CalendarService.shared.calendars()
        List {
            if !CalendarService.shared.isAuthorized {
                CalendarAccessCard().listRowBackground(Color.clear)
            }
            Section {
                ForEach(cals, id: \.calendarIdentifier) { c in
                    Toggle(isOn: Binding(
                        get: { !store.settings.excludedCalendars.contains(c.calendarIdentifier) },
                        set: { on in
                            if on { store.settings.excludedCalendars.removeAll { $0 == c.calendarIdentifier } }
                            else { store.settings.excludedCalendars.append(c.calendarIdentifier) }
                            store.calendarVersion += 1
                        })) {
                        HStack {
                            Circle().fill(Color(cgColor: c.cgColor)).frame(width: 10, height: 10)
                            Text(c.title)
                            if c.type == .subscription { Text("abonniert").font(.caption).foregroundStyle(TW.muted) }
                        }
                    }
                    .tint(TW.orange)
                }
            } footer: {
                Text("Steht die Uhrzeit nur im Betreff, liest Tagwerk sie heraus. Korrekturen gelten nur in Tagwerk, der Kalender selbst bleibt unverändert.")
            }
        }
        .navigationTitle("Kalender")
    }
}
