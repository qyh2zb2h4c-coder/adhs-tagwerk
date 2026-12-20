import SwiftUI

/// Liste der Anker und Termine eines Tages zum Durchsehen und Bearbeiten.
/// Antippen öffnet die Bearbeitung: Uhrzeit, Fix / Optional / Nur Info, Wichtig.
struct AnchorReviewList: View {
    @Environment(Store.self) private var store
    let day: Date
    @State private var editing: DayAnchor? = nil

    var body: some View {
        let list = store.anchors(on: day, includeHidden: true)
        VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty { Text("Keine festen Anker.").foregroundStyle(TW.muted).padding(.vertical, 6) }
            ForEach(list) { a in
                Button { editing = a } label: { AnchorReviewRow(anchor: a) }
                    .buttonStyle(.plain)
                if a.id != list.last?.id { Divider().overlay(TW.line) }
            }
        }
        .card()
        .sheet(item: $editing) { a in
            AnchorEditSheet(anchor: a, day: day).presentationDetents([.medium, .large])
        }
        Text("Antippen zum Bearbeiten. Optional heißt: kann, muss nicht. Es blockiert keine Zeit im Plan.")
            .font(.footnote).foregroundStyle(TW.muted).padding(.horizontal, 4)
    }
}

struct AnchorReviewRow: View {
    @Environment(Store.self) private var store
    let anchor: DayAnchor

    var body: some View {
        let status = store.status(of: anchor)
        HStack(alignment: .center, spacing: 10) {
            Text(TimeFmt.hm(anchor.minute))
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(status == .fix ? TW.ink : TW.muted)
                .frame(width: 46, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if anchor.important { Image(systemName: "star.fill").font(.caption).foregroundStyle(TW.orange) }
                    Text(anchor.title).font(.body.weight(.semibold))
                        .foregroundStyle(status == .info ? TW.muted : TW.ink)
                        .strikethrough(status == .info && anchor.source == .routine)
                        .multilineTextAlignment(.leading)
                }
                Text((anchor.duration >= 60 ? "bis \(TimeFmt.hm(anchor.minute + anchor.duration)) · " : "") + sourceText).font(.caption).foregroundStyle(TW.muted)
            }
            Spacer(minLength: 4)
            statusPill(status)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(TW.bar)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private var sourceText: String {
        switch anchor.source {
        case .routine: return anchor.travel > 0 ? "Fester Anker · \(anchor.travel) Min Weg" : "Fester Anker"
        case .calendar: return anchor.calendarName ?? "Kalender"
        case .termin: return "Termin aus Tagwerk"
        }
    }

    @ViewBuilder
    private func statusPill(_ s: AnchorStatus) -> some View {
        switch s {
        case .fix: Pill(text: "Fix", bg: TW.ink2, fg: .white)
        case .optional: Pill(text: "Optional", bg: TW.line, fg: TW.muted)
        case .info: Pill(text: anchor.source == .routine ? "Entfällt" : "Nur Info", bg: TW.line, fg: TW.muted)
        }
    }
}

struct AnchorEditSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let anchor: DayAnchor
    let day: Date
    @State private var time = Date()
    @State private var status: AnchorStatus = .fix
    @State private var important = false
    @State private var wholeCalendar = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(anchor.title).font(.headline)
                    if let raw = anchor.rawTitle {
                        Text("Uhrzeit aus dem Betreff „\(raw)“ gelesen").font(.caption).foregroundStyle(TW.muted)
                    }
                    DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                }
                Section {
                    if anchor.source != .termin {
                    Picker("Wie fest?", selection: $status) {
                        Text("Fix").tag(AnchorStatus.fix)
                        Text("Optional").tag(AnchorStatus.optional)
                        Text(anchor.source == .routine ? "Entfällt" : "Nur Info").tag(AnchorStatus.info)
                    }
                    .pickerStyle(.segmented)
                    }
                    Toggle(isOn: $important) {
                        Label("Wichtig", systemImage: "star.fill")
                    }
                    .tint(TW.orange)
                } footer: {
                    Text(footer)
                }
                if anchor.source == .calendar, let cal = anchor.calendarName, anchor.calendarID != nil {
                    Section {
                        Toggle("Alles aus „\(cal)“ ist optional", isOn: $wholeCalendar).tint(TW.orange)
                    } footer: {
                        Text("Praktisch für Spielpläne oder Veranstaltungs-Kalender.")
                    }
                }
                Section {
                    Text("Änderungen gelten nur in Tagwerk und nur für diesen Tag. Der Kalender bleibt unverändert.")
                        .font(.caption).foregroundStyle(TW.muted)
                }
            }
            .navigationTitle("Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { save() } }
            }
            .onAppear {
                time = Calendar.german.date(bySettingHour: anchor.minute / 60, minute: anchor.minute % 60, second: 0, of: Date()) ?? Date()
                status = store.status(of: anchor)
                important = anchor.important
                if let id = anchor.calendarID { wholeCalendar = (store.settings.optionalCalendars ?? []).contains(id) }
            }
        }
    }

    private var footer: String {
        switch status {
        case .fix: return "Fix: Tagwerk plant drumherum, mit Weg und Aufbruch-Hinweisen."
        case .optional: return "Optional: steht im Tag, blockiert aber keine Zeit. Kann, muss nicht."
        case .info: return anchor.source == .routine ? "Entfällt: an diesem Tag nicht dabei." : "Nur Info: betrifft dich nicht, taucht im Plan nicht auf."
        }
    }

    private func save() {
        let m = TimeFmt.minuteOfDay(time)
        if m != anchor.minute { store.setMinute(m, for: anchor) }
        if let id = anchor.calendarID {
            let was = (store.settings.optionalCalendars ?? []).contains(id)
            if was != wholeCalendar { store.setCalendarOptional(id, wholeCalendar) }
        }
        if wholeCalendar && status == .fix { status = .optional }
        if anchor.source != .termin { store.setStatus(status, for: anchor) }
        store.setImportant(important, for: anchor)
        store.refreshNotifications()
        Haptics.success()
        dismiss()
    }
}
