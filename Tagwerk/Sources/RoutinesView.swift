import SwiftUI

struct RoutinesView: View {
    @Environment(Store.self) private var store
    @State private var editing: Routine? = nil
    @State private var running: Routine? = nil
    @State private var showTemplates = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Routinen nehmen deinem Kopf Entscheidungen ab. Je öfter du sie machst, desto automatischer laufen sie.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        if store.data.routines.isEmpty {
                            VStack(spacing: 12) {
                                Text("🔁").font(.system(size: 44))
                                Text("Noch keine Routinen").font(.headline)
                                Button("Vorlage wählen") { showTemplates = true }
                                    .buttonStyle(BigButtonStyle())
                            }
                            .frame(maxWidth: .infinity)
                            .card(padding: 22)
                        }

                        ForEach(store.data.routines) { r in
                            RoutineCard(routine: r,
                                        onStart: { running = r },
                                        onEdit: { editing = r })
                        }

                        HStack(spacing: 10) {
                            Button {
                                editing = Routine(name: "", emoji: "⭐️", hour: 12, minute: 0, colorIndex: store.data.routines.count)
                            } label: {
                                Label("Eigene Routine", systemImage: "plus")
                            }
                            .buttonStyle(SoftButtonStyle())
                            Button {
                                showTemplates = true
                            } label: {
                                Label("Vorlagen", systemImage: "square.grid.2x2")
                            }
                            .buttonStyle(SoftButtonStyle(tint: Theme.mint))
                        }
                        Color.clear.frame(height: 20)
                    }
                    .padding(.horizontal)
                }
            }
            .navigationTitle("Routinen")
            .sheet(item: $editing) { r in RoutineEditorView(routine: r) }
            .fullScreenCover(item: $running) { r in RoutineRunView(routine: r) }
            .confirmationDialog("Vorlage hinzufügen", isPresented: $showTemplates, titleVisibility: .visible) {
                ForEach(Templates.all, id: \.name) { t in
                    Button("\(t.emoji) \(t.name)") {
                        var copy = t
                        copy.id = UUID()
                        store.addRoutine(copy)
                        NotificationManager.shared.requestPermission()
                    }
                }
            }
        }
    }
}

struct RoutineCard: View {
    @Environment(Store.self) private var store
    let routine: Routine
    var onStart: () -> Void
    var onEdit: () -> Void

    private var last7: [Bool?] {
        (0..<7).reversed().map { i in
            let d = Day.daysAgo(i)
            guard routine.isScheduled(on: d) else { return nil }
            return routine.isDone(on: Day.key(d))
        }
    }

