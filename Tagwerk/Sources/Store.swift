import Foundation
import SwiftUI
import Observation

enum AppTab: Hashable {
    case today, tasks, routines, focus, progress
}

struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let xp: Int
    var big: Bool = false
}

@MainActor
@Observable
final class Store {
    static let shared = Store()

    var data = AppData()
    var celebration: Celebration? = nil
    var confettiTrigger: Int = 0
    var pendingTab: AppTab? = nil
    var pendingRoutineID: UUID? = nil
    let focus = FocusController()

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("tagwerk.json")
    }()

    private init() {
        load()
    }

    // MARK: Persistenz

    func load() {
        guard let raw = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(AppData.self, from: raw) {
            data = decoded
        } else {
            // Defekte Datei sichern statt verlieren
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("tagwerk-backup-\(Int(Date().timeIntervalSince1970)).json")
            try? raw.write(to: backup)
        }
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(data) else { return }
        try? raw.write(to: fileURL, options: .atomic)
    }

    // MARK: Aufgaben

    var openTasks: [TaskItem] { data.tasks.filter { !$0.isDone } }

    var todayTasks: [TaskItem] {
        sortTasks(openTasks.filter { isForToday($0) })
    }

    var upcomingTasks: [TaskItem] {
        openTasks
            .filter { !isForToday($0) && $0.due != nil }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    var somedayTasks: [TaskItem] {
        sortTasks(openTasks.filter { !isForToday($0) && $0.due == nil })
    }

    var doneToday: [TaskItem] {
        data.tasks
            .filter { task in
                guard let c = task.completedAt else { return false }
                return Calendar.current.isDateInToday(c)
            }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    func isForToday(_ task: TaskItem) -> Bool {
        if task.isToday { return true }
        if let due = task.due {
            return Calendar.current.isDateInToday(due) || due < Date()
        }
        return false
    }

    func sortTasks(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { a, b in
            if a.priority != b.priority { return a.priority.rawValue < b.priority.rawValue }
            let ad = a.due ?? .distantFuture
            let bd = b.due ?? .distantFuture
            if ad != bd { return ad < bd }
            return a.createdAt < b.createdAt
        }
    }

    /// Die eine Sache, die jetzt dran ist – reduziert Entscheidungslähmung.
    var nextTask: TaskItem? {
        let today = todayTasks
        guard let energy = data.checkIns[Day.key()]?.energy else { return today.first }
        // Bei wenig Energie: zuerst eine passende Muss-Aufgabe, sonst eine leichte.
        if energy <= 2 {
            if let m = today.first(where: { $0.priority == .must }) { return m }
            if let light = today.first(where: { $0.energy == .low }) { return light }
        }
        return today.first
    }

    func task(_ id: UUID) -> TaskItem? { data.tasks.first(where: { $0.id == id }) }

    func add(_ task: TaskItem) {
        data.tasks.append(task)
        save()
        NotificationManager.shared.schedule(task: task, settings: data.settings)
    }

    func update(_ task: TaskItem) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        data.tasks[idx] = task
        save()
        if task.isDone {
            NotificationManager.shared.cancel(taskID: task.id)
        } else {
            NotificationManager.shared.schedule(task: task, settings: data.settings)
        }
    }

    func delete(_ id: UUID) {
        data.tasks.removeAll { $0.id == id }
        NotificationManager.shared.cancel(taskID: id)
        save()
    }

    func complete(_ id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }), !data.tasks[idx].isDone else { return }
        data.tasks[idx].completedAt = Date()
        for i in data.tasks[idx].steps.indices { data.tasks[idx].steps[i].done = true }
        let xp = data.tasks[idx].priority.xp + (data.tasks[idx].steps.count * 2)
        data.stats.tasksDone += 1
        data.stats.completedPerDay[Day.key(), default: 0] += 1
        award(xp: xp, title: Templates.encouragements.randomElement() ?? "Erledigt!", big: data.tasks[idx].priority == .must)
        NotificationManager.shared.cancel(taskID: id)
        save()
    }

    func uncomplete(_ id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }), let done = data.tasks[idx].completedAt else { return }
        data.tasks[idx].completedAt = nil
        let key = Day.key(done)
        if let c = data.stats.completedPerDay[key], c > 0 { data.stats.completedPerDay[key] = c - 1 }
        data.stats.tasksDone = max(0, data.stats.tasksDone - 1)
        data.stats.xp = max(0, data.stats.xp - data.tasks[idx].priority.xp)
        save()
    }

    func toggleStep(taskID: UUID, stepID: UUID) {
        guard let t = data.tasks.firstIndex(where: { $0.id == taskID }),
              let s = data.tasks[t].steps.firstIndex(where: { $0.id == stepID }) else { return }
        data.tasks[t].steps[s].done.toggle()
        if data.tasks[t].steps[s].done {
            data.stats.xp += 3
            Haptics.success()
            if data.tasks[t].steps.allSatisfy(\.done) {
                complete(taskID)
                return
            } else {
                celebration = Celebration(title: "Schritt geschafft! 👣", xp: 3)
            }
        }
        save()
    }

    func postpone(_ id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[idx].isToday = false
        let tomorrow = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400 + 9 * 3600)
        data.tasks[idx].due = tomorrow
        if data.tasks[idx].remindAt != nil { data.tasks[idx].remindAt = tomorrow }
        update(data.tasks[idx])
    }

    func moveToToday(_ id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[idx].isToday = true
        update(data.tasks[idx])
    }

    func addFocusMinutes(_ minutes: Int, to taskID: UUID?) {
        guard minutes > 0 else { return }
        data.stats.focusMinutesPerDay[Day.key(), default: 0] += minutes
        data.stats.focusSessions += 1
        if let taskID, let idx = data.tasks.firstIndex(where: { $0.id == taskID }) {
            data.tasks[idx].actualMinutes += minutes
        }
        award(xp: minutes, title: "Fokuszeit geschafft! 🎯", big: minutes >= 20)
        save()
    }

    // MARK: Routinen

    func addRoutine(_ r: Routine) {
        data.routines.append(r)
        save()
        NotificationManager.shared.schedule(routine: r)
    }

    func updateRoutine(_ r: Routine) {
        guard let idx = data.routines.firstIndex(where: { $0.id == r.id }) else { return }
        data.routines[idx] = r
        save()
        NotificationManager.shared.schedule(routine: r)
    }

    func deleteRoutine(_ id: UUID) {
        data.routines.removeAll { $0.id == id }
        NotificationManager.shared.cancel(routineID: id)
        save()
    }

    func completeRoutine(_ id: UUID) {
        guard let idx = data.routines.firstIndex(where: { $0.id == id }) else { return }
        let key = Day.key()
        guard !data.routines[idx].completions.contains(key) else { return }
        data.routines[idx].completions.append(key)
        if data.routines[idx].completions.count > 400 {
            data.routines[idx].completions.removeFirst(data.routines[idx].completions.count - 400)
        }
        data.stats.routinesDone += 1
        data.stats.completedPerDay[key, default: 0] += 1
        award(xp: 25, title: "\(data.routines[idx].emoji) \(data.routines[idx].name) geschafft!", big: true)
        save()
    }

    var todaysRoutines: [Routine] {
        data.routines
            .filter { $0.isScheduled(on: Date()) }
            .sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    // MARK: Check-in

    var todayCheckIn: CheckIn {
        get { data.checkIns[Day.key()] ?? CheckIn() }
        set {
            let wasEmpty = data.checkIns[Day.key()] == nil
            data.checkIns[Day.key()] = newValue
            if wasEmpty {
                data.stats.xp += 5
            }
            save()
        }
    }

    // MARK: Belohnung

    func award(xp: Int, title: String, big: Bool = false) {
        let levelBefore = level
        data.stats.xp += xp
        Haptics.success()
        if level > levelBefore {
            celebration = Celebration(title: "Level \(level) erreicht! 🏅", xp: xp, big: true)
            confettiTrigger += 1
        } else {
            celebration = Celebration(title: title, xp: xp, big: big)
            if big { confettiTrigger += 1 }
        }
    }

    var level: Int { Store.level(for: data.stats.xp) }

    static func level(for xp: Int) -> Int {
        // Sanft steigende Kurve: Level n braucht 50·n·(n−1)/… XP
        var lvl = 1
        while xpNeeded(for: lvl + 1) <= xp { lvl += 1 }
        return lvl
    }

    static func xpNeeded(for level: Int) -> Int {
        guard level > 1 else { return 0 }
        return 40 * (level - 1) * level / 2 + 60 * (level - 1)
    }

    var levelProgress: Double {
        let cur = Store.xpNeeded(for: level)
        let next = Store.xpNeeded(for: level + 1)
        return Double(data.stats.xp - cur) / Double(max(1, next - cur))
    }

    var xpToNextLevel: Int { Store.xpNeeded(for: level + 1) - data.stats.xp }

    var levelTitle: String {
        switch level {
        case 1: return "Starter:in"
        case 2...3: return "Anpacker:in"
        case 4...6: return "Macher:in"
        case 7...9: return "Fokus-Profi"
        case 10...14: return "Alltags-Held:in"
        default: return "Legende"
        }
    }

    // MARK: Serie (verzeihend)

    /// Tage in Folge mit mindestens einer erledigten Sache. Ein einzelner verpasster Tag
    /// unterbricht die Serie nicht ("Gnadentag") – Scham und Alles-oder-nichts-Denken
    /// sind bei ADHS häufige Motivationskiller.
    var streak: Int {
        let log = data.stats.completedPerDay
        var count = 0
        var missed = 0
        var offset = (log[Day.key()] ?? 0) > 0 ? 0 : 1
        while offset < 400 {
            let k = Day.key(Day.daysAgo(offset))
            if (log[k] ?? 0) > 0 {
                count += 1
                missed = 0
            } else {
                missed += 1
                if missed > 1 { break }
            }
            offset += 1
        }
        return count
    }

    // MARK: Zeiteinschätzung

    /// Verhältnis tatsächliche / geschätzte Zeit für erledigte Aufgaben mit Fokuszeit.
    var estimateFactor: Double? {
        let samples = data.tasks.filter { $0.isDone && $0.actualMinutes > 0 && $0.estimateMinutes > 0 }
        guard samples.count >= 3 else { return nil }
        let ratios = samples.suffix(20).map { Double($0.actualMinutes) / Double($0.estimateMinutes) }
        let avg = ratios.reduce(0, +) / Double(ratios.count)
        return min(max(avg, 0.5), 3.0)
    }

    func realisticMinutes(for estimate: Int) -> Int {
        let f = estimateFactor ?? 1.5 // Ohne Daten: Planungsfehler-Puffer von 50 %
        return Int((Double(estimate) * f / 5).rounded()) * 5
    }

    // MARK: Abzeichen

    struct Badge: Identifiable {
        let id: String
        let emoji: String
        let title: String
        let detail: String
        let unlocked: Bool
    }

    var badges: [Badge] {
        let s = data.stats
        let focusTotal = s.focusMinutesPerDay.values.reduce(0, +)
        let checkInDays = data.checkIns.count
        return [
            Badge(id: "first", emoji: "🌱", title: "Erster Haken", detail: "Erste Aufgabe erledigt", unlocked: s.tasksDone >= 1),
            Badge(id: "ten", emoji: "🔟", title: "Zehner", detail: "10 Aufgaben erledigt", unlocked: s.tasksDone >= 10),
            Badge(id: "fifty", emoji: "🏔️", title: "Gipfelstürmer:in", detail: "50 Aufgaben erledigt", unlocked: s.tasksDone >= 50),
            Badge(id: "hundred", emoji: "💯", title: "Hundert!", detail: "100 Aufgaben erledigt", unlocked: s.tasksDone >= 100),
            Badge(id: "focus1", emoji: "🎯", title: "Fokussiert", detail: "Erste Fokus-Session", unlocked: s.focusSessions >= 1),
            Badge(id: "focus5h", emoji: "⏳", title: "Zeitmeister:in", detail: "5 Stunden Fokuszeit", unlocked: focusTotal >= 300),
            Badge(id: "routine10", emoji: "🔁", title: "Routinier", detail: "10 Routinen abgeschlossen", unlocked: s.routinesDone >= 10),
            Badge(id: "streak3", emoji: "🔥", title: "Am Ball", detail: "3 Tage Serie", unlocked: streak >= 3),
            Badge(id: "streak7", emoji: "🌈", title: "Wochen-Held:in", detail: "7 Tage Serie", unlocked: streak >= 7),
            Badge(id: "checkin7", emoji: "🪞", title: "Selbstkenner:in", detail: "7 Check-ins gemacht", unlocked: checkInDays >= 7),
            Badge(id: "level5", emoji: "🏅", title: "Level 5", detail: "Level 5 erreicht", unlocked: level >= 5),
            Badge(id: "level10", emoji: "👑", title: "Level 10", detail: "Level 10 erreicht", unlocked: level >= 10)
        ]
    }

    // MARK: Benachrichtigungen neu planen

    func rescheduleAll() {
        let nm = NotificationManager.shared
        nm.removeAll()
        for t in openTasks { nm.schedule(task: t, settings: data.settings) }
        for r in data.routines { nm.schedule(routine: r) }
        nm.scheduleDaily(settings: data.settings)
    }

    func resetAll() {
        NotificationManager.shared.removeAll()
        data = AppData()
        save()
    }
}
