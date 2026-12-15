import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Binding var tab: AppTab
    @State private var showQuickAdd = false
    @State private var editingTask: TaskItem? = nil
    @State private var runningRoutine: Routine? = nil
    @State private var showCheckIn = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                AppBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        header
                        checkInCard
                        nextUpCard
                        todayList
                        routinesRow
                        doneTodayCard
                        tipCard
                        Color.clear.frame(height: 80)
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
                quickAddButton
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showQuickAdd) { QuickAddSheet() }
            .sheet(item: $editingTask) { t in TaskDetailView(taskID: t.id) }
            .sheet(isPresented: $showCheckIn) { CheckInSheet() }
            .fullScreenCover(item: $runningRoutine) { r in RoutineRunView(routine: r) }
        }
    }

    // MARK: Kopfbereich

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "Guten Morgen"
        case 11..<14: return "Hallo"
        case 14..<18: return "Schönen Nachmittag"
        case 18..<23: return "Guten Abend"
        default: return "Hey, Nachteule"
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(store.data.settings.name.isEmpty ? "\(greeting)!" : "\(greeting), \(store.data.settings.name)!")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer()
            Button { tab = .progress } label: {
                ZStack {
                    ProgressRing(progress: store.levelProgress, color: Theme.violet, lineWidth: 5)
                    VStack(spacing: 0) {
                        Text("\(store.level)").font(.headline.weight(.heavy))
                        Text("Lvl").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 54, height: 54)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    // MARK: Check-in

    private var checkInCard: some View {
        let ci = store.todayCheckIn
        let hasCheckIn = store.data.checkIns[Day.key()] != nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(hasCheckIn ? "Dein Check-in" : "Wie geht's dir gerade?")
                    .font(.headline)
                Spacer()
                Button(hasCheckIn ? "Ändern" : "Mehr") { showCheckIn = true }
                    .font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { v in
                    let emoji = ["😩", "😕", "😐", "🙂", "🤩"][v - 1]
                    Button {
                        Haptics.tap()
                        var c = store.todayCheckIn
                        c.energy = v
                        if c.mood == nil { c.mood = v }
                        store.todayCheckIn = c
                    } label: {
                        Text(emoji)
                            .font(.system(size: 30))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background((ci.energy == v ? Theme.violet.opacity(0.22) : Color.primary.opacity(0.04)),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .scaleEffect(ci.energy == v ? 1.08 : 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.spring(response: 0.3), value: ci.energy)
            if let e = ci.energy {
                Text(energyHint(e))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            HStack(spacing: 10) {
                QuickToggle(symbol: "pills.fill", title: "Medis", on: ci.meds, tint: Theme.pink) {
                    var c = store.todayCheckIn; c.meds.toggle(); store.todayCheckIn = c
                }
                QuickToggle(symbol: "fork.knife", title: "Gegessen", on: ci.ate, tint: Theme.amber) {
                    var c = store.todayCheckIn; c.ate.toggle(); store.todayCheckIn = c
                }
                Button {
                    Haptics.tap()
                    var c = store.todayCheckIn; c.water += 1; store.todayCheckIn = c
                    if c.water == store.data.settings.waterGoal {
                        store.award(xp: 10, title: "Trinkziel erreicht! 💧")
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                        Text("\(ci.water)/\(store.data.settings.waterGoal)").font(.caption2.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(ci.water >= store.data.settings.waterGoal ? .white : Theme.sky)
                    .background(ci.water >= store.data.settings.waterGoal ? Theme.sky : Theme.sky.opacity(0.13),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func energyHint(_ e: Int) -> String {
        switch e {
        case 1: return "Okay, heute ganz sanft. Wähle nur eine kleine Sache – das reicht völlig. 💙"
        case 2: return "Wenig Akku. Ich schlage dir zuerst leichte oder wirklich wichtige Aufgaben vor."
        case 3: return "Solide. Ein Fokusblock von 15–25 Minuten könnte gut passen."
        case 4: return "Gute Energie! Perfekt für die Aufgabe, die du vor dir herschiebst."
        default: return "Volle Power! Nutze sie – aber vergiss Pausen und Essen nicht. ⚡️"
        }
    }

    // MARK: Als Nächstes

    @ViewBuilder
    private var nextUpCard: some View {
        if let task = store.nextTask {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Jetzt dran", systemImage: "scope")
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                    Label("\(task.estimateMinutes) Min", systemImage: "clock")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                HStack(alignment: .top, spacing: 10) {
                    Text(task.displayEmoji).font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        if let step = task.nextStep {
                            Text("Erster Mini-Schritt: \(step.title)")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.9))
                        } else if !task.ifThen.isEmpty {
                            Text(task.ifThen)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                }
                .onTapGesture { editingTask = task }
                if !task.steps.isEmpty {
                    ProgressView(value: task.stepProgress)
                        .tint(.white)
                }
                HStack(spacing: 10) {
                    Button {
                        Haptics.heavy()
                        store.focus.start(minutes: 5, taskID: task.id)
                        tab = .focus
                    } label: {
                        Label("5 Min starten", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(Theme.violet)
                    }
                    Button {
                        store.complete(task.id)
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.headline.weight(.heavy))
                            .frame(width: 50, height: 46)
                            .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    Menu {
                        Button("Fokus \(store.data.settings.focusDefaultMinutes) Min", systemImage: "timer") {
                            store.focus.start(minutes: store.data.settings.focusDefaultMinutes, taskID: task.id)
                            tab = .focus
                        }
                        Button("Bearbeiten / Schritte", systemImage: "list.bullet") { editingTask = task }
                        Button("Auf morgen verschieben", systemImage: "arrow.uturn.right") {
                            store.postpone(task.id)
                            store.celebration = Celebration(title: "Verschoben ist nicht verloren. 💙", xp: 0)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.headline.weight(.heavy))
                            .frame(width: 50, height: 46)
                            .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Theme.violet.opacity(0.35), radius: 16, y: 8)
        } else {
            VStack(spacing: 12) {
                Text(store.doneToday.isEmpty ? "🌤️" : "🏆").font(.system(size: 46))
                Text(store.doneToday.isEmpty ? "Noch nichts für heute geplant" : "Alles für heute erledigt!")
                    .font(.title3.bold())
                Text(store.doneToday.isEmpty
                     ? "Was ist das Eine, das heute passieren soll? Schreib es auf – Kopf frei."
                     : "Wahnsinn. Gönn dir jetzt bewusst eine Pause. Du hast sie verdient.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    showQuickAdd = true
                } label: {
                    Label("Aufgabe hinzufügen", systemImage: "plus")
                }
                .buttonStyle(BigButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .card(padding: 22)
        }
    }

    // MARK: Heute-Liste

    @ViewBuilder
    private var todayList: some View {
        let tasks = store.todayTasks.filter { $0.id != store.nextTask?.id }
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Danach", symbol: "list.bullet", trailing: "\(tasks.count) offen")
                ForEach(tasks.prefix(4)) { t in
                    TaskRow(task: t) { editingTask = t }
                }
                if tasks.count > 4 {
                    Button("Alle \(tasks.count) ansehen") { tab = .tasks }
                        .font(.subheadline.weight(.semibold))
                        .padding(.leading, 4)
                }
                if store.todayTasks.count > 5 {
                    Label("Tipp: Mehr als 3–5 Dinge pro Tag überfordern oft. Schieb ruhig etwas auf morgen.", systemImage: "lightbulb")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
        }
    }

    // MARK: Routinen

    @ViewBuilder
    private var routinesRow: some View {
        let routines = store.todaysRoutines
        if !routines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Routinen heute", symbol: "arrow.triangle.2.circlepath")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(routines) { r in
                            let done = r.isDone(on: Day.key())
                            Button {
                                if !done { runningRoutine = r }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(r.emoji).font(.title)
                                        Spacer()
                                        Image(systemName: done ? "checkmark.circle.fill" : "play.circle.fill")
                                            .font(.title2)
                                            .foregroundStyle(done ? Theme.mint : r.color)
                                    }
                                    Text(r.name).font(.subheadline.weight(.bold)).lineLimit(1)
                                    Text(done ? "Geschafft ✓" : "\(r.timeString) · \(r.totalMinutes) Min")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(width: 150, alignment: .leading)
                                .padding(14)
                                .background(r.color.opacity(done ? 0.08 : 0.16), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
    }

    // MARK: Geschafft

    @ViewBuilder
    private var doneTodayCard: some View {
        let done = store.doneToday
        let routinesDone = store.todaysRoutines.filter { $0.isDone(on: Day.key()) }.count
        if !done.isEmpty || routinesDone > 0 {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("🎉 Heute geschafft").font(.headline)
                    Spacer()
                    Text("\(done.count + routinesDone)")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Theme.mint)
                }
                ForEach(done.prefix(6)) { t in
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
                        Text(t.title).strikethrough(true, color: .secondary).foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            store.uncomplete(t.id)
                        } label: {
                            Image(systemName: "arrow.uturn.backward").font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tertiary)
                    }
                    .font(.subheadline)
                }
                Text("Das ist deine Erfolgsliste. Schau sie dir an, wenn der Kopf sagt „Ich hab nichts geschafft“.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .card()
        }
    }

    private var tipCard: some View {
        let tips = Tips.all
        let idx = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        let tip = tips[idx % tips.count]
        return VStack(alignment: .leading, spacing: 8) {
            Label("Tipp des Tages", systemImage: "lightbulb.fill")
                .font(.caption.weight(.heavy))
                .textCase(.uppercase)
                .foregroundStyle(Theme.amber)
            Text(tip.title).font(.headline)
            Text(tip.text).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var quickAddButton: some View {
        Button {
            Haptics.tap()
            showQuickAdd = true
        } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background(Theme.heroGradient, in: Circle())
                .shadow(color: Theme.violet.opacity(0.45), radius: 12, y: 6)
        }
        .padding(20)
        .accessibilityLabel("Schnell notieren")
    }
}

struct QuickToggle: View {
    let symbol: String
    let title: String
    let on: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: on ? "checkmark.circle.fill" : symbol)
                Text(title).font(.caption2.weight(.bold))
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(on ? .white : tint)
            .background(on ? tint : tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Ausführlicher Check-in

struct CheckInSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var ci = CheckIn()

    var body: some View {
        NavigationStack {
            Form {
                Section("Energie") {
                    ScaleRow(value: $ci.energy, emojis: ["🪫", "😕", "😐", "🙂", "⚡️"])
                }
                Section("Stimmung") {
                    ScaleRow(value: $ci.mood, emojis: ["😢", "😕", "😐", "🙂", "😄"])
                }
                Section {
                    Stepper(value: Binding(get: { ci.sleepHours ?? 7 }, set: { ci.sleepHours = $0 }), in: 0...14) {
                        Label("Schlaf: \(ci.sleepHours.map { "\($0) Std" } ?? "–")", systemImage: "bed.double.fill")
                    }
                } footer: {
                    Text("Schlafmangel verstärkt ADHS-Symptome spürbar. 7–9 Stunden sind für Erwachsene empfohlen.")
                }
                Section("Basics") {
                    Toggle(isOn: $ci.meds) { Label("Medikament genommen", systemImage: "pills.fill") }
                    Toggle(isOn: $ci.ate) { Label("Etwas Richtiges gegessen", systemImage: "fork.knife") }
                    Toggle(isOn: $ci.moved) { Label("Bewegt (Spaziergang, Sport …)", systemImage: "figure.walk") }
                    Stepper(value: $ci.water, in: 0...20) {
                        Label("Wasser: \(ci.water) Gläser", systemImage: "drop.fill")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Check-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        store.todayCheckIn = ci
                        Haptics.success()
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear { ci = store.todayCheckIn }
        }
    }
}

struct ScaleRow: View {
    @Binding var value: Int?
    let emojis: [String]

    var body: some View {
        HStack {
            ForEach(Array(emojis.enumerated()), id: \.offset) { i, e in
                Button {
                    Haptics.tap()
                    value = i + 1
                } label: {
                    Text(e)
                        .font(.system(size: 28))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(value == i + 1 ? Theme.violet.opacity(0.2) : .clear,
                                    in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
