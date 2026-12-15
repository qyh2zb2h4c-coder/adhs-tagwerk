import SwiftUI

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var page = 0
    @State private var name = ""
    @State private var pickMorning = true
    @State private var pickEvening = true
    @State private var pickLeave = false
    @State private var medsOn = false
    @State private var firstTask = ""

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    welcome.tag(0)
                    principles.tag(1)
                    nameStep.tag(2)
                    routinesStep.tag(3)
                    firstTaskStep.tag(4)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: page)

                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? Theme.violet : Color.primary.opacity(0.15))
                            .frame(width: i == page ? 24 : 8, height: 8)
                    }
                }
                .animation(.spring(), value: page)
                .padding(.bottom, 16)

                Button {
                    Haptics.tap()
                    if page < 4 {
                        page += 1
                    } else {
                        finish()
                    }
                } label: {
                    Text(buttonTitle)
                }
                .buttonStyle(BigButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    private var buttonTitle: String {
        switch page {
        case 0: return "Los geht's"
        case 3: return "Weiter"
        case 4: return firstTask.isEmpty ? "Ohne Aufgabe starten" : "Fertig – Tag starten! 🚀"
        default: return "Weiter"
        }
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle().fill(Theme.heroGradient).frame(width: 150, height: 150)
                    .shadow(color: Theme.violet.opacity(0.5), radius: 30, y: 10)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 70, weight: .bold))
                    .foregroundStyle(.white)
            }
            Text("Tagwerk").font(.system(size: 44, weight: .heavy, design: .rounded))
            Text("Dein freundlicher Begleiter durch den Tag –\ngebaut für Köpfe mit ADHS.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            Spacer()
        }
        .padding(24)
    }

    private var principles: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("So funktioniert's").font(.largeTitle.bold())
            PrincipleRow(emoji: "🎯", title: "Eine Sache nach der anderen", text: "Du siehst immer nur, was jetzt dran ist.")
            PrincipleRow(emoji: "👣", title: "Winzige Schritte", text: "Große Aufgaben werden klein. Starten wird leicht.")
            PrincipleRow(emoji: "⏳", title: "Zeit sichtbar machen", text: "Ein Timer, den du sehen kannst – gegen Zeitblindheit.")
            PrincipleRow(emoji: "🔔", title: "Erinnert dich – auch mehrmals", text: "Bis es wirklich erledigt ist.")
            PrincipleRow(emoji: "🎉", title: "Sofort belohnt", text: "XP, Level und Konfetti für jeden Fortschritt.")
            PrincipleRow(emoji: "💙", title: "Ohne Druck", text: "Verschieben ist okay. Ein schlechter Tag zerstört nichts.")
            Spacer()
        }
        .padding(24)
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text("Wie darf ich dich nennen?").font(.largeTitle.bold())
            TextField("Dein Vorname", text: $name)
                .font(.title2)
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .submitLabel(.next)
                .onSubmit { page = 3 }
            Text("Damit ich dich freundlich begrüßen kann. Bleibt nur auf deinem Gerät.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Spacer()
        }
        .padding(24)
    }

    private var routinesStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Text("Starte mit Routinen").font(.largeTitle.bold())
            Text("Routinen sparen Kraft, weil du nicht jedes Mal neu entscheiden musst. Wähle aus – du kannst alles später ändern.")
                .foregroundStyle(.secondary)
            RoutinePickRow(emoji: "🌅", title: "Morgenroutine", detail: "Wasser, Medis, Frühstück, Tagesplan", on: $pickMorning)
            RoutinePickRow(emoji: "🌙", title: "Abendroutine", detail: "Sachen bereitlegen, Bildschirm aus, 3 gute Dinge", on: $pickEvening)
            RoutinePickRow(emoji: "🚪", title: "Aus dem Haus gehen", detail: "Checkliste: Schlüssel, Handy, Herd …", on: $pickLeave)
            RoutinePickRow(emoji: "💊", title: "Medikamenten-Erinnerung", detail: "Täglich um 8:00 (änderbar)", on: $medsOn)
            Spacer()
        }
        .padding(24)
    }

    private var firstTaskStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text("Was ist heute das Wichtigste?").font(.largeTitle.bold())
            TextField("z. B. Arzttermin vereinbaren", text: $firstTask)
                .font(.title3)
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            Text("Nur eine Sache. Wenn du die schaffst, war der Tag ein Erfolg.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("Als Nächstes fragt dein iPhone, ob Tagwerk dir Mitteilungen schicken darf. Bitte erlauben – sonst kann ich dich nicht erinnern. 🔔")
                .font(.footnote.weight(.semibold))
                .padding(12)
                .background(Theme.amber.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
            Spacer()
            Spacer()
        }
        .padding(24)
    }

    private func finish() {
        var s = store.data.settings
        s.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.medsReminderOn = medsOn
        s.onboarded = true
        store.data.settings = s

        var routines: [Routine] = []
        if pickMorning { routines.append(Templates.morning) }
        if pickEvening { routines.append(Templates.evening) }
        if pickLeave { routines.append(Templates.leaveHouse) }
        for r in routines { store.addRoutine(r) }

        let t = firstTask.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty {
            var task = TaskItem(title: t)
            task.priority = .must
            task.isToday = true
            task.steps = [MicroStep(title: "Alles Nötige bereitlegen"), MicroStep(title: "Die ersten 5 Minuten machen")]
            store.add(task)
        }
        store.save()
        NotificationManager.shared.requestPermission { _ in
            Store.shared.rescheduleAll()
        }
        store.award(xp: 20, title: "Willkommen bei Tagwerk! 🎉", big: true)
    }
}

struct PrincipleRow: View {
    let emoji: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(emoji)
                .font(.title2)
                .frame(width: 46, height: 46)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct RoutinePickRow: View {
    let emoji: String
    let title: String
    let detail: String
    @Binding var on: Bool

    var body: some View {
        Button {
            Haptics.tap()
            on.toggle()
        } label: {
            HStack(spacing: 14) {
                Text(emoji).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(on ? Theme.mint : .secondary)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
