import SwiftUI

/// Kleidungs-Tipp fürs Kind aus gefühlter Temperatur, Regen, Wind, Alter und wie es unterwegs ist.
struct WearAdvice {
    var layers: [String]
    var tips: [(String, String)]
    var carSeat: Bool
}

enum KidWear {
    static func months(_ birth: Date?, at date: Date = Date()) -> Int? {
        guard let birth else { return nil }
        return Calendar.german.dateComponents([.month], from: birth, to: date).month
    }

    static func ageText(_ birth: Date?) -> String? {
        guard let m = months(birth) else { return nil }
        if m < 24 { return "\(m) Monate" }
        let y = m / 12
        return y == 1 ? "1 Jahr" : "\(y) Jahre"
    }

    static func advice(_ w: WeatherSummary, ride: KidRide, months: Int?) -> WearAdvice {
        let f = w.feels
        let baby = (months ?? 24) < 12
        var L: [String]
        if f >= 22 { L = ["Body kurzarm", "Dünne Hose oder Kleid", "Sonnenhut"] }
        else if f >= 16 { L = ["Body kurzarm", "Langarmshirt", "Dünne Hose", "Leichte Jacke dabei"] }
        else if f >= 11 { L = ["Body langarm", "Pulli", "Hose", "Übergangsjacke", "Dünne Mütze"] }
        else if f >= 5 { L = ["Body langarm", "Strumpfhose", "Pulli", "Hose", "Gefütterte Jacke", "Mütze und Halstuch", "Feste Schuhe"] }
        else if f >= -2 { L = ["Body langarm, gern Wolle oder Wolle-Seide", "Strumpfhose", "Pulli", "Hose", "Schneeanzug oder Winteroverall", "Mütze über die Ohren", "Fäustlinge", "Gefütterte Winterschuhe"] }
        else { L = ["Wolle-Seide-Body und Strumpfhose", "Fleece oder Wollpulli", "Hose", "Dicker Winteroverall", "Mütze und Schlauchschal", "Gefütterte Fäustlinge", "Gefütterte Winterschuhe"] }

        var tips: [(String, String)] = []
        switch ride {
        case .wagen:
            if f < 12 { tips.append(("Fußsack oder Decke im Kinderwagen", "Im Wagen sitzt das Kind still und kühlt schneller aus als du.")) }
        case .trage:
            L = L.filter { !$0.contains("Overall") && !$0.contains("Schneeanzug") }
            if f < 12 { tips.append(("Tragecover oder deine Jacke drüber", "In der Trage wärmst du mit, eine Schicht weniger. Füße und Kopf gut einpacken.")) }
        case .laufen:
            if f < 10 { tips.append(("Matsch- oder Schneehose zum Rumstapfen", "Beim Laufen wird ihr wärmer, eine Schicht zum Ausziehen einplanen.")) }
        }
        if baby && f < 18 { tips.append(("Eine Schicht mehr als du", "Babys unter einem Jahr brauchen etwas mehr, vor allem im Wagen.")) }
        if w.rainy && !w.snowy { tips.append(("Regenjacke und Matschhose", "\(w.text): Nässe macht Kälte schneller spürbar.")) }
        if w.snowy { tips.append(("Wasserfeste Handschuhe und Schuhe", "Schnee: Wolle wird nass schnell kalt.")) }
        if w.wind >= 30 && f < 15 { tips.append(("Ohren und Hals gut schützen", "Wind bis \(Int(w.wind)) km/h.")) }
        if f >= 20 && w.code <= 2 { tips.append(("Sonnencreme LSF 50 und Schatten", "Mittags lieber drinnen oder im Schatten.")) }
        return WearAdvice(layers: L, tips: tips, carSeat: f < 12)
    }
}

/// „Kind anziehen“: Wetter für ein Zeitfenster und was das Kind anziehen sollte.
struct KidWearView: View {
    @Environment(Store.self) private var store
    /// Tag und Zeitfenster (Minuten des Tages). nil = jetzt bis in zwei Stunden.
    var day: Date? = nil
    var from: Int? = nil
    var to: Int? = nil
    var place: String? = nil
    @State private var weather = WeatherService.shared
    @State private var ride: KidRide = .wagen

    private var kidName: String { (store.settings.kidName?.isEmpty == false) ? store.settings.kidName! : "Kind" }

