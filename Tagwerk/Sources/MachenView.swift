import SwiftUI

struct MachenView: View {
    @Environment(Store.self) private var store
    @State private var editing: TaskItem? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .bottom) {
                        ScreenHeader(kicker: "Eins nach dem anderen", title: "Machen")
                        Button { editing = TaskItem(title: "", day: store.today) } label: {
                            Image(systemName: "plus").font(.title3.weight(.heavy)).foregroundStyle(TW.ink)
                                .frame(width: 44, height: 44).background(TW.orange, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    if let t = store.task(store.activeTaskID) {
                        TaskRunView(task: t)
                    } else {
                        if let f = store.lastFinished { finishedCard(f) }
                        nextList
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(TW.bg)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { t in TaskEditSheet(task: t) }
        }
    }

    private func finishedCard(_ t: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(t.title): fertig.").font(.title3.weight(.heavy))
            if let m = t.actualMinutes {
                Text("Gedauert hat es \(m) Minuten. Tagwerk merkt sich das für die nächste Planung, ganz ohne Uhr im Nacken.")
                    .font(.subheadline).foregroundStyle(TW.muted)
            }
            Button("Ausblenden") { store.lastFinished = nil }.font(.subheadline.weight(.bold))
        }
        .card(TW.greenSoft)
    }

    private var nextList: some View {
        let plan = store.plan(store.today)
        let planned = plan.windows.flatMap(\.tasks).compactMap { store.task($0.id) }
        let fixed = store.tasks(on: store.today).filter { $0.time != nil && $0.kind != .termin && !$0.isTrip }
        let rest = store.tasks(on: store.today).filter { t in t.time == nil && !planned.contains { $0.id == t.id } }
        let list = planned + fixed + rest
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Heute dran", trailing: "\(list.count)")
            if list.isEmpty {
                Text("Gerade nichts geplant. Leere deinen Kopf oder hol dir etwas aus dem Plan.")
                    .foregroundStyle(TW.muted).card()
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                HStack(spacing: 12) {
                    Text("\(i + 1)").font(.headline).frame(width: 32, height: 32)
                        .background(i == 0 ? TW.orange : TW.chip, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.body.weight(.bold))
                        Text(subtitle(t)).font(.caption).foregroundStyle(TW.muted)
                    }
                    Spacer()
                    Button { store.start(t.id) } label: {
                        Image(systemName: "play.fill").foregroundStyle(TW.ink)
                            .frame(width: 40, height: 40).background(TW.orange, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .card()
                .contextMenu {
                    Button("Bearbeiten") { editing = t }
                    Button("Erledigt") { store.complete(t.id) }
                    Button("Auf Später") { store.park(t.id) }
                }
            }
            Text("Haushalt und Besorgungen laufen ohne Timer: ein Schritt nach dem anderen, bis es fertig ist. Eine Uhr gibt es nur, wenn wirklich gewartet werden muss.")
                .font(.footnote).foregroundStyle(TW.muted).padding(.horizontal, 4)
        }
    }

    private func subtitle(_ t: TaskItem) -> String {
        var parts: [String] = []
        if let m = t.time { parts.append(TimeFmt.hm(m)) }
        if !t.steps.isEmpty { parts.append("\(t.steps.count) Schritte") }
        if t.isDesk { parts.append("Sitz-Aufgabe") }
        parts.append(t.kind == .aufgabe ? "\(t.minutes) Min geschätzt" : t.kind.label)
        return parts.joined(separator: " · ")
    }
}

// MARK: - Laufende Aufgabe

struct TaskRunView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let task: TaskItem
    @State private var miniStep = ""
    @State private var blockEnd: Date? = nil
    @FocusState private var miniFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Pill(text: task.isDesk ? "Sitz-Aufgabe, Zeitblock optional" : "Ohne Countdown", bg: TW.orangeSoft, fg: TW.orangeDark)
                    Spacer()
                    if !task.steps.isEmpty {
                        Text("\(min(task.stepsDone, task.steps.count)) von \(task.steps.count)").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
                    }
                }
                Text(task.title).font(.system(size: 28, weight: .heavy))
            }
            companionCard
            if task.steps.isEmpty {
                freeMode
            } else {
                stepsMode
            }
            if store.askMiniStep { miniStepCard }
            HStack(spacing: 10) {
                Button("Pausieren") { store.activeTaskID = nil }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(TW.card, in: RoundedRectangle(cornerRadius: 14))
                Button("Auf Später") { store.park(task.id) }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(TW.card, in: RoundedRectangle(cornerRadius: 14))
            }
            .font(.subheadline.weight(.bold)).foregroundStyle(TW.ink)
            .buttonStyle(.plain)
        }
    }

    // MARK: Begleitung

    private var companionCard: some View {
        let current = store.companion(for: task)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Begleitung").font(.headline)
                Spacer()
                if current != .ruhe {
                    Button {
                        open(current)
                    } label: {
                        Label("\(current.label) öffnen", systemImage: "arrow.up.forward.app")
                            .font(.caption.weight(.bold)).foregroundStyle(TW.ink)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(TW.orange, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Companion.allCases) { c in
                        Button {
                            Haptics.tap()
                            store.setCompanion(c, for: task)
                        } label: {
                            Label(c.label, systemImage: c.icon)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(c == current ? .white : TW.ink)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(c == current ? TW.ink2 : TW.line, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("Dein Hintergrund darf laufen. Tagwerk merkt sich, was dir bei welcher Aufgabe hilft, und fragt nur nach, wenn sich \(store.settings.stallMinutes) Minuten nichts bewegt.")
                .font(.caption).foregroundStyle(TW.muted)
        }
        .card()
    }

    private func open(_ c: Companion) {
        var app: URL?
        var web: URL?
        switch c {
        case .twitch:
            let ch = store.settings.twitchChannel.trimmingCharacters(in: .whitespaces)
            app = URL(string: ch.isEmpty ? "twitch://" : "twitch://stream/\(ch)")
            web = URL(string: ch.isEmpty ? "https://www.twitch.tv" : "https://www.twitch.tv/\(ch)")
        case .youtube:
            app = URL(string: "youtube://")
            web = URL(string: "https://m.youtube.com")
        case .podcast:
            app = URL(string: "podcasts://")
        case .musik:
            app = URL(string: "music://")
        case .ruhe:
            return
        }
        guard let app else { return }
        openURL(app) { ok in
            if !ok, let web { openURL(web) }
        }
    }

    // MARK: Schritte

    private var stepsMode: some View {
        let idx = min(task.stepsDone, task.steps.count)
        return VStack(alignment: .leading, spacing: 12) {
            SegmentBar(total: task.steps.count, done: idx)
            if idx < task.steps.count {
                let cur = task.steps[idx]
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let waitLeft = max(0, Int((task.waitUntil ?? .distantPast).timeIntervalSince(ctx.date)))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Jetzt dran").font(.caption.weight(.heavy)).foregroundStyle(.white.opacity(0.7))
                        Text(cur.title).font(.title2.weight(.heavy)).foregroundStyle(.white)
                        if !cur.tip.isEmpty { Text(cur.tip).font(.subheadline).foregroundStyle(.white.opacity(0.8)) }
                        if waitLeft > 0 {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Einwirkzeit \(waitLeft / 60):\(String(format: "%02d", waitLeft % 60))")
                                        .font(.title3.monospacedDigit().weight(.heavy)).foregroundStyle(TW.orange)
                                    Text("Mach kurz was anderes, Tagwerk meldet sich.").font(.caption).foregroundStyle(.white.opacity(0.7))
                                }
                                Spacer()
                                Button("Vorspulen") {
                                    var t = task
                                    t.waitUntil = nil
                                    store.update(t)
                                    Notify.cancel(["wait-\(task.id)"])
                                }
                                .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                            }
                        }
                        Button {
                            doStep(idx)
                        } label: {
                            Text(waitLeft > 0 ? "Noch warten …" : (idx == task.steps.count - 1 ? "Letzter Schritt erledigt" : "Erledigt, weiter"))
                                .font(.body.weight(.heavy)).foregroundStyle(TW.ink)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(waitLeft > 0 ? TW.bar : TW.orange, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .disabled(waitLeft > 0)
                    }
                    .card(TW.ink2, padding: 18)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(task.steps.enumerated()), id: \.element.id) { i, s in
                    HStack(spacing: 10) {
                        Image(systemName: i < idx ? "checkmark.circle.fill" : (i == idx ? "circle.inset.filled" : "circle"))
                            .foregroundStyle(i < idx ? TW.orange : (i == idx ? TW.ink : TW.bar))
                        Text(s.title).foregroundStyle(i < idx ? TW.muted : TW.ink).strikethrough(i < idx)
                        Spacer()
                        if s.wait > 0 { Text("danach \(s.wait / 60) Min warten").font(.caption).foregroundStyle(TW.muted) }
                    }
                    .padding(.vertical, 7)
                }
            }
            .card()
            Button("Ganze Aufgabe erledigt") { store.complete(task.id) }
                .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity)
        }
    }

    private func doStep(_ idx: Int) {
        var t = task
        let step = t.steps[idx]
        t.stepsDone = idx + 1
        if step.wait > 0 && idx + 1 < t.steps.count {
            let until = Date().addingTimeInterval(Double(step.wait))
            t.waitUntil = until
            Notify.schedule(id: "wait-\(t.id)", title: "Einwirkzeit vorbei",
                            body: "Weiter mit: \(t.steps[idx + 1].title)", at: until)
        } else {
            t.waitUntil = nil
        }
        store.update(t)
        store.progress()
        Haptics.tap()
        if t.stepsDone >= t.steps.count { store.complete(t.id) }
    }

    // MARK: Ohne Schritte

    private var freeMode: some View {
        VStack(alignment: .leading, spacing: 12) {
            if task.isDesk { blockCard }
            VStack(alignment: .leading, spacing: 8) {
                Text("Erster Mini-Schritt").font(.headline)
                Text("So klein, dass er lächerlich wirkt. Zum Beispiel: Ordner auf den Tisch, drei Stapel bilden.")
                    .font(.caption).foregroundStyle(TW.muted)
                HStack {
                    TextField("Mini-Schritt", text: $miniStep).focused($miniFocus)
                    Button { addMini() } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(TW.orange) }
                }
            }
            .card()
            BigButton(title: "Erledigt", systemImage: "checkmark") { store.complete(task.id) }
            Button("Bin noch dran") { store.progress(); Haptics.tap() }
                .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity)
        }
    }

    private var blockCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zeitblock (optional)").font(.headline)
            if let end = blockEnd {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, Int(end.timeIntervalSince(ctx.date)))
                    HStack {
                        Text("\(left / 60):\(String(format: "%02d", left % 60))")
                            .font(.system(size: 44, weight: .heavy, design: .rounded)).monospacedDigit()
                        Spacer()
                        Button("Block beenden") {
                            blockEnd = nil
                            Notify.cancel(["block"])
                        }
                        .font(.subheadline.weight(.bold))
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ForEach([15, 25, 45, 60], id: \.self) { m in
                        Button {
                            let end = Date().addingTimeInterval(Double(m) * 60)
                            blockEnd = end
                            Notify.schedule(id: "block", title: "Zeitblock vorbei", body: "\(task.title): kurz aufstehen, dann entscheiden, ob noch ein Block.", at: end)
                            store.progress()
                        } label: {
                            Text("\(m)").font(.headline).foregroundStyle(TW.ink)
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(TW.line, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Minuten. Oder einfach ohne Block loslegen.").font(.caption).foregroundStyle(TW.muted)
            }
        }
        .card()
    }

    private var miniStepCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Was ist der allerkleinste nächste Schritt?").font(.headline)
            HStack {
                TextField("z. B. Ersten Zettel in die Hand nehmen", text: $miniStep).focused($miniFocus)
                Button { addMini() } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(TW.orange) }
            }
            Button("Schließen") { store.askMiniStep = false }.font(.caption.weight(.bold)).foregroundStyle(TW.muted)
        }
        .card(TW.orangeSoft)
        .onAppear { miniFocus = true }
    }

    private func addMini() {
        let s = miniStep.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        var t = task
        t.steps.insert(Step(title: s), at: min(t.stepsDone, t.steps.count))
        store.update(t)
        store.progress()
        store.askMiniStep = false
        miniStep = ""
        Haptics.tap()
    }
}

