import SwiftUI

struct TaskEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State var task: TaskItem
    var isNew: Bool

    @State private var newStep = ""
    @State private var hasDue = false
    @State private var hasReminder = false
    @FocusState private var titleFocused: Bool

    private let estimates = [5, 10, 15, 25, 45, 60, 90]
    private let emojis = ["", "📞", "📧", "🧺", "🧹", "🛒", "💊", "📄", "💸", "🏃", "📚", "🍳", "🦷", "🐶", "🎁", "💻"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Was ist zu tun?", text: $task.title, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .focused($titleFocused)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(emojis, id: \.self) { e in
                                Button {
                                    Haptics.tap()
                                    task.emoji = e
                                } label: {
                                    Text(e.isEmpty ? "–" : e)
                                        .font(.title3)
                                        .frame(width: 40, height: 40)
                                        .background(task.emoji == e ? Theme.violet.opacity(0.2) : Color.primary.opacity(0.05),
                                                    in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("Wie wichtig?") {
                    HStack(spacing: 8) {
                        ForEach(Priority.allCases) { p in
                            Chip(text: p.title, symbol: p.symbol, selected: task.priority == p, tint: p.color) { task.priority = p }
                        }
                    }
                    Toggle(isOn: $task.isToday) { Label("Heute erledigen", systemImage: "sun.max.fill") }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(estimates, id: \.self) { m in
                                Chip(text: "\(m) Min", selected: task.estimateMinutes == m, tint: Theme.sky) { task.estimateMinutes = m }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Text("Energie:").font(.subheadline).foregroundStyle(.secondary)
                        ForEach(Energy.allCases) { e in
                            Chip(text: e.title, symbol: e.symbol, selected: task.energy == e, tint: Theme.mint) { task.energy = e }
                        }
                    }
                } header: {
                    Text("Wie lange & wie anstrengend?")
                } footer: {
                    Text("Realistisch eher ~\(store.realisticMinutes(for: task.estimateMinutes)) Min. \(store.estimateFactor == nil ? "Wir alle unterschätzen Zeit – mit ADHS oft noch mehr." : "Basierend auf deinen bisherigen Fokuszeiten.")")
                }

                Section {
                    ForEach($task.steps) { $step in
                        HStack {
                            Button {
                                step.done.toggle()
                            } label: {
                                Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(step.done ? Theme.mint : .secondary)
                            }
                            .buttonStyle(.plain)
                            TextField("Schritt", text: $step.title)
                        }
                    }
                    .onDelete { task.steps.remove(atOffsets: $0) }
                    .onMove { task.steps.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Nächster kleiner Schritt …", text: $newStep)
                            .onSubmit(addStep)
                        Button(action: addStep) { Image(systemName: "plus.circle.fill").font(.title3) }
                            .disabled(newStep.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if task.steps.isEmpty {
                        Menu {
                            ForEach(StepSuggestions.generic, id: \.self) { s in
                                Button(s) { task.steps.append(MicroStep(title: s)) }
                            }
                        } label: {
                            Label("Vorschläge für den Anfang", systemImage: "wand.and.stars")
                        }
                    }
                } header: {
                    Text("In Mini-Schritte zerlegen")
                } footer: {
                    Text("Jeder Schritt sollte so klein sein, dass er unter 5 Minuten dauert. Kleine Schritte senken die Starthürde.")
                }

                Section {
                    TextField("Wenn …, dann …", text: $task.ifThen, axis: .vertical)
                } header: {
                    Text("Wenn-Dann-Plan")
                } footer: {
                    Text("Beispiel: „Wenn ich nach dem Mittagessen am Schreibtisch sitze, dann öffne ich zuerst das Steuerformular.“ Wenn-Dann-Pläne verknüpfen die Aufgabe mit einem Auslöser.")
                }

                Section {
                    Toggle(isOn: $hasDue.animation()) { Label("Fälligkeitsdatum", systemImage: "calendar") }
                    if hasDue {
                        DatePicker("Fällig", selection: Binding(get: { task.due ?? defaultDate() }, set: { task.due = $0 }),
                                   displayedComponents: [.date, .hourAndMinute])
                    }
                    Toggle(isOn: $hasReminder.animation()) { Label("Erinnerung", systemImage: "bell.fill") }
                    if hasReminder {
                        DatePicker("Erinnern um", selection: Binding(get: { task.remindAt ?? defaultDate() }, set: { task.remindAt = $0 }),
                                   in: Date()..., displayedComponents: [.date, .hourAndMinute])
                        HStack(spacing: 8) {
                            ForEach([("In 15 Min", 15), ("In 1 Std", 60), ("Heute Abend", -1)], id: \.0) { item in
                                Chip(text: item.0, selected: false, tint: Theme.amber) {
                                    if item.1 > 0 {
                                        task.remindAt = Date().addingTimeInterval(TimeInterval(item.1 * 60))
                                    } else {
                                        task.remindAt = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date())
                                    }
                                }
                            }
                        }
                        Toggle(isOn: $task.nag) {
                            VStack(alignment: .leading) {
                                Text("Nerv mich nochmal")
                                Text("Bis zu \(store.data.settings.nagCount)× alle \(store.data.settings.nagIntervalMinutes) Min, bis erledigt")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Wann?")
                }

                Section("Notizen") {
                    TextField("Details, Links, Telefonnummern …", text: $task.notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            store.delete(task.id)
                            dismiss()
                        } label: {
                            Label("Aufgabe löschen", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(isNew ? "Neue Aufgabe" : "Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Hinzufügen" : "Sichern", action: saveTask)
                        .bold()
                        .disabled(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                hasDue = task.due != nil
                hasReminder = task.remindAt != nil
                if isNew { titleFocused = true }
            }
        }
    }

    private func defaultDate() -> Date {
        let next = Date().addingTimeInterval(3600)
        return Calendar.current.date(bySetting: .minute, value: 0, of: next) ?? next
    }

    private func addStep() {
        let s = newStep.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        task.steps.append(MicroStep(title: s))
        newStep = ""
    }

    private func saveTask() {
        if !hasDue { task.due = nil } else if task.due == nil { task.due = defaultDate() }
        if !hasReminder { task.remindAt = nil } else if task.remindAt == nil { task.remindAt = defaultDate() }
        task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            store.add(task)
            store.data.stats.xp += 2
            Haptics.success()
            if task.remindAt != nil {
                NotificationManager.shared.requestPermission()
            }
        } else {
            store.update(task)
        }
        dismiss()
    }
}

enum StepSuggestions {
    static let generic = [
        "Alles Nötige hinlegen",
        "2 Minuten anschauen, worum es geht",
        "Den allerersten Satz / Handgriff machen",
        "Timer auf 10 Minuten stellen",
        "Jemandem sagen, dass ich es jetzt mache"
    ]
}

// MARK: - Detailansicht

struct TaskDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var editing = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if let task = store.task(taskID) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top) {
                                Text(task.displayEmoji).font(.system(size: 44))
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(task.title).font(.title.bold())
                                    HStack(spacing: 8) {
                                        Label(task.priority.title, systemImage: task.priority.symbol)
                                            .foregroundStyle(task.priority.color)
                                        Label("\(task.estimateMinutes) Min", systemImage: "clock")
                                        Label(task.energy.title, systemImage: task.energy.symbol)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                }
                            }

                            if !task.steps.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("Mini-Schritte").font(.headline)
                                        Spacer()
                                        ProgressRing(progress: task.stepProgress, color: Theme.mint, lineWidth: 5)
                                            .frame(width: 26, height: 26)
                                    }
                                    ForEach(task.steps) { step in
                                        Button {
                                            store.toggleStep(taskID: task.id, stepID: step.id)
                                        } label: {
                                            HStack(spacing: 12) {
                                                Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                                                    .font(.title3)
                                                    .foregroundStyle(step.done ? Theme.mint : .secondary)
                                                Text(step.title)
                                                    .strikethrough(step.done)
                                                    .foregroundStyle(step.done ? .secondary : .primary)
                                                Spacer()
                                                if step.id == task.nextStep?.id {
                                                    Text("JETZT").font(.caption2.weight(.heavy))
                                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                                        .background(Theme.violet, in: Capsule())
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .card()
                            }

                            if !task.ifThen.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("Wenn-Dann-Plan", systemImage: "arrow.triangle.branch").font(.headline)
                                    Text(task.ifThen)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .card()
                            }

                            if !task.notes.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("Notizen", systemImage: "note.text").font(.headline)
                                    Text(task.notes)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .card()
                            }

                            if task.actualMinutes > 0 {
                                Label("Bisher \(task.actualMinutes) Min fokussiert daran gearbeitet", systemImage: "timer")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            VStack(spacing: 10) {
                                if task.isDone {
                                    Button {
                                        store.uncomplete(task.id)
                                    } label: {
                                        Label("Wieder öffnen", systemImage: "arrow.uturn.backward")
                                    }
                                    .buttonStyle(SoftButtonStyle())
                                } else {
                                    Button {
                                        store.focus.start(minutes: 5, taskID: task.id)
                                        store.pendingTab = .focus
                                        dismiss()
                                    } label: {
                                        Label("5 Minuten anfangen", systemImage: "play.fill")
                                    }
                                    .buttonStyle(BigButtonStyle())
                                    HStack(spacing: 10) {
                                        Button {
                                            store.focus.start(minutes: store.data.settings.focusDefaultMinutes, taskID: task.id)
                                            store.pendingTab = .focus
                                            dismiss()
                                        } label: {
                                            Label("Fokus \(store.data.settings.focusDefaultMinutes) Min", systemImage: "timer")
                                        }
                                        .buttonStyle(SoftButtonStyle())
                                        Button {
                                            store.complete(task.id)
                                            dismiss()
                                        } label: {
                                            Label("Erledigt", systemImage: "checkmark")
                                        }
                                        .buttonStyle(SoftButtonStyle(tint: Theme.mint))
                                    }
                                    Button {
                                        store.postpone(task.id)
                                        dismiss()
                                    } label: {
                                        Label("Auf morgen verschieben", systemImage: "arrow.uturn.right")
                                    }
                                    .buttonStyle(SoftButtonStyle(tint: .secondary))
                                }
                            }
                        }
                        .padding()
                    }
                } else {
                    Text("Aufgabe nicht gefunden").foregroundStyle(.secondary)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Bearbeiten") { editing = true }
                }
            }
            .sheet(isPresented: $editing) {
                if let t = store.task(taskID) {
                    TaskEditorView(task: t, isNew: false)
                }
            }
        }
    }
}
