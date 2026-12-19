import SwiftUI

struct KopfView: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    @State private var busy = false
    @State private var items: [ThoughtItem] = []
    @State private var shown = 0
    @State private var usedAI = false
    @State private var seconds: Double = 0
    @State private var accepted: Int? = nil
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScreenHeader(kicker: "Alles raus aus dem Kopf", title: "Kopf leeren")
                    Text("Sprich oder tippe alles, was dir gerade einfällt, so viel du willst. Zum Sprechen tippst du auf das Mikrofon der Tastatur.")
                        .font(.subheadline).foregroundStyle(TW.muted)
                    if let accepted { acceptedCard(accepted) }
                    editor
                    if !store.settings.aiEnabled || AppleAI.status != .ready { aiHint }
                    if busy { busyCard }
                    if !items.isEmpty { results }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(TW.bg)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dein Gedanke").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
            TextEditor(text: $text)
                .focused($focused)
                .frame(minHeight: 130)
                .scrollContentBackground(.hidden)
                .font(.body)
            HStack(spacing: 10) {
                Button {
                    run()
                } label: {
                    Label(runLabel, systemImage: "sparkles")
                        .font(.body.weight(.heavy)).foregroundStyle(TW.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(TW.orange, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
                Button {
                    text = ""; items = []; shown = 0
                } label: {
                    Text("Leeren").font(.body.weight(.bold)).foregroundStyle(TW.ink)
                        .padding(.vertical, 14).padding(.horizontal, 16)
                        .background(TW.chip, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private var aiOn: Bool { store.settings.aiEnabled && AppleAI.status == .ready }
    private var runLabel: String { aiOn ? "Mit Apple-KI sortieren" : (store.settings.aiEnabled ? "Sortieren" : "Nach Sätzen trennen") }

    private var aiHint: some View {
        Text(store.settings.aiEnabled
             ? "Apple Intelligence: \(AppleAI.statusText). Die festen Regeln trennen trotzdem nach „und“, „aber“, „dann“."
             : "Apple Intelligence ist aus (unter Ich). Tagwerk trennt dann nur grob nach Sätzen, sortieren musst du selbst.")
            .font(.footnote).foregroundStyle(TW.muted)
    }

    private var busyCard: some View {
        HStack(spacing: 12) {
            ProgressView().tint(TW.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(aiOn ? "Apple Intelligence sortiert …" : "Tagwerk sortiert …").font(.headline)
                Text("auf dem iPhone, ohne Internet").font(.caption).foregroundStyle(TW.muted)
            }
        }
        .card()
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(items.count) \(items.count == 1 ? "Eintrag" : "Einträge") erkannt").font(.headline)
                Spacer()
                Text(String(format: "%@ · %.1f s", usedAI ? "Apple-KI" : "Regeln", seconds))
                    .font(.caption.weight(.bold)).foregroundStyle(TW.muted)
            }
            Text("Tippe die Art an, um sie zu ändern.").font(.caption).foregroundStyle(TW.muted)
            ForEach(Array(items.prefix(shown))) { it in
                ThoughtRow(item: binding(for: it), onRemove: {
                    items.removeAll { $0.id == it.id }
                    shown = min(shown, items.count)
                })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if shown >= items.count && !busy {
                BigButton(title: "\(items.count) \(items.count == 1 ? "Eintrag" : "Einträge") übernehmen", systemImage: "tray.and.arrow.down.fill") {
                    accept()
                }
            }
        }
    }

    private func binding(for it: ThoughtItem) -> Binding<ThoughtItem> {
        Binding(
            get: { items.first { $0.id == it.id } ?? it },
            set: { new in
                if let i = items.firstIndex(where: { $0.id == it.id }) { items[i] = new }
            })
    }

    private func acceptedCard(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(n) \(n == 1 ? "Eintrag" : "Einträge") übernommen.").font(.headline)
            Text("Termine, Ausflüge und Besorgungen findest du unter Plan, Ausflüge mit Uhrzeit auch auf Heute. Offene Fragen kommen bei der nächsten Planung.")
                .font(.subheadline).foregroundStyle(TW.muted)
        }
        .card(TW.greenSoft)
    }

    private func run() {
        focused = false
        accepted = nil
        let input = text
        let useAI = store.settings.aiEnabled
        busy = true
        items = []
        shown = 0
        let started = Date()
        Task { @MainActor in
            var result: [ThoughtItem]
            var ai = false
            if useAI, let r = await AppleAI.splitThoughts(input), !r.isEmpty {
                result = r
                ai = true
            } else if useAI {
                result = RuleThoughtParser.parse(input)
            } else {
                result = RuleThoughtParser.sentences(input)
            }
            // Zusammenhängende Wege als EIN Ausflug, nicht in Einzelteile
            result = RuleTripParser.merge(input, items: result, kidName: store.settings.kidName)
            seconds = Date().timeIntervalSince(started)
            usedAI = ai
            items = result
            busy = false
            for i in 0..<result.count {
                try? await Task.sleep(nanoseconds: UInt64(ai ? 280_000_000 : 40_000_000))
                withAnimation(.spring(duration: 0.35)) { shown = i + 1 }
                Haptics.tap()
            }
        }
    }

    private func accept() {
        var n = 0
        var hasTrip = false
        for it in items {
            let r = RuleThoughtParser.resolve(it.when)
            if it.kind == .aufgabe, let chore = store.chores.first(where: { $0.title.lowercased() == it.title.lowercased() }) {
                store.planChore(chore, day: r.day ?? store.today)
                n += 1
                continue
            }
            var t = TaskItem(title: it.title, kind: it.kind)
            t.day = r.day
            t.time = r.minute
            t.whenLabel = r.label ?? (r.day == nil ? it.when : nil)
            t.questions = it.questions.filter { !$0.hasPrefix("Unsicher") }
            t.source = it.source
            t.minutes = it.kind == .besorgung ? 20 : (it.kind == .termin ? 60 : 15)
            if it.kind == .gedanke { t.day = nil; t.time = nil }
            if !it.stops.isEmpty {
                t.stops = it.stops
                t.withKid = it.withKid
                t.minutes = it.stops.reduce(0) { $0 + $1.minutes }
                if t.time != nil { t.kind = .termin; if t.day == nil { t.day = store.today } }
                hasTrip = true
            }
            store.add(t)
            n += 1
        }
        Haptics.success()
        accepted = n
        if hasTrip {
            Task { @MainActor in
                await store.resolveStops()
                await store.refreshTravel()
            }
        }
        items = []
        shown = 0
        text = ""
    }
}

struct ThoughtRow: View {
    @Environment(Store.self) private var store
    @Binding var item: ThoughtItem
    private var kidName: String { (store.settings.kidName?.isEmpty == false) ? store.settings.kidName! : "Kind" }
    var onRemove: () -> Void

    private var kindColors: (Color, Color) {
        switch item.kind {
        case .aufgabe: return (TW.orange, TW.ink)
        case .termin: return (TW.ink2, .white)
        case .besorgung: return (TW.blueSoft, TW.ink)
        case .gedanke: return (TW.chip, TW.ink)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                TextField("Titel", text: $item.title).font(.body.weight(.bold))
                if item.stops.isEmpty {
                    Button {
                        Haptics.tap()
                        item.kind = item.kind.next
                    } label: {
                        Pill(text: item.kind.label, bg: kindColors.0, fg: kindColors.1)
                    }
                    .buttonStyle(.plain)
                } else {
                    Pill(text: item.withKid ? "Ausflug" : "Besorgung", bg: TW.orange, fg: TW.ink)
                }
                Button(action: onRemove) { Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(TW.muted) }
                    .buttonStyle(.plain).padding(.leading, 4)
            }
            if !item.stops.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(item.stops.enumerated()), id: \.element.id) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)").font(.caption.weight(.heavy)).frame(width: 22, height: 22)
                                .background(TW.orange, in: Circle())
                            Text(s.place).font(.subheadline.weight(.bold))
                            if !s.todo.isEmpty { Text("· \(s.todo)").font(.subheadline).foregroundStyle(TW.muted) }
                        }
                    }
                    Toggle(isOn: $item.withKid) {
                        Label("Ausflug mit \(kidName)", systemImage: "figure.and.child.holdinghands")
                            .font(.caption.weight(.bold)).foregroundStyle(TW.orangeDark)
                    }
                    .tint(TW.orange)
                }
            }
            HStack(spacing: 6) {
                if let w = item.when { Pill(text: w, bg: TW.ink2, fg: .white) }
                ForEach(item.questions, id: \.self) { q in Pill(text: q, bg: TW.orangeTag, fg: TW.orangeTagText) }
                if item.when == nil && item.questions.isEmpty { Pill(text: "Alles klar", bg: TW.greenSoft, fg: TW.green) }
            }
            Text("aus: „\(item.source)“").font(.caption).foregroundStyle(TW.muted).lineLimit(2)
        }
        .card()
    }
}
