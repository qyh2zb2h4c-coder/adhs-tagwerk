import SwiftUI
import CoreLocation

// MARK: - Halte bearbeiten (im Bearbeiten-Blatt einer Aufgabe)

struct StopsEditor: View {
    @Environment(Store.self) private var store
    @Binding var stops: [TripStop]
    @Binding var withKid: Bool
    @Binding var ride: KidRide
    @State private var searchFor: UUID? = nil

    private var kidName: String { (store.settings.kidName?.isEmpty == false) ? store.settings.kidName! : "Kind" }

    var body: some View {
        Section {
            ForEach($stops) { $s in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\((stops.firstIndex { $0.id == s.id } ?? 0) + 1)")
                            .font(.caption.weight(.heavy)).frame(width: 24, height: 24)
                            .background(TW.orange, in: Circle())
                        TextField("Ort oder Adresse, z. B. IKEA Fürth", text: $s.place)
                            .font(.body.weight(.semibold))
                        Button { searchFor = s.id } label: {
                            Image(systemName: "magnifyingglass").foregroundStyle(TW.orangeDark)
                        }
                        .buttonStyle(.borderless)
                    }
                    if s.isResolved, let a = s.address, !a.isEmpty {
                        Label(a, systemImage: "mappin.and.ellipse").font(.caption).foregroundStyle(TW.muted).lineLimit(2)
                    } else if !s.place.isEmpty {
                        Text("Adresse sucht Tagwerk beim Sichern in Apple Karten, oder tippe auf die Lupe.")
                            .font(.caption).foregroundStyle(TW.muted)
                    }
                    TextField("Was dort? z. B. Windeln kaufen", text: $s.todo).font(.subheadline)
                    Stepper("Dort etwa \(s.minutes) Min", value: $s.minutes, in: 5...480, step: 5).font(.subheadline)
                }
                .padding(.vertical, 4)
            }
            .onDelete { stops.remove(atOffsets: $0) }
            .onMove { stops.move(fromOffsets: $0, toOffset: $1) }
            Button {
                stops.append(TripStop(place: "", minutes: 30))
            } label: {
                Label(stops.isEmpty ? "Adresse oder Ort hinzufügen" : "Weiteren Halt hinzufügen", systemImage: "plus.circle.fill")
            }
            if !stops.isEmpty {
                Toggle(isOn: $withKid) {
                    Label("Ausflug mit \(kidName)", systemImage: "figure.and.child.holdinghands")
                }
                .tint(TW.orange)
                if withKid {
                    Picker("\(kidName) ist", selection: $ride) {
                        ForEach(KidRide.allCases) { r in Text(r.label).tag(r) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        } header: {
            Text(stops.count > 1 ? "Wo? Halte in dieser Reihenfolge" : "Wo?")
        } footer: {
            Text(stops.isEmpty
                 ? "Mit Adresse rechnet Tagwerk die Fahrzeit mit Verkehr und sagt dir, wann du los musst. Mehrere Halte werden eine Runde. Ohne Kind ist es eine Besorgung, mit Schalter „Ausflug mit \(kidName)“ ein Ausflug."
                 : "Die Uhrzeit oben ist die Ankunft beim ersten Halt. Tagwerk rechnet Abfahrt, Fahrten zwischen den Halten und die Rückkehr aus." + (withKid ? " Mit \(kidName) plant Tagwerk 10 Min Puffer je Halt ein." : ""))
        }
        .sheet(item: Binding(get: { searchFor.map { IDBox(id: $0) } }, set: { searchFor = $0?.id })) { box in
            let i = stops.firstIndex { $0.id == box.id }
            PlaceSearchSheet(initial: i.map { stops[$0].place } ?? "", near: i.flatMap { $0 > 0 ? stops[$0 - 1].coordinate : nil }) { hit in
                guard let i = stops.firstIndex(where: { $0.id == box.id }) else { return }
                if stops[i].place.trimmingCharacters(in: .whitespaces).isEmpty { stops[i].place = hit.name }
                stops[i].address = hit.address
                stops[i].lat = hit.lat
                stops[i].lon = hit.lon
                stops[i].mapName = hit.name
                stops[i].resolvedFor = stops[i].place
            }
        }
    }
}

struct IDBox: Identifiable { var id: UUID }

/// Ort in Apple Karten suchen.
struct PlaceSearchSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var initial: String
    var near: CLLocationCoordinate2D? = nil
    var onPick: (PlaceHit) -> Void
    @State private var hits: [PlaceHit] = []
    @State private var busy = false
    @State private var searched = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("z. B. Selgros Nürnberg oder Straße", text: $initial)
                            .onSubmit { run() }
                            .submitLabel(.search)
                        if busy { ProgressView() }
                    }
                }
                Section {
                    if searched && hits.isEmpty && !busy {
                        Text("Nichts gefunden. Probier es mit Stadt oder Straße.").foregroundStyle(TW.muted)
                    }
                    ForEach(hits) { h in
                        Button {
                            onPick(h)
                            Haptics.tap()
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(h.name).font(.body.weight(.semibold)).foregroundStyle(TW.ink)
                                    Spacer()
                                    if let d = h.distanceText { Text(d).font(.caption.weight(.bold)).foregroundStyle(TW.muted) }
                                }
                                Text(h.address).font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Ort suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            .onAppear { if !initial.isEmpty { run() } }
        }
    }

    private func run() {
        let q = initial
        busy = true
        Task { @MainActor in
            let center: CLLocationCoordinate2D
            if let near { center = near } else { center = await TravelService.shared.homeCoordinate(store.settings.homeAddress) }
            hits = await TravelService.shared.search(q, near: center, radiusKm: 80, limit: 12)
            busy = false
            searched = true
        }
    }
}

