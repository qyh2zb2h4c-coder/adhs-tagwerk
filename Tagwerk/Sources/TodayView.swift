import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let plan = store.plan(store.today)
        let log = store.log(store.today)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if !log.morningDone { morningBanner }
                    WorkAskCard()
                    ClockiStatusLine()
                    if let reset = log.resetAt { resetBanner(reset) }
                    nextAnchorCard(plan)
                    freizeitCard(plan)
                    BigButton(title: "Plan ist geplatzt", systemImage: "arrow.triangle.2.circlepath") {
                        store.showReset = true
                    }
                    HStack(spacing: 10) {
                        smallButton("Morgen-Planung", "sunrise") { store.planning = .morning }
                        smallButton("Abend-Planung", "moon.stars") { store.planning = .evening }
                    }
                    SectionTitle(text: "Dein Tag", trailing: "jetzt \(TimeFmt.hm(store.nowMinute))")
                    timeline(plan)
                    if !plan.unplaced.isEmpty { unplacedCard(plan.unplaced) }
                    laterCard
                    Text("Puffer: Deine Schätzungen liegen im Schnitt \(Int(((store.bufferFactor - 1) * 100).rounded())) % zu knapp. Tagwerk plant das automatisch ein.")
                        .font(.footnote).foregroundStyle(TW.muted)
                        .padding(.horizontal, 4)
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(TW.bg)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            ScreenHeader(kicker: TimeFmt.longDate(store.now), title: "Heute")
            if let p = store.phase, p.isActive {
                Button { store.showPhase = true } label: {
                    Pill(text: "Übergang · Tag \(p.dayNumber())", bg: TW.orangeSoft, fg: TW.orangeDark)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
            }
        }
    }

    private var morningBanner: some View {
        Button { store.planning = .morning } label: {
            HStack(spacing: 12) {
                Image(systemName: "sunrise.fill").font(.title2).foregroundStyle(TW.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Morgen-Planung noch offen.").font(.headline).foregroundStyle(TW.ink)
                    Text("Sie kommt bei jedem Öffnen wieder, bis sie fertig ist.").font(.subheadline).foregroundStyle(TW.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(TW.muted)
            }
            .card(TW.orangeSoft)
        }
        .buttonStyle(.plain)
    }

    private func resetBanner(_ at: Date) -> some View {
        let parked = store.parkedTasks.count
        return VStack(alignment: .leading, spacing: 4) {
            Text("Neu gestartet um \(TimeFmt.hm(TimeFmt.minuteOfDay(at))).").font(.headline)
            Text("\(parked) \(parked == 1 ? "Sache liegt" : "Sachen liegen") unter Später. Nichts ist verloren, nichts ist zu spät.")
                .font(.subheadline).foregroundStyle(TW.muted)
        }
        .card(TW.greenSoft)
    }

    @ViewBuilder
    private func nextAnchorCard(_ plan: DayPlanResult) -> some View {
        if let a = plan.nextAnchor {
            let stop = a.travel > 0 ? a.minute - a.travel - store.prepMinutes : a.minute
            let left = max(0, stop - store.nowMinute)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Nächster Anker").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text("jetzt \(TimeFmt.hm(store.nowMinute))").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                }
                Text("\(a.title) · \(TimeFmt.hm(a.minute))").font(.title3.weight(.heavy)).foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(TimeFmt.clock(left)).font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(TW.orange)
                        .monospacedDigit()
                    Text(a.travel > 0 ? "Std bis\nAufbruch" : "Std noch").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                }
                if a.travel > 0 {
                    Pill(text: "\(store.words.stop) \(TimeFmt.hm(stop))", bg: TW.orange, fg: TW.ink)
                }
                HStack(spacing: 6) {
                    if a.travel > 0 {
                        Pill(text: "\(store.prepMinutes) Min Anziehen", bg: .white.opacity(0.15), fg: .white)
                        Pill(text: "\(a.drive) Min Fahrt\(a.live ? " live" : "")", bg: .white.opacity(0.15), fg: .white)
                        if a.early > 0 { Pill(text: "\(a.early) Min früher da", bg: .white.opacity(0.15), fg: .white) }
                    } else {
                        Pill(text: "\(TimeFmt.duration(left)) frei", bg: .white.opacity(0.15), fg: .white)
                    }
                }
                if a.travel > 0 {
                    Button { store.showAufbruch = true } label: {
                        Label("Aufbruch ansehen", systemImage: "figure.walk")
                            .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .card(TW.ink2, padding: 18)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Kein Anker mehr heute").font(.title3.weight(.heavy)).foregroundStyle(.white)
                Text("Freie Zeit bis \(store.settings.dayEndHour):00. Pause zählt auch.").foregroundStyle(.white.opacity(0.8))
            }
            .card(TW.ink2, padding: 18)
        }
    }

    @ViewBuilder
    private func freizeitCard(_ plan: DayPlanResult) -> some View {
        if let f = store.activeFreizeit {
            let a = plan.nextAnchor
            let stop = a.map { $0.travel > 0 ? $0.minute - $0.travel - store.prepMinutes : $0.minute - 5 }
            HStack(spacing: 12) {
                Image(systemName: f.kind.icon).font(.title2).foregroundStyle(TW.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Freizeit: \(f.kind.label)").font(.headline)
                    if let a, let stop {
                        Text("Bis \(TimeFmt.hm(stop)), dann \(store.words.stop.lowercasedFirst) für \(a.title). Tagwerk erinnert dich öfter.")
                            .font(.subheadline).foregroundStyle(TW.muted)
                    } else {
                        Text("Kein fester Termin mehr heute. Genieß es.").font(.subheadline).foregroundStyle(TW.muted)
                    }
                }
                Spacer()
                Button("Beenden") { store.endFreizeit() }.font(.subheadline.weight(.bold))
            }
            .card(TW.orangeSoft)
        } else {
            Menu {
                ForEach(FreeKind.allCases) { k in
                    Button { store.startFreizeit(k) } label: { Label(k.label, systemImage: k.icon) }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").foregroundStyle(TW.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Freizeit starten").font(.headline).foregroundStyle(TW.ink)
                        Text("Zocken, Video, Handy? Dann erinnert dich Tagwerk deutlicher an den nächsten Termin.")
                            .font(.caption).foregroundStyle(TW.muted).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(TW.muted)
                }
                .card()
            }
        }
    }

    private func smallButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.bold)).foregroundStyle(TW.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(TW.card, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func timeline(_ plan: DayPlanResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if plan.rows.isEmpty {
                Text("Noch nichts geplant. Starte die Morgen-Planung oder leere deinen Kopf.")
                    .foregroundStyle(TW.muted).padding(.vertical, 8)
            }
            ForEach(plan.rows) { row in
                TimelineRowView(row: row)
                if row.id != plan.rows.last?.id { Divider().overlay(TW.line) }
            }
        }
        .card()
    }

    private func unplacedCard(_ list: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Passt heute nicht mehr rein").font(.headline)
            ForEach(list) { t in
                HStack {
                    Text(t.title)
                    Spacer()
                    Text("\(t.minutes) Min").foregroundStyle(TW.muted)
                }
                .font(.subheadline)
            }
            Button("Alles unter Später legen") {
                for t in list { store.park(t.id) }
            }
            .font(.subheadline.weight(.bold))
        }
        .card(TW.orangeSoft)
    }

    private var laterCard: some View {
        let parked = store.parkedTasks
        return HStack {
            Image(systemName: "tray.full").foregroundStyle(TW.muted)
            Text("Später").font(.headline)
            Spacer()
            Text("\(parked.count) geparkt").foregroundStyle(TW.muted)
        }
        .card()
        .onTapGesture { store.tab = .plan }
    }
}