    var body: some View {
        let doneToday = routine.isDone(on: Day.key())
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(routine.emoji)
                    .font(.system(size: 30))
                    .frame(width: 54, height: 54)
                    .background(routine.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.name).font(.headline)
                    HStack(spacing: 8) {
                        Label(routine.timeString, systemImage: routine.reminderOn ? "bell.fill" : "bell.slash")
                        Label("\(routine.steps.count) Schritte", systemImage: "list.bullet")
                        Label("\(routine.totalMinutes) Min", systemImage: "clock")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onEdit) {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 6) {
                ForEach(Array(last7.enumerated()), id: \.offset) { i, v in
                    let d = Day.daysAgo(6 - i)
                    VStack(spacing: 3) {
                        Circle()
                            .fill(v == true ? routine.color : (v == false ? Color.primary.opacity(0.08) : Color.clear))
                            .overlay(Circle().stroke(Color.primary.opacity(v == nil ? 0.08 : 0), style: StrokeStyle(lineWidth: 1, dash: [2])))
                            .frame(width: 18, height: 18)
                        Text(d.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(action: onStart) {
                    Label(doneToday ? "Nochmal" : "Starten", systemImage: doneToday ? "checkmark" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .foregroundStyle(.white)
                        .background(doneToday ? Theme.mint : routine.color, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }
}

// MARK: - Editor

struct RoutineEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    @State private var newStep = ""
    @State private var newMinutes = 2

    private let weekdaySymbols: [(Int, String)] = [(2, "Mo"), (3, "Di"), (4, "Mi"), (5, "Do"), (6, "Fr"), (7, "Sa"), (1, "So")]
    private let emojis = ["☀️", "🌅", "🌙", "🚪", "💊", "🏋️", "🧹", "📚", "🍽️", "🛁", "🧘", "💼", "⭐️", "🐶"]

    private var isNew: Bool { !store.data.routines.contains(where: { $0.id == routine.id }) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name der Routine", text: $routine.name)
                        .font(.title3.weight(.semibold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(emojis, id: \.self) { e in
                                Button { routine.emoji = e } label: {
                                    Text(e).font(.title3)
                                        .frame(width: 40, height: 40)
                                        .background(routine.emoji == e ? routine.color.opacity(0.25) : Color.primary.opacity(0.05),
                                                    in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack(spacing: 10) {
                        ForEach(0..<Theme.routineColors.count, id: \.self) { i in
                            Circle()
                                .fill(Theme.routineColors[i])
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(Color.primary, lineWidth: routine.colorIndex == i ? 2 : 0).padding(-3))
                                .onTapGesture { routine.colorIndex = i }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Wann?") {
                    DatePicker("Uhrzeit", selection: Binding(
                        get: { Calendar.current.date(bySettingHour: routine.hour, minute: routine.minute, second: 0, of: Date()) ?? Date() },
                        set: {
                            routine.hour = Calendar.current.component(.hour, from: $0)
                            routine.minute = Calendar.current.component(.minute, from: $0)
                        }), displayedComponents: .hourAndMinute)
                    HStack(spacing: 4) {
                        ForEach(weekdaySymbols, id: \.0) { wd, label in
                            let on = routine.weekdays.contains(wd)
                            Text(label)
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(on ? routine.color : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(on ? .white : .primary)
                                .onTapGesture {
                                    if on { routine.weekdays.remove(wd) } else { routine.weekdays.insert(wd) }
                                }
                        }
                    }
                    Toggle(isOn: $routine.reminderOn) { Label("Erinnerung", systemImage: "bell.fill") }
                }

                Section {
                    ForEach($routine.steps) { $step in
                        HStack {
                            TextField("•", text: $step.emoji).frame(width: 34)
                            TextField("Schritt", text: $step.title)
                            Stepper("\(step.minutes)′", value: $step.minutes, in: 1...60)
                                .fixedSize()
                        }
                    }
                    .onDelete { routine.steps.remove(atOffsets: $0) }
                    .onMove { routine.steps.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Neuer Schritt …", text: $newStep).onSubmit(addStep)
                        Button(action: addStep) { Image(systemName: "plus.circle.fill").font(.title3) }
                            .disabled(newStep.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    HStack {
                        Text("Schritte")
                        Spacer()
                        Text("\(routine.totalMinutes) Min gesamt")
                    }
                } footer: {
                    Text("Tipp: Häng neue Gewohnheiten an etwas, das du sowieso tust („Nach dem Zähneputzen …“).")
                }

                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            store.deleteRoutine(routine.id)
                            dismiss()
                        } label: { Label("Routine löschen", systemImage: "trash") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(isNew ? "Neue Routine" : "Routine bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if isNew {
                            store.addRoutine(routine)
                        } else {
                            store.updateRoutine(routine)
                        }
                        if routine.reminderOn { NotificationManager.shared.requestPermission() }
                        dismiss()
                    }
                    .bold()
                    .disabled(routine.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func addStep() {
        let s = newStep.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        routine.steps.append(RoutineStep(title: s, emoji: "•", minutes: newMinutes))
        newStep = ""
    }
}

// MARK: - Routine ausführen (ein Schritt nach dem anderen)

struct RoutineRunView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let routine: Routine

    @State private var index = 0
    @State private var stepStart = Date()
    @State private var now = Date()
    @State private var finished = false
    @State private var doneSteps: Set<UUID> = []

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var step: RoutineStep? {
        routine.steps.indices.contains(index) ? routine.steps[index] : nil
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [routine.color.opacity(0.35), routine.color.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            AppBackground().opacity(0.6)

            VStack(spacing: 22) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .padding(12)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("\(routine.emoji) \(routine.name)").font(.headline)
                    Spacer()
                    Text("\(min(index + 1, routine.steps.count))/\(routine.steps.count)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .padding(10)
                        .background(.regularMaterial, in: Capsule())
                }

                // Schritt-Leiste
                HStack(spacing: 4) {
                    ForEach(Array(routine.steps.enumerated()), id: \.offset) { i, _ in
                        Capsule()
                            .fill(i < index ? routine.color : (i == index ? routine.color.opacity(0.5) : Color.primary.opacity(0.1)))
                            .frame(height: 6)
                    }
                }

                Spacer()

                if finished || routine.steps.isEmpty {
                    VStack(spacing: 16) {
                        Text("🎉").font(.system(size: 80))
                        Text("Routine geschafft!").font(.largeTitle.bold())
                        Text("\(doneSteps.count) von \(routine.steps.count) Schritten erledigt. Jedes Mal wird es ein bisschen automatischer.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        Button("Fertig") { dismiss() }
                            .buttonStyle(BigButtonStyle())
                            .padding(.top)
                    }
                    .transition(.scale.combined(with: .opacity))
                } else if let step {
                    VStack(spacing: 20) {
                        Text(step.emoji).font(.system(size: 72))
                        Text(step.title)
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        let elapsed = Int(now.timeIntervalSince(stepStart))
                        let total = step.minutes * 60
                        let rem = max(0, total - elapsed)
                        VisualTimer(fraction: Double(rem) / Double(max(1, total)),
                                    label: rem > 0 ? String(format: "%d:%02d", rem / 60, rem % 60) : "Zeit um",
                                    sublabel: rem > 0 ? "Richtwert" : "kein Stress",
                                    color: routine.color)
                            .frame(maxWidth: 230)
                    }
                    .id(step.id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                }

                Spacer()

                if !finished, step != nil {
                    VStack(spacing: 10) {
                        Button {
                            if let s = step { doneSteps.insert(s.id) }
                            store.data.stats.xp += 2
                            Haptics.success()
                            advance()
                        } label: {
                            Label("Erledigt – weiter", systemImage: "checkmark")
                        }
                        .buttonStyle(BigButtonStyle(gradient: LinearGradient(colors: [routine.color, routine.color.opacity(0.8)], startPoint: .leading, endPoint: .trailing)))
                        Button("Überspringen") {
                            Haptics.tap()
                            advance()
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .onReceive(ticker) { now = $0 }
        .onAppear {
            stepStart = Date()
            now = Date()
        }
    }

    private func advance() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            if index + 1 < routine.steps.count {
                index += 1
                stepStart = Date()
                now = Date()
            } else {
                finished = true
                store.completeRoutine(routine.id)
            }
        }
    }
}