// MARK: - Ausflug ansehen: Halte, Zeiten, Öffnungszeiten

struct TripStopsCard: View {
    @Environment(Store.self) private var store
    let task: TaskItem
    @State private var hours: [UUID: (String, Bool?)] = [:]

    var body: some View {
        if let p = store.tripPlan(task), let day = task.day {
            VStack(alignment: .leading, spacing: 0) {
                row(time: p.leaveHome, title: "Losfahren", sub: "ab Zuhause", dot: TW.orange)
                ForEach(p.legs) { leg in
                    drive(leg.drive, live: leg.live, extra: leg.index == 0 ? "\(p.early) Min früher da" + (p.kidBuffer > 0 ? ", \(p.kidBuffer) Min Puffer" : "") : nil)
                    VStack(alignment: .leading, spacing: 4) {
                        row(time: leg.arrive, title: leg.stop.displayName, sub: leg.stop.isResolved ? leg.stop.address : "Adresse wird gesucht …", dot: TW.ink2)
                        VStack(alignment: .leading, spacing: 4) {
                            if !leg.stop.todo.isEmpty {
                                Label(leg.stop.todo, systemImage: "bag.fill").font(.subheadline.weight(.semibold)).foregroundStyle(TW.orangeDark)
                            }
                            Text("bis etwa \(TimeFmt.hm(leg.leave))").font(.caption).foregroundStyle(TW.muted)
                            if let h = hours[leg.stop.id] {
                                Label(h.0, systemImage: h.1 == true ? "clock.badge.checkmark" : (h.1 == false ? "exclamationmark.triangle.fill" : "questionmark.circle"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(h.1 == true ? TW.green : (h.1 == false ? Color.red : TW.muted))
                            }
                        }
                        .padding(.leading, 66)
                    }
                    .task(id: "\(leg.stop.id)-\(leg.arrive)-\(leg.stop.lat ?? 0)") { await loadHours(leg, day: day) }
                }
                drive(p.homeDrive, live: false, extra: "heim")
                row(time: p.homeAt, title: "Wieder zu Hause", sub: nil, dot: TW.bar)
            }
            .card()
            if let c = store.tripConflict(task) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(TW.orangeDark)
                    Text("\(c.title) um \(TimeFmt.hm(c.minute)) wird knapp. Ihr seid gegen \(TimeFmt.hm(p.homeAt)) zurück. Etwas einpacken oder einen Halt verschieben?")
                        .font(.subheadline)
                }
                .card(TW.orangeSoft)
            }
        }
    }

    private func loadHours(_ leg: TripLeg, day: Date) async {
        guard let lat = leg.stop.lat, let lon = leg.stop.lon else { return }
        let name = leg.stop.mapName ?? leg.stop.place
        if let oh = await OpeningHoursService.shared.hours(name: name, lat: lat, lon: lon) {
            let c = oh.check(day, arrive: leg.arrive, stay: leg.stop.minutes)
            hours[leg.stop.id] = (c.text + (oh.source == "Google" ? "" : " (OpenStreetMap)"), c.ok)
        } else if let h = Holidays.name(day) {
            hours[leg.stop.id] = ("\(h): Öffnungszeiten unbekannt, meist geschlossen.", false)
        } else {
            hours[leg.stop.id] = ("Öffnungszeiten unbekannt, bitte kurz prüfen.", nil)
        }
    }

