import SwiftUI
import CoreLocation

/// Eine Idee für dich und dein Kind.
struct KidIdea: Identifiable, Hashable {
    enum Kind { case drinnen, draussen, zuhause }
    var id: String { title }
    var title: String
    var text: String
    var minutes: Int
    var kind: Kind
    /// Suche in Apple Karten nach passenden Orten in der Nähe
    var query: String? = nil
    /// Draußen nur ab dieser gefühlten Temperatur
    var minFeels: Double? = nil
    var maxRain: Int = 100
    var fromMonths: Int = 0
    /// Warm für dich (kalte Hände)
    var warm: Bool = true

    static let all: [KidIdea] = [
        KidIdea(title: "Indoor-Spielplatz", text: "Toben, Bällebad, oft mit eigenem Bereich für die Kleinen. Du sitzt warm daneben.", minutes: 90, kind: .drinnen, query: "Indoorspielplatz", fromMonths: 12),
        KidIdea(title: "Bücherei mit Kinderecke", text: "Bilderbücher anschauen und ausleihen, kostet fast nichts. Ruhig und warm.", minutes: 45, kind: .drinnen, query: "Stadtbibliothek"),
        KidIdea(title: "Café mit Spielecke", text: "Spielecke fürs Kind, warmer Kakao für dich.", minutes: 60, kind: .drinnen, query: "Kindercafé"),
        KidIdea(title: "Schwimmbad oder Babyschwimmen", text: "Warmes Wasser tut auch deinen Händen gut. Danach gut abtrocknen, Mütze auf.", minutes: 75, kind: .drinnen, query: "Hallenbad"),
        KidIdea(title: "Museum mit Mitmach-Bereich", text: "Schauen, Knöpfe drücken, Neues entdecken. Gut für einen grauen Tag.", minutes: 90, kind: .drinnen, query: "Kindermuseum", fromMonths: 18),
        KidIdea(title: "Tiergarten", text: "Tiere schauen. Mit Handwärmer und warmem Getränk, Häuser zum Aufwärmen nutzen.", minutes: 90, kind: .draussen, query: "Tiergarten", minFeels: 5, maxRain: 40, warm: false),
        KidIdea(title: "Spielplatz", text: "Rutschen, Sand, Schaukel. Bei mildem Wetter das Beste zum Auspowern.", minutes: 45, kind: .draussen, query: "Spielplatz", minFeels: 10, maxRain: 30, fromMonths: 12, warm: false),
        KidIdea(title: "Kurze Runde Enten füttern", text: "Nur 20 Minuten, Hände in die Taschen, danach Kakao zu Hause.", minutes: 20, kind: .draussen, query: "Park Weiher", minFeels: 0, maxRain: 30, warm: false),
        KidIdea(title: "Höhle bauen", text: "Decken, Kissen, Taschenlampe. Kein Anziehen, kein Weg.", minutes: 30, kind: .zuhause, fromMonths: 12),
        KidIdea(title: "Badewannen-Spielzeit", text: "Becher, Schwämme, Badespielzeug. Warm für euch beide, du bleibst dabei.", minutes: 20, kind: .zuhause),
        KidIdea(title: "Zusammen backen", text: "Das Kind darf rühren und Teig kneten. Der Ofen wärmt die Küche.", minutes: 40, kind: .zuhause, fromMonths: 15),
        KidIdea(title: "Musik und Tanzen", text: "Lieblingslieder an, zusammen tanzen und klatschen. Macht warm.", minutes: 15, kind: .zuhause)
    ]

    /// Passt die Idee zum Wetter? nil = nicht anzeigen.
    func score(_ w: WeatherSummary?, months: Int?, coldHands: Bool) -> Int? {
        if let months, months < fromMonths { return nil }
        guard let w else { return kind == .draussen ? 1 : 2 }
        let cold = w.feels < 10
        switch kind {
        case .draussen:
            if let m = minFeels, w.feels < m { return nil }
            if w.rainProb > maxRain || w.snowy && maxRain < 50 { return nil }
            return (cold || w.rainy) ? 1 : (coldHands && w.feels < 14 ? 2 : 4)
        case .drinnen:
            return (cold || w.rainy) ? 4 : 2
        case .zuhause:
            return (cold || w.rainy) ? 3 : 1
        }
    }
}

struct IdeasView: View {
    @Environment(Store.self) private var store
    @State private var weather = WeatherService.shared
    @State private var dayOffset = 0
    @State private var hour = 10
    @State private var expanded: String? = nil
    @State private var places: [String: [PlaceHit]] = [:]
    @State private var loading: Set<String> = []
    @State private var openText: [UUID: (String, Bool?)] = [:]
    @State private var planned: String? = nil

