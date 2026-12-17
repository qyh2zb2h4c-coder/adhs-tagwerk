import SwiftUI

struct PlanView: View {
    @Environment(Store.self) private var store
    @State private var dayOffset = 0
    @State private var editing: TaskItem? = nil
    @State private var datePickFor: TaskItem? = nil

    private var day: Date { Calendar.german.date(byAdding: .day, value: dayOffset, to: store.today) ?? store.today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .bottom) {
                        ScreenHeader(kicker: "Woche", title: "Plan")
                        Button {
                            editing = TaskItem(title: "", day: day)
                        } label: {
                            Image(systemName: "plus").font(.title3.weight(.heavy)).foregroundStyle(TW.ink)
                                .frame(width: 44, height: 44).background(TW.orange, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    weekChips
                    dayCard
                    QuotaDayCard(day: day)
                    choresSection
                    errandsSection
                    listSection("Ohne Tag", store.inbox)
                    listSection("Später", store.parkedTasks.filter { $0.kind != .gedanke && $0.kind != .besorgung })
                    thoughtsSection
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(TW.bg)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { t in TaskEditSheet(task: t) }
            .sheet(item: $datePickFor) { t in ErrandDateSheet(task: t) }
        }
    }

    // MARK: Woche

    private var weekChips: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let d = Calendar.german.date(byAdding: .day, value: i, to: store.today) ?? store.today
                let on = i == dayOffset
                let count = store.tasks(on: d).count + store.anchors(on: d).count
                Button {
                    Haptics.tap()
                    dayOffset = i
                } label: {
                    VStack(spacing: 2) {
                        Text(i == 0 ? "Heute" : TimeFmt.weekdayShort(d)).font(.caption2.weight(.bold))
                        Text("\(Calendar.german.component(.day, from: d))").font(.headline)
                        Circle().fill(count > 0 ? (on ? TW.ink : TW.orange) : .clear).frame(width: 5, height: 5)
                    }
                    .foregroundStyle(TW.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(on ? TW.orange : TW.card, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private struct Row: Identifiable {
        var id: String
        var minute: Int?
        var title: String
        var tag: String
        var color: Color
        var task: TaskItem?
    }

    private var dayRows: [Row] {
        var rows: [Row] = store.anchors(on: day).filter { $0.source != .termin }.map {
            Row(id: $0.id, minute: $0.minute, title: $0.title, tag: $0.optional ? "Optional" : ($0.source == .calendar ? "Kalender" : "Anker"), color: $0.optional ? TW.bar : TW.ink2, task: nil)
        }
        for t in store.tasks(on: day) {
            let color: Color = t.kind == .besorgung ? TW.blue : (t.kind == .termin ? TW.ink2 : TW.orange)
            rows.append(Row(id: t.id.uuidString, minute: t.time, title: t.title, tag: t.isPick ? "Wichtig" : t.kind.label, color: color, task: t))
        }
        return rows.sorted { ($0.minute ?? 3000) < ($1.minute ?? 3000) }
    }

    private var dayCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(dayOffset == 0 ? "Heute, \(TimeFmt.longDate(day))" : TimeFmt.longDate(day)).font(.headline).padding(.bottom, 6)
            let rows = dayRows
            if rows.isEmpty { Text("Noch nichts geplant.").foregroundStyle(TW.muted).padding(.vertical, 6) }
            ForEach(rows) { r in
                Button {
                    if let t = r.task { editing = t }
                } label: {
                    HStack(spacing: 10) {
                        Text(r.minute.map(TimeFmt.hm) ?? "–").font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
                        Circle().fill(r.color).frame(width: 9, height: 9)
                        Text(r.title).foregroundStyle(TW.ink)
                        Spacer()
                        Text(r.tag).font(.caption.weight(.semibold)).foregroundStyle(TW.muted)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    // MARK: Haushalt

    private func dueLabel(_ c: Chore) -> (String, Bool) {
        let d = c.dueDate()
        let cal = Calendar.german
        if d <= store.today { return ("heute", true) }
        if cal.isDate(d, inSameDayAs: store.tomorrow) { return ("morgen", false) }
        return (TimeFmt.weekdayShort(d), false)
    }

    private var choresSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Haushalt")
            VStack(spacing: 0) {
                ForEach(store.chores.sorted { $0.dueDate() < $1.dueDate() }) { c in
                    let due = dueLabel(c)
                    Menu {
                        Button("Jetzt machen") {
                            store.planChore(c, day: store.today)
                            if let t = store.tasks.first(where: { $0.choreID == c.id && !$0.isDone }) { store.start(t.id) }
                        }
                        Button("Heute einplanen") { store.planChore(c, day: store.today) }
                        Button("Morgen einplanen") { store.planChore(c, day: store.tomorrow) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(.body.weight(.semibold)).foregroundStyle(TW.ink)
                                Text("\(c.ruleText) · \(c.steps.count) \(c.steps.count == 1 ? "Schritt" : "Schritte")")
                                    .font(.caption).foregroundStyle(TW.muted)
                            }
                            Spacer()
                            Pill(text: due.0, bg: due.1 ? TW.orange : TW.line)
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .card()
            Text("Tagwerk verteilt den Haushalt nur in deine freien Fenster. Fällige Sachen tauchen automatisch in der Morgen-Planung auf. Ändern kannst du alles unter Ich › Haushalt.")
                .font(.footnote).foregroundStyle(TW.muted).padding(.horizontal, 4)
        }
    }

    // MARK: Besorgungen

    private var tourAnchor: DayAnchor? {
        store.fixedAnchors(on: store.today).first { $0.travel > 0 && $0.minute > store.nowMinute }
    }

    private var errandsSection: some View {
        let errands = store.errands
        let open = errands.filter { $0.time == nil }
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Besorgungen", trailing: "\(open.count) ohne Termin")
            if open.count >= 2, let a = tourAnchor {
                let start = a.minute + a.duration
                let end = start + open.prefix(3).count * 15
                VStack(alignment: .leading, spacing: 8) {
                    Text("Vorschlag: als eine Tour").font(.caption.weight(.heavy)).foregroundStyle(TW.orangeDark)
                    Text("\(open.prefix(3).map(\.title).joined(separator: ", ")) direkt nach \(a.title): heute \(TimeFmt.hm(start)) bis \(TimeFmt.hm(end)). Dann musst du nur einmal los.")
                        .font(.subheadline)
                    BigButton(title: "Tour übernehmen", systemImage: "car") {
                        var m = start
                        for t in open.prefix(3) {
                            var t2 = t
                            t2.day = store.today; t2.time = m; t2.parked = false; t2.minutes = 15
                            store.update(t2)
                            m += 15
                        }
                    }
                }
                .card(TW.orangeSoft)
            }
            VStack(spacing: 0) {
                if errands.isEmpty { Text("Keine offenen Besorgungen.").foregroundStyle(TW.muted).padding(.vertical, 6) }
                ForEach(errands) { e in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(.body.weight(.semibold))
                            if !e.questions.isEmpty { Text(e.questions.joined(separator: " · ")).font(.caption).foregroundStyle(TW.orangeDark) }
                        }
                        Spacer()
                        errandMenu(e)
                    }
                    .padding(.vertical, 8)
                    .contextMenu {
                        Button("Erledigt") { store.complete(e.id) }
                        Button("Bearbeiten") { editing = e }
                        Button("Löschen", role: .destructive) { store.delete(e.id) }
                    }
                }
            }
            .card()
        }
    }

    private func slotLabel(_ t: TaskItem) -> String {
        guard let d = t.day else { return "Terminieren" }
        let dayText = d == store.today ? "Heute" : (d == store.tomorrow ? "Morgen" : TimeFmt.weekdayShort(d))
        if let m = t.time { return "\(dayText) \(TimeFmt.hm(m))" }
        return dayText
    }

    private func errandMenu(_ e: TaskItem) -> some View {
        Menu {
            if let a = tourAnchor {
                Button("Heute nach \(a.title) (\(TimeFmt.hm(a.minute + a.duration)))") { set(e, store.today, a.minute + a.duration) }
            }
            Button("Heute 15:00") { set(e, store.today, 15 * 60) }
            Button("Morgen 13:00") { set(e, store.tomorrow, 13 * 60) }
            Button("Samstag 10:30") { set(e, Chore.next(weekday: 7, onOrAfter: store.tomorrow, cal: .german), 10 * 60 + 30) }
            Button("Datum und Uhrzeit wählen …") { datePickFor = e }
            Button("Erledigt") { store.complete(e.id) }
            if e.day != nil { Button("Termin entfernen") { set(e, nil, nil) } }
        } label: {
            Text(slotLabel(e)).font(.subheadline.weight(.bold))
                .foregroundStyle(e.day == nil ? TW.ink : .white)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(e.day == nil ? TW.orange : TW.ink2, in: Capsule())
        }
    }

    private func set(_ e: TaskItem, _ day: Date?, _ minute: Int?) {
        var t = e
        t.day = day
        t.time = minute
        t.parked = false
        store.update(t)
        Haptics.tap()
    }

    // MARK: Listen

    @ViewBuilder
    private func listSection(_ title: String, _ list: [TaskItem]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: title, trailing: "\(list.count)")
                VStack(spacing: 0) {
                    ForEach(list) { t in
                        HStack {
                            Button { editing = t } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).font(.body.weight(.semibold)).foregroundStyle(TW.ink)
                                    if let w = t.whenLabel { Text(w).font(.caption).foregroundStyle(TW.muted) }
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Button("Heute") { set(t, store.today, t.time) }.font(.caption.weight(.bold)).buttonStyle(.bordered)
                            Button("Morgen") { set(t, store.tomorrow, t.time) }.font(.caption.weight(.bold)).buttonStyle(.bordered)
                        }
                        .padding(.vertical, 6)
                    }
                }
                .card()
            }
        }
    }

    @ViewBuilder
    private var thoughtsSection: some View {
        let list = store.thoughts
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Gedanken geparkt", trailing: "\(list.count)")
                VStack(spacing: 0) {
                    ForEach(list) { t in
                        HStack {
                            Text(t.title).font(.subheadline)
                            Spacer()
                            Menu {
                                Button("Als Aufgabe") { var t2 = t; t2.kind = .aufgabe; t2.parked = false; store.update(t2) }
                                Button("Als Besorgung") { var t2 = t; t2.kind = .besorgung; store.update(t2) }
                                Button("Erledigt, kann weg") { store.complete(t.id) }
                            } label: { Image(systemName: "ellipsis.circle").foregroundStyle(TW.muted) }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .card()
            }
        }
    }
}

struct ErrandDateSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let task: TaskItem
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(task.title).font(.headline)
                DatePicker("Wann", selection: $date, in: Date()...)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "de_DE"))
                BigButton(title: "Terminieren") {
                    var t = task
                    t.day = Calendar.german.startOfDay(for: date)
                    t.time = TimeFmt.minuteOfDay(date)
                    t.parked = false
                    store.update(t)
                    dismiss()
                }
            }
            .padding()
        }
    }
}
