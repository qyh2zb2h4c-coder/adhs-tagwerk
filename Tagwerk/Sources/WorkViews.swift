import SwiftUI

/// Nebenjob & Co.: Stunden für einen Tag buchen, mit Rest der Woche.
struct QuotaDayCard: View {
    @Environment(Store.self) private var store
    let day: Date

    var body: some View {
        let list = store.activeQuotas(on: day)
        if !list.isEmpty && !store.isOff(on: day) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(list) { q in QuotaRow(quota: q, day: day) }
            }
            .card()
        }
    }
}

private struct QuotaRow: View {
    @Environment(Store.self) private var store
    let quota: WorkQuota
    let day: Date
    @State private var start = Date()
    @State private var loaded = false

    var body: some View {
        let booked = store.booking(quota, on: day)
        let week = store.bookedMinutes(quota, week: day)
        let rest = max(0, quota.weeklyMinutes - week)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(quota.title) an diesem Tag?").font(.headline)
                Spacer()
                Text("noch \(TimeFmt.duration(rest)) diese Woche").font(.caption.weight(.bold))
                    .foregroundStyle(rest > 0 ? TW.orangeDark : TW.green)
            }
            HStack(spacing: 6) {
                ForEach([0, 120, 180, 240, 360], id: \.self) { m in
                    let on = (booked?.minutes ?? 0) == m
                    Button {
                        Haptics.tap()
                        store.setBooking(quota, day: day, minute: TimeFmt.minuteOfDay(start), minutes: m)
                    } label: {
                        Text(m == 0 ? "Nein" : "\(m / 60) Std").font(.subheadline.weight(.bold))
                            .foregroundStyle(on ? .white : TW.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                            .background(on ? TW.ink2 : TW.line, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let b = booked {
                DatePicker("Beginn", selection: $start, displayedComponents: .hourAndMinute)
                    .environment(\.locale, Locale(identifier: "de_DE"))
                    .onChange(of: start) { _, new in
                        store.setBooking(quota, day: day, minute: TimeFmt.minuteOfDay(new), minutes: b.minutes)
                    }
                Text("\(TimeFmt.hm(b.minute)) bis \(TimeFmt.hm(b.minute + b.minutes)), Tagwerk plant drumherum.")
                    .font(.caption).foregroundStyle(TW.muted)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let m = booked?.minute ?? 9 * 60
            start = Calendar.german.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }
    }
}

/// Einstellungen: Arbeit, krank/Urlaub, Nebenjob.
struct WorkEditor: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle("Krank oder Urlaub", isOn: Binding(
                    get: { store.settings.offUntil.map { $0 >= store.today } ?? false },
                    set: { on in store.settings.offUntil = on ? store.today : nil }))
                .tint(TW.orange)
                if let u = store.settings.offUntil, u >= store.today {
                    DatePicker("bis einschließlich", selection: Binding(
                        get: { u }, set: { store.settings.offUntil = Calendar.german.startOfDay(for: $0) }),
                               in: store.today..., displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                }
            } footer: {
                Text("Solange fallen Arbeit und Nebenjob aus dem Plan. Danach kommen sie von selbst zurück.")
            }
            Section("Feste Arbeitszeiten") {
                ForEach($store.anchors) { $a in
                    if a.isWork == true {
                        NavigationLink {
                            AnchorDetail(anchor: $a)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(a.title): \(TimeFmt.hm(a.minute)) bis \(TimeFmt.hm(a.minute + a.duration))")
                                Text(daysText(a.weekdays) + validText(a)).font(.caption).foregroundStyle(TW.muted)
                            }
                        }
                    }
                }
                Button("Arbeitszeit hinzufügen") {
                    store.anchors.append(AnchorTemplate(title: "Arbeit", minute: 8 * 60, weekdays: [2], travel: 20, duration: 8 * 60, isWork: true))
                }
            }
            Section {
                ForEach($store.quotas) { $q in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Name", text: $q.title).font(.headline)
                        Stepper("\(TimeFmt.duration(q.weeklyMinutes)) pro Woche", value: $q.weeklyMinutes, in: 60...2400, step: 30)
                        Stepper("Weg: \(q.travel) Min", value: $q.travel, in: 0...90, step: 5)
                    }
                }
                .onDelete { store.quotas.remove(atOffsets: $0) }
                Button("Kontingent hinzufügen") {
                    store.quotas.append(WorkQuota(title: "Nebenjob", weeklyMinutes: 6 * 60))
                }
            } header: {
                Text("Stunden pro Woche, Tage flexibel")
            } footer: {
                Text("Welche Tage, entscheidest du in der Abend-Planung oder unter Plan. Tagwerk zeigt, wie viele Stunden diese Woche noch offen sind.")
            }
        }
        .navigationTitle("Arbeit")
    }

    private func daysText(_ w: [Int]) -> String {
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        return [2, 3, 4, 5, 6, 7, 1].filter { w.contains($0) }.map { names[$0 - 1] }.joined(separator: ", ")
    }

    private func validText(_ a: AnchorTemplate) -> String {
        var s = ""
        if let f = a.validFrom { s += " · ab \(TimeFmt.longDate(f))" }
        if let u = a.validUntil { s += " · bis \(TimeFmt.longDate(u))" }
        return s
    }
}