    private var kidName: String { (store.settings.kidName?.isEmpty == false) ? store.settings.kidName! : "deinem Kind" }
    private var day: Date { Calendar.german.date(byAdding: .day, value: dayOffset, to: store.today) ?? store.today }
    private var summary: WeatherSummary? { weather.summary(day, from: hour * 60, to: hour * 60 + 120) }
    private var city: String { store.settings.homeAddress?.isEmpty == false ? "in deiner Nähe" : "rund um Nürnberg" }

    private var ideas: [KidIdea] {
        let months = KidWear.months(store.settings.kidBirth)
        let cold = store.settings.coldHands ?? true
        return KidIdea.all
            .compactMap { (i: KidIdea) -> (KidIdea, Int)? in
                guard let sc = i.score(summary, months: months, coldHands: cold) else { return nil }
                return (i, sc)
            }
            .sorted { $0.1 > $1.1 }
            .map { $0.0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenHeader(kicker: "Mit \(kidName), \(city)", title: "Ideen")
                Picker("Tag", selection: $dayOffset) {
                    Text("Heute").tag(0)
                    Text("Morgen").tag(1)
                    Text("Übermorgen").tag(2)
                }
                .pickerStyle(.segmented)
                Picker("Zeit", selection: $hour) {
                    Text("Vormittag").tag(10)
                    Text("Mittag").tag(13)
                    Text("Nachmittag").tag(15)
                }
                .pickerStyle(.segmented)
                weatherLine
                if let p = planned {
                    Label("\(p) eingeplant. Du findest den Ausflug auf Heute bzw. im Plan, mit Fahrzeit und Liste.", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(TW.green).card(TW.greenSoft)
                }
                ForEach(ideas) { idea in ideaCard(idea) }
                Text("Orte aus Apple Karten, Öffnungszeiten aus OpenStreetMap\(store.settings.googleKey?.isEmpty == false ? " bzw. Google" : ""), Wetter von Open-Meteo. Ideen und Reihenfolge passen sich dem Wetter an.")
                    .font(.caption).foregroundStyle(TW.muted)
            }
            .padding(16)
        }
        .background(TW.bg)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            let h = Calendar.german.component(.hour, from: store.now)
            if h >= 16 { dayOffset = 1; hour = 10 } else if h >= 12 { hour = 15 } else if h >= 9 { hour = 13 }
        }
        .task { await weather.refresh() }
        .refreshable { await weather.refresh(force: true); places = [:]; openText = [:] }
        .onChange(of: dayOffset) { _, _ in openText = [:]; reloadHours() }
        .onChange(of: hour) { _, _ in openText = [:]; reloadHours() }
    }

    @ViewBuilder
    private var weatherLine: some View {
        if let w = summary {
            HStack(spacing: 12) {
                Image(systemName: w.symbol).font(.title2).foregroundStyle(TW.orange).symbolRenderingMode(.multicolor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(w.tempText), \(w.feelsText) · \(w.text)").font(.headline)
                    Text(w.feels < 10 || w.rainy
                         ? "Ungemütlich draußen: Warmes und Drinnen zuerst. Draußen nur kurz."
                         : "Gutes Wetter: Draußen ist mit dabei.")
                        .font(.subheadline).foregroundStyle(TW.muted)
                }
            }
            .card()
        } else if weather.loading {
            HStack { ProgressView(); Text("Wetter wird geladen …") }.card()
        } else {
            Text("Ohne Wetter zeigt Tagwerk alle Ideen.").font(.subheadline).foregroundStyle(TW.muted).card()
        }
    }

    private func ideaCard(_ idea: KidIdea) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(idea.title).font(.headline)
                Spacer()
                Pill(text: TimeFmt.duration(idea.minutes))
            }
            Text(idea.text).font(.subheadline).foregroundStyle(TW.muted)
            HStack(spacing: 6) {
                Pill(text: idea.kind == .drinnen ? "drinnen" : (idea.kind == .draussen ? "draußen" : "zu Hause"))
                if idea.warm { Pill(text: "warm für dich", bg: TW.orangeTag, fg: TW.orangeTagText) }
                else { Pill(text: "kurz halten", bg: TW.line, fg: TW.muted) }
            }
            if idea.query != nil {
                Button {
                    withAnimation { expanded = expanded == idea.id ? nil : idea.id }
                    if places[idea.id] == nil { load(idea) }
                } label: {
                    Label(expanded == idea.id ? "Orte ausblenden" : "Orte \(city) zeigen", systemImage: "mappin.and.ellipse")
                        .font(.subheadline.weight(.bold))
                }
                .buttonStyle(.plain).foregroundStyle(TW.orangeDark)
                if expanded == idea.id { placeList(idea) }
            } else {
                Button {
                    var t = TaskItem(title: "\(idea.title) mit \(kidName)", kind: .aufgabe, minutes: idea.minutes, day: day)
                    t.time = hour * 60
                    store.add(t)
                    planned = idea.title
                    Haptics.success()
                } label: {
                    Text("Für \(dayOffset == 0 ? "heute" : "später") \(TimeFmt.hm(hour * 60)) einplanen").font(.subheadline.weight(.bold))
                }
                .buttonStyle(.bordered).tint(TW.orange)
            }
        }
        .card()
    }

    @ViewBuilder
    private func placeList(_ idea: KidIdea) -> some View {
        if loading.contains(idea.id) {
            HStack { ProgressView(); Text("Suche Orte …").font(.subheadline) }
        } else if let list = places[idea.id] {
            if list.isEmpty { Text("Nichts in der Nähe gefunden.").font(.subheadline).foregroundStyle(TW.muted) }
            ForEach(list) { h in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(h.name).font(.subheadline.weight(.bold))
                        Spacer()
                        if let d = h.distanceText { Text(d).font(.caption.weight(.bold)).foregroundStyle(TW.muted) }
                    }
                    Text(h.address).font(.caption).foregroundStyle(TW.muted).lineLimit(2)
                    if let o = openText[h.id] {
                        Label(o.0, systemImage: o.1 == true ? "clock.badge.checkmark" : (o.1 == false ? "exclamationmark.triangle.fill" : "questionmark.circle"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(o.1 == true ? TW.green : (o.1 == false ? Color.red : TW.muted))
                    }
                    HStack {
                        Button("Einplanen \(TimeFmt.hm(hour * 60))") { plan(idea, h) }
                            .font(.caption.weight(.bold)).buttonStyle(.borderedProminent).tint(TW.orange).foregroundStyle(TW.ink)
                        if let u = h.mapsURL { Link("In Karten", destination: u).font(.caption.weight(.bold)) }
                    }
                }
                .padding(10)
                .background(TW.bg, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func load(_ idea: KidIdea) {
        guard let q = idea.query else { return }
        loading.insert(idea.id)
        Task { @MainActor in
            let c = await TravelService.shared.homeCoordinate(store.settings.homeAddress)
            let hits = await TravelService.shared.search(q, near: c, radiusKm: idea.kind == .draussen ? 8 : 20, limit: 4)
            places[idea.id] = hits
            loading.remove(idea.id)
            for h in hits { await checkHours(h, idea) }
        }
    }

    private func reloadHours() {
        for (id, list) in places {
            guard let idea = KidIdea.all.first(where: { $0.id == id }) else { continue }
            Task { @MainActor in for h in list { await checkHours(h, idea) } }
        }
    }

    private func checkHours(_ h: PlaceHit, _ idea: KidIdea) async {
        if idea.kind == .draussen && idea.query != "Tiergarten" {
            openText[h.id] = ("Draußen, immer offen", true)
            return
        }
        if let oh = await OpeningHoursService.shared.hours(name: h.name, lat: h.lat, lon: h.lon) {
            let c = oh.check(day, arrive: hour * 60, stay: idea.minutes)
            openText[h.id] = (c.text, c.ok)
        } else if let name = Holidays.name(day) {
            openText[h.id] = ("\(name): Öffnungszeiten unbekannt, bitte prüfen.", nil)
        } else {
            openText[h.id] = ("Öffnungszeiten unbekannt, bitte kurz prüfen.", nil)
        }
    }

    private func plan(_ idea: KidIdea, _ h: PlaceHit) {
        var stop = TripStop(place: h.name, minutes: idea.minutes)
        stop.address = h.address
        stop.lat = h.lat
        stop.lon = h.lon
        stop.mapName = h.name
        stop.resolvedFor = h.name
        var t = TaskItem(title: "\(h.name) mit \(kidName)", kind: .termin, minutes: idea.minutes, day: day)
        t.time = hour * 60
        t.stops = [stop]
        t.withKid = true
        t.kidRide = store.settings.kidRide
        store.add(t)
        planned = h.name
        Haptics.success()
        Task { @MainActor in
            await store.refreshTravel()
            store.refreshNotifications()
        }
    }
}
