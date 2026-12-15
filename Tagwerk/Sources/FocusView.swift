import SwiftUI

struct FocusView: View {
    @Environment(Store.self) private var store
    @State private var minutes: Int = 25
    @State private var selectedTaskID: UUID? = nil
    @State private var breakIdea = Templates.breakIdeas[0]

    private let presets = [5, 10, 15, 25, 45]

    var body: some View {
        let focus = store.focus
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 22) {
                        if focus.justFinished {
                            finishedCard
                        } else {
                            timerSection
                        }
                        if !focus.isActive && !focus.justFinished {
                            setupSection
                        }
                        infoCard
                    }
                    .padding()
                }
            }
            .navigationTitle(focus.phase == .breakTime ? "Pause" : "Fokus")
            .onAppear {
                if !focus.isActive { minutes = store.data.settings.focusDefaultMinutes }
            }
        }
    }

    private var activeTask: TaskItem? {
        if let id = store.focus.taskID { return store.task(id) }
        return nil
    }

    // MARK: Timer

    private var timerSection: some View {
        let focus = store.focus
        let color = focus.phase == .breakTime ? Theme.mint : Theme.coral
        return VStack(spacing: 18) {
            if let t = activeTask, focus.isActive {
                VStack(spacing: 6) {
                    Text("Du arbeitest an").font(.caption.weight(.bold)).foregroundStyle(.secondary).textCase(.uppercase)
                    Text("\(t.displayEmoji) \(t.title)").font(.title3.bold()).multilineTextAlignment(.center)
                    if let s = t.nextStep {
                        Button {
                            store.toggleStep(taskID: t.id, stepID: s.id)
                        } label: {
                            Label(s.title, systemImage: "circle")
                                .font(.subheadline)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Theme.violet.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if focus.phase == .breakTime {
                VStack(spacing: 6) {
                    Text(breakIdea.0).font(.system(size: 40))
                    Text(breakIdea.1).font(.headline).multilineTextAlignment(.center)
                }
            }

            VisualTimer(fraction: focus.isActive ? focus.fraction : 1,
                        label: focus.isActive ? focus.remainingString : String(format: "%02d:00", minutes),
                        sublabel: focus.isPaused ? "pausiert" : (focus.isActive ? "verbleibend" : "bereit"),
                        color: color)
                .frame(maxWidth: 300)
                .padding(.horizontal, 20)

            if focus.isActive {
                HStack(spacing: 12) {
                    Button {
                        Haptics.tap()
                        if focus.isPaused { focus.resume() } else { focus.pause() }
                    } label: {
                        Label(focus.isPaused ? "Weiter" : "Pause", systemImage: focus.isPaused ? "play.fill" : "pause.fill")
                    }
                    .buttonStyle(SoftButtonStyle())
                    Button {
                        Haptics.tap()
                        focus.addMinutes(5)
                    } label: {
                        Label("+5 Min", systemImage: "plus")
                    }
                    .buttonStyle(SoftButtonStyle(tint: Theme.sky))
                    Button {
                        focus.stop(store: store)
                    } label: {
                        Label("Stopp", systemImage: "stop.fill")
                    }
                    .buttonStyle(SoftButtonStyle(tint: Theme.coral))
                }
                if focus.phase == .focus, let t = activeTask {
                    Button {
                        let elapsed = max(1, (focus.totalSeconds - focus.remaining) / 60)
                        store.addFocusMinutes(elapsed, to: t.id)
                        store.complete(t.id)
                        focus.reset()
                    } label: {
                        Label("Aufgabe schon erledigt!", systemImage: "checkmark.seal.fill")
                    }
                    .buttonStyle(BigButtonStyle(gradient: Theme.successGradient))
                }
                Text(focus.phase == .focus
                     ? "Abgelenkt? Kein Problem. Notier den Gedanken kurz und komm zurück. 🧠"
                     : "Steh auf, beweg dich, trink was. Kein Handy-Scrollen 😉")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .card(padding: 20)
    }

    // MARK: Einrichtung

    private var setupSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Wie lange?").font(.headline)
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { m in
                    Chip(text: "\(m)", selected: minutes == m, tint: Theme.coral) { minutes = m }
                }
            }
            Stepper("Eigene Dauer: \(minutes) Min", value: $minutes, in: 1...120)
                .font(.subheadline)

            Text("Woran?").font(.headline)
            let tasks = store.todayTasks + store.somedayTasks
            if tasks.isEmpty {
                Text("Keine offenen Aufgaben – du kannst auch einfach frei fokussieren.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Picker("Aufgabe", selection: $selectedTaskID) {
                    Text("Ohne bestimmte Aufgabe").tag(UUID?.none)
                    ForEach(tasks) { t in
                        Text("\(t.displayEmoji) \(t.title)").tag(UUID?.some(t.id))
                    }
                }
                .pickerStyle(.menu)
                .onAppear {
                    if selectedTaskID == nil { selectedTaskID = store.nextTask?.id }
                }
            }

            Button {
                Haptics.heavy()
                store.focus.start(minutes: minutes, taskID: selectedTaskID)
                NotificationManager.shared.requestPermission()
            } label: {
                Label("Fokus starten", systemImage: "play.fill")
            }
            .buttonStyle(BigButtonStyle(gradient: Theme.warmGradient))

            Button {
                store.focus.start(minutes: 5, taskID: selectedTaskID)
            } label: {
                Label("Nur 5 Minuten – Starthilfe", systemImage: "hare.fill")
            }
            .buttonStyle(SoftButtonStyle(tint: Theme.coral))
        }
        .card(padding: 20)
    }

    // MARK: Fertig

    private var finishedCard: some View {
        VStack(spacing: 16) {
            Text("🎯").font(.system(size: 64))
            Text("\(store.focus.finishedMinutes) Minuten Fokus!").font(.title.bold())
            Text("Das war echte Arbeit. Jetzt eine kurze Pause – dein Gehirn lädt dabei nach.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Text(breakIdea.0).font(.title)
                Text(breakIdea.1).font(.subheadline.weight(.semibold))
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Theme.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))

            if let t = activeTask, !t.isDone {
                Button {
                    store.complete(t.id)
                    store.focus.justFinished = false
                } label: {
                    Label("„\(t.title)“ ist erledigt", systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(BigButtonStyle(gradient: Theme.successGradient))
            }
            HStack(spacing: 10) {
                Button {
                    store.focus.startBreak(minutes: store.data.settings.breakMinutes)
                } label: {
                    Label("\(store.data.settings.breakMinutes) Min Pause", systemImage: "cup.and.saucer.fill")
                }
                .buttonStyle(SoftButtonStyle(tint: Theme.mint))
                Button {
                    let id = store.focus.taskID
                    store.focus.start(minutes: store.focus.finishedMinutes, taskID: id)
                } label: {
                    Label("Noch eine Runde", systemImage: "arrow.clockwise")
                }
                .buttonStyle(SoftButtonStyle())
            }
            Button("Schließen") { store.focus.justFinished = false }
                .foregroundStyle(.secondary)
        }
        .card(padding: 22)
        .onAppear { breakIdea = Templates.breakIdeas.randomElement() ?? Templates.breakIdeas[0] }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Warum ein sichtbarer Timer?", systemImage: "info.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.violet)
            Text("Menschen mit ADHS schätzen Zeit oft ungenauer ein („Zeitblindheit“). Eine schrumpfende Fläche macht verstrichene Zeit sichtbar. Kurze Blöcke mit festen Pausen helfen, ohne dass Langeweile oder Erschöpfung überhandnehmen. Wähle lieber kürzer und hänge eine Runde dran.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
