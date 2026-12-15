import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var settings = AppSettings()
    @State private var loaded = false
    @State private var confirmReset = false

    private func timeBinding(hour: WritableKeyPath<AppSettings, Int>, minute: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: settings[keyPath: hour], minute: settings[keyPath: minute], second: 0, of: Date()) ?? Date() },
            set: {
                settings[keyPath: hour] = Calendar.current.component(.hour, from: $0)
                settings[keyPath: minute] = Calendar.current.component(.minute, from: $0)
            })
    }

    var body: some View {
        Form {
            Section("Du") {
                TextField("Dein Name", text: $settings.name)
                Toggle("Haptisches Feedback", isOn: $settings.hapticsOn)
            }

            Section {
                Stepper("Nachfassen: \(settings.nagCount)×", value: $settings.nagCount, in: 0...6)
                Stepper("Abstand: \(settings.nagIntervalMinutes) Min", value: $settings.nagIntervalMinutes, in: 5...60, step: 5)
            } header: {
                Text("Erinnerungen an Aufgaben")
            } footer: {
                Text("Wenn „Nerv mich nochmal“ an ist, erinnert Tagwerk mehrfach – bis du die Aufgabe abhakst.")
            }

            Section("Tägliche Impulse") {
                Toggle("Morgens: Tag planen", isOn: $settings.dailyPlanReminderOn)
                if settings.dailyPlanReminderOn {
                    DatePicker("Uhrzeit", selection: timeBinding(hour: \.dailyPlanHour, minute: \.dailyPlanMinute), displayedComponents: .hourAndMinute)
                }
                Toggle("Abends: Rückblick", isOn: $settings.eveningReviewOn)
                if settings.eveningReviewOn {
                    DatePicker("Uhrzeit", selection: timeBinding(hour: \.eveningHour, minute: \.eveningMinute), displayedComponents: .hourAndMinute)
                }
                Toggle("Medikamenten-Erinnerung", isOn: $settings.medsReminderOn)
                if settings.medsReminderOn {
                    DatePicker("Uhrzeit", selection: timeBinding(hour: \.medsHour, minute: \.medsMinute), displayedComponents: .hourAndMinute)
                }
            }

            Section("Fokus & Alltag") {
                Stepper("Standard-Fokus: \(settings.focusDefaultMinutes) Min", value: $settings.focusDefaultMinutes, in: 5...90, step: 5)
                Stepper("Pause: \(settings.breakMinutes) Min", value: $settings.breakMinutes, in: 1...30)
                Stepper("Trinkziel: \(settings.waterGoal) Gläser", value: $settings.waterGoal, in: 1...15)
            }

            Section {
                Button("Mitteilungen erlauben / prüfen") {
                    NotificationManager.shared.requestPermission()
                }
                Button("Alle Erinnerungen neu planen") {
                    store.rescheduleAll()
                    store.celebration = Celebration(title: "Erinnerungen aktualisiert 🔔", xp: 0)
                }
            }

            Section {
                Button("Alle Daten löschen", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Deine Daten bleiben nur auf diesem Gerät. Es gibt kein Konto und keine Cloud.\n\nTagwerk Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Einstellungen")
        .onAppear {
            if !loaded {
                settings = store.data.settings
                loaded = true
            }
        }
        .onChange(of: settings) { _, newValue in
            guard loaded else { return }
            store.data.settings = newValue
            store.save()
            NotificationManager.shared.scheduleDaily(settings: newValue)
        }
        .confirmationDialog("Wirklich alles löschen?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Alles löschen", role: .destructive) {
                store.resetAll()
            }
        } message: {
            Text("Aufgaben, Routinen, Fortschritt und Einstellungen werden entfernt.")
        }
    }
}