    private var summary: WeatherSummary? {
        if let day, let from { return weather.summary(day, from: from, to: to ?? from + 120) }
        return weather.now
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenHeader(kicker: from.map { "Für unterwegs ab \(TimeFmt.hm($0))" } ?? "Für die nächsten zwei Stunden", title: "\(kidName) anziehen")
                if let w = summary {
                    weatherCard(w)
                    Picker("Unterwegs", selection: $ride) {
                        ForEach(KidRide.allCases) { r in Text(r.label).tag(r) }
                    }
                    .pickerStyle(.segmented)
                    let a = KidWear.advice(w, ride: ride, months: KidWear.months(store.settings.kidBirth))
                    SectionTitle(text: "Von innen nach außen")
                    VStack(spacing: 0) {
                        ForEach(Array(a.layers.enumerated()), id: \.offset) { i, l in
                            HStack(spacing: 12) {
                                Text("\(i + 1)").font(.caption.weight(.heavy)).foregroundStyle(Color(hex: 0x2C4A9E))
                                    .frame(width: 28, height: 28).background(TW.blueSoft, in: RoundedRectangle(cornerRadius: 9))
                                Text(l).font(.body.weight(.semibold))
                                Spacer()
                            }
                            .padding(.vertical, 7)
                            if i < a.layers.count - 1 { Divider().overlay(TW.line) }
                        }
                    }
                    .card(padding: 12)
                    ForEach(Array(a.tips.enumerated()), id: \.offset) { _, t in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.0).font(.headline)
                            Text(t.1).font(.subheadline).foregroundStyle(TW.muted)
                        }
                        .card()
                    }
                    if a.carSeat {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "car.fill").foregroundStyle(TW.orangeDark)
                            Text("**Im Autositz:** dicken Overall oder Jacke ausziehen, Gurt eng, Decke drüber. Beim Aussteigen wieder an.")
                                .font(.subheadline)
                        }
                        .card(TW.orangeSoft)
                    }
                    Text("**Richtig warm?** Nacken fühlen: warm und trocken ist gut. Kalte Hände allein heißen nicht, dass \(kidName) friert.")
                        .font(.subheadline).card()
                    if (store.settings.coldHands ?? true) && w.feels < 12 {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "hand.raised.fill").foregroundStyle(TW.orange)
                            Text("**Für dich:** Handschuhe schon zu Hause anziehen, Handwärmer in die Jackentasche, Auto vorwärmen. Warme Hände schützen besser, als kalte wieder aufzuwärmen.")
                                .font(.subheadline)
                        }
                        .card()
                    }
                    if store.settings.kidBirth == nil {
                        Text("Tipp: Unter Ich › Kind das Geburtsdatum eintragen, dann passt Tagwerk den Vorschlag ans Alter an.")
                            .font(.footnote).foregroundStyle(TW.muted)
                    }
                } else if weather.loading {
                    HStack { ProgressView(); Text("Wetter wird geladen …") }.card()
                } else {
                    Text("Kein Wetter verfügbar. Ohne Internet kann Tagwerk das Wetter nicht holen.").card()
                }
                Text("Wetter: Open-Meteo, für \(store.settings.homeAddress?.isEmpty == false ? "deine Zuhause-Adresse" : "Nürnberg"). Das ist ein Vorschlag, du kennst dein Kind am besten.")
                    .font(.caption).foregroundStyle(TW.muted)
            }
            .padding(16)
        }
        .background(TW.bg)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { ride = store.settings.kidRide ?? .wagen }
        .onChange(of: ride) { _, r in store.settings.kidRide = r }
        .task { await weather.refresh() }
        .refreshable { await weather.refresh(force: true) }
    }

    private func weatherCard(_ w: WeatherSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(place ?? (from.map { "\(TimeFmt.hm($0)) bis \(TimeFmt.hm(to ?? $0 + 120))" } ?? "Jetzt"))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                if let age = KidWear.ageText(store.settings.kidBirth) {
                    Pill(text: "\(kidName) · \(age)", bg: .white.opacity(0.14), fg: .white)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: w.symbol).font(.title).foregroundStyle(TW.orange).symbolRenderingMode(.multicolor)
                Text(w.tempText).font(.system(size: 52, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Text(w.feelsText).font(.headline).foregroundStyle(.white.opacity(0.75))
            }
            Text(w.text + (w.rainProb >= 20 ? ", Regen \(w.rainProb) %" : "") + (w.wind >= 20 ? ", Wind \(Int(w.wind)) km/h" : ""))
                .font(.subheadline).foregroundStyle(.white.opacity(0.8))
        }
        .card(TW.ink2, padding: 18)
    }
}
