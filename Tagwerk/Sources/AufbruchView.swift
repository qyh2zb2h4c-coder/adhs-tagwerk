import SwiftUI

struct AufbruchView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("prepStart") private var prepStart: Double = 0
    @State private var lateOffset = 5
    @State private var savedNote: String? = nil

    private var target: (DayAnchor, Date)? {
        let now = store.nowMinute
        if let a = store.fixedAnchors(on: store.today).first(where: { $0.travel > 0 && $0.minute + 5 > now }) {
            return (a, store.today)
        }
        if let a = store.fixedAnchors(on: store.tomorrow).first(where: { $0.travel > 0 }) {
            return (a, store.tomorrow)
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let t = target {
                        content(t.0, isToday: t.1 == store.today)
                    } else {
                        Text("Kein Aufbruch geplant. Lege unter Ich › Feste Anker einen Anker mit Weg an, z. B. Abholen Krippe.")
                            .card()
                    }
                }
                .padding(16)
            }
            .background(TW.bg)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } }
            }
            .task {
                while !Task.isCancelled {
                    await store.refreshTravel()
                    try? await Task.sleep(nanoseconds: 120_000_000_000)
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ a: DayAnchor, isToday: Bool) -> some View {
        let prep = store.prepMinutes
        let away = a.minute - a.travel - prep
        let left = isToday ? away - store.nowMinute : away + 1440 - store.nowMinute
        HStack {
            Text("Aufbruch: \(a.title)").font(.title2.weight(.heavy))
            Spacer()
            Text("jetzt \(TimeFmt.hm(store.nowMinute))").font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("Deine echte Deadline ist nicht \(TimeFmt.hm(a.minute))").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
            Text("\(store.words.stop) um \(TimeFmt.hm(away))").font(.system(size: 30, weight: .heavy)).foregroundStyle(.white)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(left >= 0 ? "\(left)" : "+\(-left)").font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(left > 5 ? TW.orange : Color.red).monospacedDigit()
                Text(left >= 0 ? "Min Spielzeit" : "Min drüber").font(.headline).foregroundStyle(.white.opacity(0.8))
            }
            Text(message(left)).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
        }
        .card(TW.ink2, padding: 18)

        if let t = store.trip(a.tripID) {
            NavigationLink { PackListView(taskID: t.id) } label: {
                Label("Habe ich alles?", systemImage: "checklist")
                    .font(.body.weight(.heavy)).foregroundStyle(TW.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(TW.orange, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            if t.kidAlong, let p = store.tripPlan(t) {
                NavigationLink { KidWearView(day: t.day, from: p.leaveHome, to: p.homeAt, place: t.title) } label: {
                    Label("\(store.settings.kidName?.isEmpty == false ? store.settings.kidName! : "Kind") anziehen", systemImage: "tshirt.fill")
                        .font(.subheadline.weight(.bold)).foregroundStyle(TW.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(TW.card, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
            SectionTitle(text: t.kidAlong ? "Der Ausflug" : "Die Besorgung")
            TripStopsCard(task: t)
        }

        SectionTitle(text: "Rückwärts gerechnet")
        VStack(spacing: 0) {
            row(away, store.words.stop, "jetzt aufhören")
            row(away, "Anziehen, Schuhe, Tasche, zum Auto", "\(prep) Min")
            row(a.minute - a.travel, "Im Auto, losfahren", "\(a.drive) Min Fahrt\(a.live ? " live" : "")")
            if a.early > 0 { row(a.minute - a.early, "Ankommen, \(a.early) Min Luft", "Puffer") }
            row(a.minute, a.title, "Anker")
        }
        .card()
        Text(store.prepSamples.isEmpty
             ? "Fürs Anziehen und den Weg zum Auto rechnet Tagwerk erst mal mit \(prep) Minuten. Miss es unten ein paar Mal, dann wird es genau."
             : "Anziehen und Weg zum Auto hat Tagwerk die letzten \(min(store.prepSamples.count, 5)) Male gemessen: im Schnitt \(prep) Minuten.")
            .font(.footnote).foregroundStyle(TW.muted)

        SectionTitle(text: "Hinweise werden lauter")
        VStack(alignment: .leading, spacing: 8) {
            warn(away - 15, "Hinweis", "Jetzt nichts Neues mehr anfangen.")
            warn(away - 5, "Hinweis", store.words.lastBit)
            warn(away, "Jetzt", store.words.stopNow)
        }
        .card()

        SectionTitle(text: "Und wenn ich denke „geht auch später“?")
        VStack(alignment: .leading, spacing: 10) {
            Picker("Später", selection: $lateOffset) {
                Text("+5").tag(5)
                Text("+10").tag(10)
                Text("+15").tag(15)
            }
            .pickerStyle(.segmented)
            let naive = a.minute + lateOffset
            let arrive = naive + prep + a.drive
            Text("\(store.words.stop) \(TimeFmt.hm(naive)) → Anziehen bis \(TimeFmt.hm(naive + prep)) → Auto \(TimeFmt.hm(naive + prep)) → bei \(a.title) \(TimeFmt.hm(arrive)).")
                .font(.subheadline)
            Text("Das sind \(arrive - a.minute) Minuten zu spät, nicht \(lateOffset).")
                .font(.headline).foregroundStyle(TW.orangeDark)
        }
        .card(TW.orangeSoft)

        SectionTitle(text: "Messen, damit die Zeit stimmt")
        VStack(spacing: 10) {
            if prepStart > 0 {
                Text("Läuft seit \(TimeFmt.hm(TimeFmt.minuteOfDay(Date(timeIntervalSince1970: prepStart))))").foregroundStyle(TW.muted)
                BigButton(title: "Sitze im Auto", systemImage: "car.fill") {
                    let mins = Int(Date().timeIntervalSince1970 - prepStart) / 60
                    prepStart = 0
                    if mins >= 1 && mins <= 60 {
                        store.prepSamples.append(mins)
                        if store.prepSamples.count > 10 { store.prepSamples.removeFirst() }
                        savedNote = "Gemessen: \(mins) Minuten. Tagwerk rechnet ab jetzt damit."
                        store.refreshNotifications()
                    }
                }
            } else {
                BigButton(title: store.words.button, systemImage: store.words.icon) {
                    prepStart = Date().timeIntervalSince1970
                    store.endFreizeit()
                    savedNote = nil
                }
            }
            if let savedNote { Text(savedNote).font(.subheadline.weight(.semibold)).foregroundStyle(TW.green) }
        }
    }

    private func message(_ left: Int) -> String {
        let w = store.words
        if left > 20 { return w.calm }
        if left > 10 { return w.noNew }
        if left > 0 { return w.lastBit + " Schuhe schon mal hinstellen." }
        return "Jetzt aufstehen. Jede Minute hier ist eine Minute zu spät dort."
    }

    private func row(_ m: Int, _ label: String, _ dur: String) -> some View {
        HStack {
            Text(TimeFmt.hm(m)).font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
            Text(label).font(.subheadline)
            Spacer()
            Text(dur).font(.caption.weight(.bold)).foregroundStyle(TW.muted)
        }
        .padding(.vertical, 8)
    }

    private func warn(_ m: Int, _ kind: String, _ text: String) -> some View {
        HStack(alignment: .top) {
            Text(TimeFmt.hm(m)).font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
            Pill(text: kind, bg: kind == "Jetzt" ? TW.orange : TW.chip)
            Text(text).font(.subheadline)
        }
    }
}