struct TimelineRowView: View {
    @Environment(Store.self) private var store
    let row: TimelineRow
    var day: Date? = nil
    @State private var editAnchor: DayAnchor? = nil

    var body: some View {
        switch row.kind {
        case .anchor(let a):
            Button { editAnchor = a } label: {
                line(time: a.minute, dot: a.optional ? TW.bar : TW.ink2) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if a.important { Image(systemName: "star.fill").font(.caption).foregroundStyle(TW.orange) }
                            Text(a.title).font(.body.weight(a.optional ? .semibold : .bold))
                                .foregroundStyle(a.optional ? TW.muted : TW.ink)
                                .multilineTextAlignment(.leading)
                        }
                        if let c = a.calendarName { Text(c).font(.caption).foregroundStyle(TW.muted) }
                        if a.duration >= 60 { Text("bis \(TimeFmt.hm(a.minute + a.duration))").font(.caption).foregroundStyle(TW.muted) }
                    }
                    Spacer()
                    if a.optional {
                        Pill(text: "Optional", bg: TW.line, fg: TW.muted)
                    } else {
                        Pill(text: a.source == .termin ? "Termin" : "Anker", bg: TW.ink2, fg: .white)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(item: $editAnchor) { x in
                AnchorEditSheet(anchor: x, day: day ?? store.today).presentationDetents([.medium, .large])
            }
        case .leave(let a, let away):
            line(time: away, dot: TW.orange) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Aufbruch: \(store.words.stop)").font(.body.weight(.bold)).foregroundStyle(TW.orangeDark)
                    Text("Anziehen \(store.prepMinutes) Min, Fahrt \(a.drive) Min\(a.live ? " (live)" : "")\(a.early > 0 ? ", \(a.early) Min früher da" : "")").font(.caption).foregroundStyle(TW.muted)
                }
                Spacer()
                Button { store.showAufbruch = true } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain).foregroundStyle(TW.muted)
            }
        case .fixed(let t):
            line(time: t.time ?? 0, dot: TW.blue) {
                Text(t.title).font(.body.weight(.semibold))
                Spacer()
                Pill(text: t.kind.label, bg: TW.blueSoft)
            }
        case .window(let w):
            VStack(alignment: .leading, spacing: 8) {
                line(time: w.start, dot: TW.bar) {
                    Text("Freies Fenster · \(TimeFmt.duration(w.length))").font(.subheadline.weight(.bold)).foregroundStyle(TW.muted)
                    Spacer()
                }
                if w.tasks.isEmpty {
                    Text("Frei lassen. Pause zählt auch.").font(.subheadline).foregroundStyle(TW.muted).padding(.leading, 66)
                }
                ForEach(w.tasks) { p in
                    Button { store.start(p.id) } label: {
                        HStack {
                            Text(TimeFmt.hm(p.start)).font(.caption.monospacedDigit()).foregroundStyle(TW.muted).frame(width: 40, alignment: .leading)
                            Text(p.title).font(.subheadline.weight(.semibold)).foregroundStyle(TW.ink)
                            Spacer()
                            Text("\(p.minutes) Min").font(.caption.weight(.bold)).foregroundStyle(TW.ink)
                            Image(systemName: "play.fill").font(.caption).foregroundStyle(TW.orange)
                        }
                        .padding(10)
                        .background(TW.orangeSoft, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 56)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func line<C: View>(time: Int, dot: Color, @ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(TimeFmt.hm(time)).font(.subheadline.monospacedDigit().weight(.bold)).frame(width: 46, alignment: .leading)
            Circle().fill(dot).frame(width: 10, height: 10)
            content()
        }
        .padding(.vertical, 10)
    }
}
