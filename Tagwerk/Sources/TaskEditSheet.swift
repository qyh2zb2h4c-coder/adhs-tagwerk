import SwiftUI

struct TaskEditSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var t: TaskItem
    @State private var hasDay: Bool
    @State private var hasTime: Bool
    @State private var dayDate: Date
    @State private var timeDate: Date
    @State private var newStep = ""
    private let isNew: Bool

    init(task: TaskItem) {
        _t = State(initialValue: task)
        _hasDay = State(initialValue: task.day != nil)
        _hasTime = State(initialValue: task.time != nil)
        _dayDate = State(initialValue: task.day ?? Calendar.german.startOfDay(for: Date()))
        let m = task.time ?? 15 * 60
        _timeDate = State(initialValue: Calendar.german.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date())
        isNew = Store.shared.task(task.id) == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Was?", text: $t.title)
                    Picker("Art", selection: $t.kind) {
                        ForEach(TaskKind.allCases) { k in Text(k.label).tag(k) }
                    }
                    Stepper("Geschätzt: \(t.minutes) Min", value: $t.minutes, in: 5...240, step: 5)
                    Toggle("Sitz-Aufgabe (Zeitblock möglich)", isOn: $t.isDesk)
                    Toggle("Eins der drei wichtigen Dinge", isOn: $t.isPick)
                }
                Section("Wann") {
                    Toggle("Bestimmter Tag", isOn: $hasDay)
                    if hasDay {
                        DatePicker("Tag", selection: $dayDate, displayedComponents: .date)
                        Toggle("Feste Uhrzeit", isOn: $hasTime)
                        if hasTime {
                            DatePicker("Uhrzeit", selection: $timeDate, displayedComponents: .hourAndMinute)
                        }
                    }
                }
                .environment(\.locale, Locale(identifier: "de_DE"))
                if !t.questions.isEmpty {
                    Section("Offene Fragen") {
                        ForEach(t.questions, id: \.self) { q in Text(q).foregroundStyle(TW.orangeDark) }
                        Button("Ist geklärt") { t.questions = [] }
                    }
                }
                Section("Schritte (optional, ohne Countdown)") {
                    ForEach($t.steps) { $s in
                        HStack {
                            TextField("Schritt", text: $s.title)
                            Menu {
                                Button("Keine Wartezeit") { s.wait = 0 }
                                Button("Danach 2 Min warten") { s.wait = 120 }
                                Button("Danach 5 Min warten") { s.wait = 300 }
                                Button("Danach 10 Min warten") { s.wait = 600 }
                            } label: {
                                Image(systemName: s.wait > 0 ? "hourglass.circle.fill" : "hourglass.circle").foregroundStyle(TW.muted)
                            }
                        }
                    }
                    .onDelete { t.steps.remove(atOffsets: $0) }
                    .onMove { t.steps.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Neuer Schritt", text: $newStep)
                        Button {
                            let s = newStep.trimmingCharacters(in: .whitespaces)
                            guard !s.isEmpty else { return }
                            t.steps.append(Step(title: s))
                            newStep = ""
                        } label: { Image(systemName: "plus.circle.fill").foregroundStyle(TW.orange) }
                    }
                }
                if let src = t.source {
                    Section("Aus deinem Gedanken") { Text("„\(src)“").foregroundStyle(TW.muted) }
                }
                if !isNew {
                    Section {
                        Button("Auf Später legen") { store.park(t.id); dismiss() }
                        Button("Löschen", role: .destructive) { store.delete(t.id); dismiss() }
                    }
                }
            }
            .navigationTitle(isNew ? "Neu" : "Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { save() }.disabled(t.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        var x = t
        x.title = x.title.trimmingCharacters(in: .whitespaces)
        x.day = hasDay ? Calendar.german.startOfDay(for: dayDate) : nil
        x.time = hasDay && hasTime ? TimeFmt.minuteOfDay(timeDate) : nil
        if x.day != nil { x.parked = false; x.whenLabel = nil }
        if isNew { store.add(x) } else { store.update(x) }
        dismiss()
    }
}
