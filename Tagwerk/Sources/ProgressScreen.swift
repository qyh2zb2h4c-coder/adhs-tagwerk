import SwiftUI
import Charts

struct ProgressScreen: View {
    @Environment(Store.self) private var store

    private struct DayStat: Identifiable {
        let id: String
        let label: String
        let done: Int
        let focus: Int
    }

    private var week: [DayStat] {
        (0..<7).reversed().map { i in
            let d = Day.daysAgo(i)
            let k = Day.key(d)
            return DayStat(id: k,
                           label: d.formatted(.dateTime.weekday(.abbreviated)),
                           done: store.data.stats.completedPerDay[k] ?? 0,
                           focus: store.data.stats.focusMinutesPerDay[k] ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        levelCard
                        statsRow
                        weekChart
                        estimateCard
                        badgesGrid
                        linksCard
                    }
                    .padding()
                }
            }
            .navigationTitle(store.data.settings.name.isEmpty ? "Dein Fortschritt" : store.data.settings.name)
        }
    }

    private var levelCard: some View {
        HStack(spacing: 18) {
            ZStack {
                ProgressRing(progress: store.levelProgress, color: .white, lineWidth: 9)
                VStack(spacing: 0) {
                    Text("\(store.level)").font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text("Level").font(.caption2.weight(.bold)).opacity(0.85)
                }
                .foregroundStyle(.white)
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text(store.levelTitle).font(.title2.bold()).foregroundStyle(.white)
                Text("\(store.data.stats.xp) XP gesamt").font(.subheadline).foregroundStyle(.white.opacity(0.9))
                Text("Noch \(store.xpToNextLevel) XP bis Level \(store.level + 1)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.white.opacity(0.2), in: Capsule())
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Theme.violet.opacity(0.35), radius: 16, y: 8)
    }

    private var statsRow: some View {
        let focusTotal = store.data.stats.focusMinutesPerDay.values.reduce(0, +)
        return HStack(spacing: 12) {
            StatTile(value: "\(store.streak)", label: "Tage Serie", emoji: "🔥", tint: Theme.coral)
            StatTile(value: "\(store.data.stats.tasksDone)", label: "Erledigt", emoji: "✅", tint: Theme.mint)
            StatTile(value: focusTotal >= 60 ? "\(focusTotal / 60)h \(focusTotal % 60)m" : "\(focusTotal)m",
                     label: "Fokus", emoji: "🎯", tint: Theme.sky)
        }
    }

    private var weekChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Deine Woche").font(.headline)
            Chart(week) { d in
                BarMark(x: .value("Tag", d.label), y: .value("Erledigt", d.done))
                    .foregroundStyle(Theme.heroGradient)
                    .cornerRadius(6)
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .frame(height: 160)
            Text("Die Serie verzeiht einen verpassten Tag. Ein schlechter Tag macht nichts kaputt. 💙")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    @ViewBuilder
    private var estimateCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Zeitgefühl", systemImage: "hourglass")
                .font(.headline)
            if let f = store.estimateFactor {
                Text(String(format: "Du brauchst im Schnitt %.1f× so lange wie geschätzt.", f))
                    .font(.subheadline.weight(.semibold))
                Text(f > 1.2
                     ? "Ganz normal! Die App schlägt dir beim Planen automatisch realistischere Zeiten vor."
                     : "Deine Schätzungen sind ziemlich gut. Stark!")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Arbeite an Aufgaben mit dem Fokus-Timer. Nach ein paar erledigten Aufgaben zeige ich dir, wie gut deine Zeitschätzungen sind.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var badgesGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Abzeichen").font(.headline)
                Spacer()
                Text("\(store.badges.filter(\.unlocked).count)/\(store.badges.count)")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(store.badges) { b in
                    VStack(spacing: 4) {
                        Text(b.emoji)
                            .font(.system(size: 32))
                            .grayscale(b.unlocked ? 0 : 1)
                            .opacity(b.unlocked ? 1 : 0.35)
                        Text(b.title).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(b.detail).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .padding(6)
                    .background(b.unlocked ? Theme.amber.opacity(0.14) : Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .card()
    }

    private var linksCard: some View {
        VStack(spacing: 0) {
            NavigationLink { SettingsView() } label: {
                LinkRow(symbol: "gearshape.fill", title: "Einstellungen", tint: Theme.indigo)
            }
            Divider().padding(.leading, 52)
            NavigationLink { ScienceView() } label: {
                LinkRow(symbol: "brain.head.profile", title: "Die Wissenschaft hinter Tagwerk", tint: Theme.pink)
            }
            Divider().padding(.leading, 52)
            NavigationLink { HelpView() } label: {
                LinkRow(symbol: "heart.text.square.fill", title: "Hilfe & Anlaufstellen", tint: Theme.coral)
            }
        }
        .buttonStyle(.plain)
        .card(padding: 6)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    let emoji: String
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(emoji).font(.title2)
            Text(value).font(.title3.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct LinkRow: View {
    let symbol: String
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(title).font(.body.weight(.medium))
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(12)
        .contentShape(Rectangle())
    }
}