    private func row(time: Int, title: String, sub: String?, dot: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(TimeFmt.hm(time)).font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
            Circle().fill(dot).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.bold))
                if let sub, !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(TW.muted).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private func drive(_ m: Int, live: Bool, extra: String?) -> some View {
        HStack(spacing: 8) {
            Rectangle().fill(TW.bar).frame(width: 2, height: 22).padding(.leading, 60)
            Image(systemName: "car.fill").font(.caption)
            Text("\(m) Min\(live ? " live" : "")" + (extra.map { ", \($0)" } ?? ""))
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(TW.muted)
    }
}

// MARK: - „Habe ich alles?“

struct PackListView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var newItem = ""
    @State private var weather = WeatherService.shared

    var body: some View {
        if let t = store.task(taskID) {
            let groups = PackList.groups(for: t, settings: store.settings, feels: feels(t),
                                         errands: store.errands.filter { $0.id != t.id && !$0.isTrip }.count,
                                         memory: store.packMemory)
            let all = groups.flatMap(\.items).map(\.title)
            let done = all.filter { (t.packed ?? []).contains($0) }.count
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScreenHeader(kicker: store.tripPlan(t).map { "Los um \(TimeFmt.hm($0.leaveHome))" } ?? t.title, title: "Habe ich alles?")
                    SegmentBar(total: all.count, done: done)
                    Text("\(done) von \(all.count) eingepackt").font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
                    ForEach(groups) { g in
                        SectionTitle(text: g.title)
                        VStack(spacing: 0) {
                            ForEach(g.items) { item in
                                checkRow(t, item)
                                if item.id != g.items.last?.id { Divider().overlay(TW.line) }
                            }
                        }
                        .card(padding: 8)
                    }
                    SectionTitle(text: "Fehlt was?")
                    HStack {
                        TextField("Ergänzen, z. B. Gutschein", text: $newItem).onSubmit { addItem(t) }
                        Button { addItem(t) } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(TW.orange) }
                            .buttonStyle(.plain)
                    }
                    .card()
                    Text("Was du ergänzt, merkt sich Tagwerk für \(t.tripStops.first?.displayName ?? "diesen Ort") und zeigt es beim nächsten Mal wieder.")
                        .font(.footnote).foregroundStyle(TW.muted)
                    if done == all.count {
                        BigButton(title: "Alles dabei, los geht's", systemImage: "car.fill") { Haptics.success(); dismiss() }
                    } else {
                        Button("Trotzdem los") { dismiss() }
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                }
                .padding(16)
            }
            .background(TW.bg)
            .navigationBarTitleDisplayMode(.inline)
            .task { await weather.refresh() }
        } else {
            Text("Eintrag nicht gefunden.").padding()
        }
    }

    private func feels(_ t: TaskItem) -> Double? {
        guard let day = t.day, let p = store.tripPlan(t) else { return weather.now?.feels }
        return weather.summary(day, from: p.leaveHome, to: p.homeAt)?.feels
    }

    private func checkRow(_ t: TaskItem, _ item: PackItem) -> some View {
        let on = (t.packed ?? []).contains(item.title)
        return Button {
            Haptics.tap()
            var x = t
            var list = x.packed ?? []
            if on { list.removeAll { $0 == item.title } } else { list.append(item.title) }
            x.packed = list
            store.update(x)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.title2).foregroundStyle(on ? TW.orange : TW.bar)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.body.weight(.semibold))
                        .foregroundStyle(on ? TW.muted : TW.ink).strikethrough(on)
                    if !item.note.isEmpty { Text(item.note).font(.caption).foregroundStyle(TW.muted) }
                }
                Spacer()
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func addItem(_ t: TaskItem) {
        let s = newItem.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, let first = t.tripStops.first else { return }
        let k = PackList.memoryKey(first)
        var list = store.packMemory[k] ?? []
        if !list.contains(s) { list.append(s) }
        store.packMemory[k] = list
        newItem = ""
        Haptics.tap()
    }
}
