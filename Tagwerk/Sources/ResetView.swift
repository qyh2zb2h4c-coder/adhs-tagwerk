import SwiftUI

/// „Plan ist geplatzt“: drei kurze Fragen, dann ein kleiner neuer Plan.
struct ResetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var step = 1
    @State private var reason: String? = nil
    @State private var timeLeft = 60
    @State private var energy = 2
    @State private var kept: [TaskItem] = []
    @State private var parkedCount = 0

    private let reasons = ["Kind braucht mich", "Eingewöhnung dauert länger", "Termin dazwischen", "Keine Kraft", "Einfach verzettelt"]
    private let times: [(String, Int)] = [("Unter 1 Stunde", 45), ("1 bis 2 Stunden", 90), ("2 bis 4 Stunden", 180), ("Mehr als 4 Stunden", 300)]
    private let energies: [(String, Int)] = [("Fast leer", 1), ("Geht so", 2), ("Ganz gut", 3)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case 1:
                        question("Kurz durchatmen.", "Was ist passiert?") {
                            ForEach(reasons, id: \.self) { r in
                                option(r) { reason = r; next() }
                            }
                            Button("Überspringen, egal warum") { next() }.foregroundStyle(TW.muted).frame(maxWidth: .infinity)
                        }
                    case 2:
                        question("Ehrlich geschätzt, ohne Druck.", "Wie viel Zeit hast du heute noch für dich?") {
                            ForEach(times.indices, id: \.self) { i in option(times[i].0) { timeLeft = times[i].1; next() } }
                        }
                    case 3:
                        question("Letzte Frage.", "Wie viel Energie ist noch da?") {
                            ForEach(energies.indices, id: \.self) { i in option(energies[i].0) { energy = energies[i].1; build() } }
                        }
                    default:
                        result
                    }
                }
                .padding(16)
            }
            .background(TW.bg)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Abbrechen") { dismiss() }.foregroundStyle(TW.muted) }
            }
        }
    }

    private func next() { withAnimation { step += 1 } }

    private func question<C: View>(_ kicker: String, _ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kicker).font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
            Text(title).font(.system(size: 28, weight: .heavy))
            content()
        }
    }

    private func option(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            Text(label).font(.body.weight(.bold)).foregroundStyle(TW.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        }
        .buttonStyle(.plain)
    }

    private func build() {
        let open = store.tasks(on: store.today).filter { $0.time == nil }
        let maxCount = energy == 1 ? 2 : 3
        let budget = Double(timeLeft) * (energy == 1 ? 0.5 : 0.7)
        var sorted = open.sorted { a, b in
            if a.isPick != b.isPick { return a.isPick }
            return a.minutes < b.minutes
        }
        if energy == 1 { sorted = sorted.filter { $0.minutes <= 20 } + sorted.filter { $0.minutes > 20 } }
        var keep: [TaskItem] = []
        var used = 0.0
        for t in sorted where keep.count < maxCount {
            let need = Double(t.minutes) * store.bufferFactor
            if used + need <= budget || keep.isEmpty {
                keep.append(t)
                used += need
            }
        }
        let keepIDs = Set(keep.map(\.id))
        var parked = 0
        for t in open where !keepIDs.contains(t.id) {
            store.park(t.id)
            parked += 1
        }
        store.updateLog(store.today) {
            $0.resetAt = Date()
            $0.energy = energy
        }
        kept = keep
        parkedCount = parked
        Haptics.success()
        withAnimation { step = 4 }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Dein neuer Plan").font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
            Text(kept.isEmpty ? "Heute nichts mehr. Das ist okay." : "Nur noch \(kept.count) \(kept.count == 1 ? "Sache" : "Sachen"). Mehr nicht.")
                .font(.system(size: 28, weight: .heavy))
            VStack(spacing: 8) {
                ForEach(Array(kept.enumerated()), id: \.element.id) { i, t in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.headline).frame(width: 32, height: 32)
                            .background(i == 0 ? TW.orange : TW.chip, in: Circle())
                        Text(t.title).font(.body.weight(.semibold))
                        Spacer()
                        Text("\(t.minutes) Min").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
                    }
                    .card()
                }
            }
            if parkedCount > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(parkedCount) Dinge").font(.headline)
                    Text("liegen sicher unter „Später“. Morgen früh fragt Tagwerk, was davon wieder dran ist.")
                        .font(.subheadline).foregroundStyle(TW.muted)
                }
                .card(TW.greenSoft)
            }
            if let first = kept.first {
                BigButton(title: "Mit Nummer 1 anfangen", systemImage: "play.fill") {
                    store.start(first.id)
                    dismiss()
                }
            } else {
                BigButton(title: "Fertig") { dismiss() }
            }
        }
    }
}
