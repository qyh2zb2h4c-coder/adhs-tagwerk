import SwiftUI

struct MorningPlanningView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var step = 1
    @State private var editing: CalItem? = nil
    @State private var choreOn: Set<UUID> = []
    @State private var extraOn: Set<UUID> = []
    @State private var prepared = false
    @State private var busy = false
    @State private var editTask: TaskItem? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case 1: calendarStep
                    case 2: pickStep
                    default: proposalStep
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(TW.bg)
            .safeAreaInset(edge: .top) {
                PlanningTopBar(title: "Morgen-Planung · \(step) von 3") { dismiss() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editTask) { t in TaskEditSheet(task: t) }
            .sheet(item: $editing) { item in
                TimePickerSheet(title: item.title, minute: item.minute) { m in
                    store.setOverride(item.id, minute: m)
                }
                .presentationDetents([.medium])
            }
            .onAppear(perform: prepare)
        }
    }

    private func prepare() {
        guard !prepared else { return }
        prepared = true
        choreOn = Set(store.dueChores(on: store.today).map(\.id))
    }

    // MARK: Schritt 1: Kalender

    private var calendarStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenHeader(kicker: TimeFmt.longDate(store.now), title: store.settings.name.isEmpty ? "Guten Morgen" : "Guten Morgen, \(store.settings.name)")
            Text("Das steht heute im Kalender. Stimmt das so?").font(.title3.weight(.bold))
            Text("Uhrzeiten, die nur im Betreff stehen, liest Tagwerk heraus. Tippe einen Eintrag an, um Uhrzeit, Fix oder Optional und Wichtig zu ändern. Korrekturen gelten nur in Tagwerk.")
                .font(.subheadline).foregroundStyle(TW.muted)
            CalendarAccessCard()
            let noTime = store.calendarItems(store.today).filter { $0.minute == nil }
            if CalendarService.shared.isAuthorized && store.calendarItems(store.today).isEmpty {
                Text("Heute keine Kalendereinträge.").foregroundStyle(TW.muted).card()
            }
            AnchorReviewList(day: store.today)
            QuotaDayCard(day: store.today)
            ForEach(noTime) { item in
                CalItemRow(item: item, mine: store.isMine(item), corrected: store.isCorrected(item),
                           onTime: { editing = item },
                           onMine: { store.setMine(item.id, !store.isMine(item)) })
            }
            Text("Pflicht-Schritt, etwa 1 Minute. Kommt bei jedem Öffnen wieder, bis er fertig ist.")
                .font(.footnote).foregroundStyle(TW.muted)
            BigButton(title: "Stimmt so, weiter") { withAnimation { step = 2 } }
        }
    }

    // MARK: Schritt 2: Was kommt rein

    private var pickStep: some View {
        let due = store.dueChores(on: store.today)
        let extra = store.inbox + store.parkedTasks.filter { $0.kind != .gedanke }
        let todayTasks = store.tasks(on: store.today)
        return VStack(alignment: .leading, spacing: 14) {
            ScreenHeader(kicker: "Schritt 2", title: "Was kommt heute rein?")
            if !todayTasks.isEmpty {
                SectionTitle(text: "Schon für heute")
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(todayTasks) { t in
                        HStack(spacing: 10) {
                            Button {
                                var x = t
                                x.isPick.toggle()
                                store.update(x)
                                Haptics.tap()
                            } label: {
                                Image(systemName: t.isPick ? "star.fill" : "star").foregroundStyle(t.isPick ? TW.orange : TW.bar)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            Button { editTask = t } label: {
                                HStack {
                                    Text(t.title).foregroundStyle(TW.ink)
                                    Spacer()
                                    Text((t.time.map { TimeFmt.hm($0) + " · " } ?? "") + "\(t.minutes) Min")
                                        .font(.caption).foregroundStyle(TW.muted)
                                    Image(systemName: "pencil").font(.caption).foregroundStyle(TW.bar)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Stern = wichtig, kommt zuerst dran. Antippen zum Bearbeiten.").font(.caption).foregroundStyle(TW.muted)
                }
                .card()
            }
            if !due.isEmpty {
                SectionTitle(text: "Haushalt, heute fällig")
                VStack(spacing: 0) {
                    ForEach(due) { c in
                        toggleRow(title: c.title, sub: "\(c.ruleText) · \(c.steps.count) Schritte", minutes: c.minutes,
                                  on: choreOn.contains(c.id)) {
                            if choreOn.contains(c.id) { choreOn.remove(c.id) } else { choreOn.insert(c.id) }
                        }
                    }
                }
                .card()
            }
            if !extra.isEmpty {
                SectionTitle(text: "Aus Später und ohne Tag")
                VStack(spacing: 0) {
                    ForEach(extra) { t in
                        toggleRow(title: t.title, sub: t.kind.label, minutes: t.minutes, on: extraOn.contains(t.id)) {
                            if extraOn.contains(t.id) { extraOn.remove(t.id) } else { extraOn.insert(t.id) }
                        }
                    }
                }
                .card()
            }
            if due.isEmpty && extra.isEmpty && todayTasks.isEmpty {
                Text("Nichts offen. Ein leichter Tag darf auch mal sein.").card()
            }
            BigButton(title: "Tag verteilen", systemImage: "sparkles") {
                busy = true
                withAnimation { step = 3 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { busy = false } }
            }
            Button("Zurück") { withAnimation { step = 1 } }.foregroundStyle(TW.muted).frame(maxWidth: .infinity)
        }
    }

    private func toggleRow(title: String, sub: String, minutes: Int, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(on ? TW.orange : TW.bar)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(TW.ink)
                    Text(sub).font(.caption).foregroundStyle(TW.muted)
                }
                Spacer()
                Text("\(minutes) Min").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: Schritt 3: Vorschlag

    private var extraTasks: [TaskItem] {
        var list: [TaskItem] = []
        for c in store.dueChores(on: store.today) where choreOn.contains(c.id) {
            list.append(store.task(for: c, day: store.today))
        }
        for t in store.tasks where extraOn.contains(t.id) {
            var t2 = t
            t2.day = store.today
            t2.parked = false
            list.append(t2)
        }
        return list
    }

    @ViewBuilder
    private var proposalStep: some View {
        if busy {
            VStack(spacing: 16) {
                ProgressView().controlSize(.large).tint(TW.orange)
                Text("Tagwerk verteilt deinen Tag").font(.title3.weight(.bold))
                Text("Kurze Sachen in kleine Lücken, Großes in lange. Wege und Puffer sind eingerechnet.")
                    .font(.subheadline).foregroundStyle(TW.muted).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.top, 120)
        } else {
            let extras = extraTasks
            let plan = store.plan(store.today, extra: extras)
            let placed = plan.windows.reduce(0) { $0 + $1.tasks.count }
            VStack(alignment: .leading, spacing: 14) {
                ScreenHeader(kicker: "Vorschlag für heute", title: placed == 0 ? "Freier Tag" : "\(placed) Dinge passen rein")
                Text("Mit Puffer (+\(Int(((store.bufferFactor - 1) * 100).rounded())) %) und Wegen eingerechnet. Was nicht passt, landet unter Später.")
                    .font(.subheadline).foregroundStyle(TW.muted)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.rows) { row in
                        TimelineRowView(row: row)
                        if row.id != plan.rows.last?.id { Divider().overlay(TW.line) }
                    }
                }
                .card()
                if !plan.unplaced.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kommt unter Später").font(.headline)
                        ForEach(plan.unplaced) { t in Text("· \(t.title)").font(.subheadline) }
                    }
                    .card(TW.orangeSoft)
                }
                BigButton(title: "So machen wir's", systemImage: "checkmark") { accept(extras, unplaced: plan.unplaced) }
                Button("Ändern") { withAnimation { step = 2 } }.foregroundStyle(TW.muted).frame(maxWidth: .infinity)
            }
        }
    }

    private func accept(_ extras: [TaskItem], unplaced: [TaskItem]) {
        let unplacedIDs = Set(unplaced.map(\.id))
        for t in extras {
            if store.index(t.id) != nil {
                store.update(t)
            } else {
                store.add(t)
            }
        }
        for id in unplacedIDs { store.park(id) }
        store.updateLog(store.today) { $0.morningDone = true }
        store.refreshNotifications()
        Haptics.success()
        dismiss()
    }
}

