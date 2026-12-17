import SwiftUI

struct EveningPlanningView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picks: Set<UUID> = []
    @State private var newTitle = ""
    @State private var rampe = "Krippentasche packen und an die Tür stellen. Schlüssel und Autoschlüssel dazu."
    @State private var rampeDone = false
    @State private var editing: CalItem? = nil
    @State private var loaded = false

    var body: some View {
        let tomorrow = store.tomorrow
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScreenHeader(kicker: "\(TimeFmt.weekdayShort(store.now)), \(TimeFmt.hm(store.nowMinute)) · Abend-Planung",
                                 title: "Morgen, \(TimeFmt.weekdayLong(tomorrow))")
                    Text("Zwei Minuten, dann ist der Kopf frei.").foregroundStyle(TW.muted)

                    SectionTitle(text: "1. Anker für morgen")
                    anchorsCard(tomorrow)
                    ForEach(store.calendarItems(tomorrow).filter { $0.minute == nil }) { item in
                        CalItemRow(item: item, mine: store.isMine(item), corrected: store.isCorrected(item),
                                   onTime: { editing = item }, onMine: { store.setMine(item.id, !store.isMine(item)) })
                    }

                    SectionTitle(text: "2. Drei Dinge für morgen", trailing: "\(picks.count) von 3")
                    pickCard

                    SectionTitle(text: "3. Startrampe für morgen früh")
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Was legst du heute schon bereit?", text: $rampe, axis: .vertical)
                            .lineLimit(2...4)
                        Toggle("Ist erledigt", isOn: $rampeDone).tint(TW.orange)
                    }
                    .card()

                    BigButton(title: "Morgen ist vorbereitet", systemImage: "moon.stars.fill") { finish(tomorrow) }
                    Text("Pflicht-Schritt. „Später“ ist okay, die Planung kommt beim nächsten Öffnen wieder.")
                        .font(.footnote).foregroundStyle(TW.muted)
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(TW.bg)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Später") { dismiss() }.foregroundStyle(TW.muted)
                }
            }
            .sheet(item: $editing) { item in
                TimePickerSheet(title: item.title, minute: item.minute) { m in store.setOverride(item.id, minute: m) }
                    .presentationDetents([.medium])
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                picks = Set(store.tasks.filter { $0.isPick && $0.day == tomorrow && !$0.isDone }.map(\.id))
                let log = store.log(tomorrow)
                if !log.startrampe.isEmpty { rampe = log.startrampe }
            }
        }
    }

    private func anchorsCard(_ day: Date) -> some View {
        let list = store.anchors(on: day)
        return VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty { Text("Morgen keine festen Anker.").foregroundStyle(TW.muted).padding(.vertical, 6) }
            ForEach(list) { a in
                HStack {
                    Text(TimeFmt.hm(a.minute)).font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
                    Text(a.title).font(.body.weight(.semibold))
                    Spacer()
                    Text(a.source == .calendar ? (a.calendarName ?? "Kalender") : (a.source == .termin ? "Termin" : "Fester Anker"))
                        .font(.caption).foregroundStyle(TW.muted)
                }
                .padding(.vertical, 8)
            }
        }
        .card()
    }

    private var candidates: [TaskItem] {
        let t = store.today
        return store.tasks.filter { !$0.isDone && $0.kind != .gedanke && $0.kind != .termin && ($0.day == nil || $0.day == t || $0.day == store.tomorrow || $0.parked) }
    }

    private var pickCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(candidates) { t in
                let on = picks.contains(t.id)
                Button {
                    Haptics.tap()
                    if on { picks.remove(t.id) } else if picks.count < 3 { picks.insert(t.id) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? TW.orange : TW.bar)
                        Text(t.title).foregroundStyle(TW.ink)
                        Spacer()
                        Text(t.kind.label).font(.caption).foregroundStyle(TW.muted)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            HStack {
                TextField("Neues Ding für morgen", text: $newTitle)
                Button {
                    let title = newTitle.trimmingCharacters(in: .whitespaces)
                    guard !title.isEmpty else { return }
                    let t = TaskItem(title: title, day: store.tomorrow)
                    store.add(t)
                    if picks.count < 3 { picks.insert(t.id) }
                    newTitle = ""
                } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(TW.orange) }
            }
            .padding(.top, 8)
        }
        .card()
    }

    private func finish(_ tomorrow: Date) {
        for i in store.tasks.indices {
            let id = store.tasks[i].id
            if picks.contains(id) {
                store.tasks[i].day = tomorrow
                store.tasks[i].isPick = true
                store.tasks[i].parked = false
            } else if store.tasks[i].isPick && store.tasks[i].day == tomorrow {
                store.tasks[i].isPick = false
            }
        }
        store.updateLog(tomorrow) { $0.startrampe = rampe }
        store.updateLog(store.today) { $0.eveningDone = true }
        store.refreshNotifications()
        Haptics.success()
        dismiss()
    }
}
