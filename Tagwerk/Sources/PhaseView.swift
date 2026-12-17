import SwiftUI

/// Übergangsphase: weniger Erwartungen, gleicher Rahmen.
struct PhaseView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("miniDone") private var miniDoneRaw: String = ""
    @State private var newTitle = "Eingewöhnung Krippe"
    @State private var newDays = 14

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let p = store.phase, p.isActive {
                        active(p)
                    } else {
                        startCard
                    }
                }
                .padding(16)
            }
            .background(TW.bg)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } } }
        }
    }

    private var weekDone: Int {
        let cal = Calendar.german
        guard let start = cal.dateInterval(of: .weekOfYear, for: store.now)?.start else { return 0 }
        return store.tasks.filter { ($0.doneAt ?? .distantPast) >= start }.count
    }

    private func key(_ r: MiniRoutine, _ step: String) -> String { "\(TimeFmt.dayKey(store.now))|\(r.id)|\(step)" }
    private var doneSet: Set<String> { Set(miniDoneRaw.split(separator: "\n").map(String.init)) }
    private func toggle(_ k: String) {
        var s = doneSet.filter { $0.hasPrefix(TimeFmt.dayKey(store.now)) }
        if s.contains(k) { s.remove(k) } else { s.insert(k) }
        miniDoneRaw = s.joined(separator: "\n")
        Haptics.tap()
    }

    @ViewBuilder
    private func active(_ p: Phase) -> some View {
        Text("Übergangsphase").font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
        Text(p.title).font(.system(size: 30, weight: .heavy))
        Pill(text: "Tag \(p.dayNumber()) von \(p.totalDays)", bg: TW.orangeSoft, fg: TW.orangeDark)
        Text("Weniger Erwartungen, gleicher Rahmen. Endet am \(TimeFmt.longDate(p.end)), dann fragt Tagwerk, ob du zurück zum normalen Plan willst.")
            .font(.subheadline).foregroundStyle(TW.muted)

        VStack(alignment: .leading, spacing: 8) {
            Text("Wochenziel statt Tagesziel").font(.headline)
            Text("Ein schlechter Tag ist kein Scheitern. Die Woche gleicht aus.").font(.subheadline).foregroundStyle(TW.muted)
            SegmentBar(total: p.weeklyGoal, done: min(weekDone, p.weeklyGoal))
            Text("\(weekDone) von \(p.weeklyGoal) diese Woche").font(.caption.weight(.bold))
            Stepper("Ziel: \(p.weeklyGoal) pro Woche", value: Binding(
                get: { store.phase?.weeklyGoal ?? 10 },
                set: { store.phase?.weeklyGoal = $0 }), in: 3...30)
            .font(.subheadline)
        }
        .card()

        SectionTitle(text: "Routinen in Mini-Version")
        ForEach(p.miniRoutines) { r in
            VStack(alignment: .leading, spacing: 8) {
                let done = r.steps.filter { doneSet.contains(key(r, $0)) }.count
                HStack {
                    Text(r.name).font(.headline)
                    Spacer()
                    Text("\(done) von \(r.steps.count)").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
                }
                ForEach(r.steps, id: \.self) { s in
                    let on = doneSet.contains(key(r, s))
                    Button { toggle(key(r, s)) } label: {
                        HStack {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? TW.orange : TW.bar)
                            Text(s).foregroundStyle(TW.ink).strikethrough(on)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
        Button("Phase früher beenden") {
            store.phase?.end = Calendar.german.date(byAdding: .day, value: -1, to: store.today) ?? store.today
            dismiss()
        }
        .foregroundStyle(TW.orangeDark)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Übergangsphase starten").font(.title2.weight(.heavy))
            Text("Für Zeiten, in denen alles anders läuft: Eingewöhnung, Krankheit, Umzug. Tagwerk erwartet dann weniger und zählt pro Woche statt pro Tag.")
                .font(.subheadline).foregroundStyle(TW.muted)
            TextField("Name der Phase", text: $newTitle).textFieldStyle(.roundedBorder)
            Stepper("Dauer: \(newDays) Tage", value: $newDays, in: 3...60)
            BigButton(title: "Phase starten") {
                let start = store.today
                let end = Calendar.german.date(byAdding: .day, value: newDays - 1, to: start) ?? start
                let routines = store.phase?.miniRoutines ?? [
                    MiniRoutine(name: "Morgen-Mini", steps: ["Zähne", "Anziehen", "Tasche"]),
                    MiniRoutine(name: "Abend-Mini", steps: ["Tasche an die Tür", "Handy laden"])
                ]
                store.phase = Phase(title: newTitle, start: start, end: end, miniRoutines: routines, weeklyGoal: store.phase?.weeklyGoal ?? 10)
            }
        }
        .card()
    }
}