struct CalendarAccessCard: View {
    @Environment(Store.self) private var store
    @State private var refresh = 0

    var body: some View {
        let svc = CalendarService.shared
        Group {
            if !svc.isAuthorized {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Kalender verbinden").font(.headline)
                    Text(svc.isDenied
                         ? "Der Zugriff ist aus. Du kannst ihn in den iPhone-Einstellungen unter Tagwerk › Kalender erlauben."
                         : "Tagwerk liest deine Termine und die geteilten Kalender, die dein iPhone schon kennt. Es schreibt nichts hinein.")
                        .font(.subheadline).foregroundStyle(TW.muted)
                    if !svc.isDenied {
                        BigButton(title: "Kalender erlauben", systemImage: "calendar") {
                            Task {
                                _ = await svc.requestAccess()
                                store.calendarVersion += 1
                                refresh += 1
                            }
                        }
                    }
                }
                .card(TW.orangeSoft)
            }
        }
        .id(refresh)
    }
}

struct CalItemRow: View {
    let item: CalItem
    let mine: Bool
    let corrected: Bool
    let onTime: () -> Void
    let onMine: () -> Void

    private var note: String {
        if corrected { return "Von dir geändert" }
        switch item.found {
        case .subject: return "Uhrzeit aus Betreff erkannt"
        case .event: return "Fester Termin"
        case .none: return "Keine Uhrzeit gefunden, bitte antippen"
        }
    }

    var body: some View {
        let unknown = item.minute == nil
        HStack(alignment: .top, spacing: 12) {
            Button(action: onTime) {
                Text(item.minute.map(TimeFmt.hm) ?? "Zeit?")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(TW.ink)
                    .frame(width: 64, height: 44)
                    .background(unknown ? TW.orangeSoft : TW.bg, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(unknown ? TW.orange : TW.chip, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(item.color).frame(width: 8, height: 8)
                    Text(item.calendarName).font(.caption.weight(.semibold)).foregroundStyle(TW.muted)
                }
                Text(item.title).font(.body.weight(.bold))
                if item.found == .subject { Text("Betreff: „\(item.rawTitle)“").font(.caption).foregroundStyle(TW.muted) }
                Text(note).font(.caption.weight(.semibold)).foregroundStyle(unknown ? TW.orangeDark : TW.muted)
                Button(action: onMine) {
                    Pill(text: mine ? "Betrifft mich" : "Nur Info", bg: mine ? TW.ink2 : TW.line, fg: mine ? .white : TW.ink)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

struct TimePickerSheet: View {
    let title: String
    let minute: Int?
    let onSave: (Int?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(title).font(.headline)
                DatePicker("Uhrzeit", selection: $date, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "de_DE"))
                BigButton(title: "Übernehmen") {
                    onSave(TimeFmt.minuteOfDay(date))
                    dismiss()
                }
                Button("Keine Uhrzeit") { onSave(nil); dismiss() }.foregroundStyle(TW.muted)
            }
            .padding()
            .onAppear {
                let m = minute ?? 9 * 60
                date = Calendar.german.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
            }
        }
    }
}