// MARK: - Nachfrage bei Stillstand

struct StallSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = store.task(store.activeTaskID)
        VStack(alignment: .leading, spacing: 12) {
            Text("Kurze Nachfrage, nur weil sich nichts bewegt").font(.subheadline.weight(.semibold)).foregroundStyle(TW.muted)
            Text("Läuft's noch mit \(t?.title ?? "deiner Aufgabe")?").font(.title2.weight(.heavy))
            Text("Deine Begleitung darf weiterlaufen. Tagwerk fragt nur, wenn \(store.settings.stallMinutes) Minuten kein Schritt abgehakt wurde.")
                .font(.subheadline).foregroundStyle(TW.muted)
            BigButton(title: "Ja, läuft. Nicht mehr fragen", fill: TW.ink2, fg: .white) {
                store.stallMuted = true
                store.lastProgress = Date()
                Notify.cancel(["stall"])
                dismiss()
            }
            BigButton(title: "Hänge fest: nächster Mini-Schritt") {
                store.askMiniStep = true
                store.tab = .machen
                store.progress()
                dismiss()
            }
            Button("Kurz Pause, in 5 Min nochmal fragen") {
                store.lastProgress = Date().addingTimeInterval(-Double(max(store.settings.stallMinutes - 5, 0)) * 60)
                store.scheduleStallCheck()
                dismiss()
            }
            .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity)
        }
        .padding(20)
    }
}
