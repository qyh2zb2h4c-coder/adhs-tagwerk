import Foundation
import SwiftUI

// MARK: - Priorität

enum Priority: Int, Codable, CaseIterable, Identifiable, Hashable {
    case must = 0, should = 1, could = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .must: return "Muss heute"
        case .should: return "Sollte"
        case .could: return "Kann"
        }
    }

    var short: String {
        switch self {
        case .must: return "Muss"
        case .should: return "Sollte"
        case .could: return "Kann"
        }
    }

    var color: Color {
        switch self {
        case .must: return Theme.coral
        case .should: return Theme.amber
        case .could: return Theme.sky
        }
    }

    var symbol: String {
        switch self {
        case .must: return "flame.fill"
        case .should: return "star.fill"
        case .could: return "leaf.fill"
        }
    }

    var xp: Int {
        switch self {
        case .must: return 20
        case .should: return 15
        case .could: return 10
        }
    }
}

// MARK: - Energie

enum Energy: Int, Codable, CaseIterable, Identifiable, Hashable {
    case low = 1, medium = 2, high = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .low: return "Wenig"
        case .medium: return "Mittel"
        case .high: return "Viel"
        }
    }

    var symbol: String {
        switch self {
        case .low: return "battery.25"
        case .medium: return "battery.50"
        case .high: return "battery.100"
        }
    }
}

// MARK: - Aufgaben

struct MicroStep: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var done: Bool = false
}

struct TaskItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var notes: String = ""
    var emoji: String = ""
    var priority: Priority = .should
    var energy: Energy = .medium
    var estimateMinutes: Int = 15
    var isToday: Bool = true
    var due: Date? = nil
    var remindAt: Date? = nil
    var nag: Bool = true
    var steps: [MicroStep] = []
    var ifThen: String = ""
    var createdAt: Date = Date()
    var completedAt: Date? = nil
    var actualMinutes: Int = 0

    var isDone: Bool { completedAt != nil }

    var nextStep: MicroStep? { steps.first(where: { !$0.done }) }

    var stepProgress: Double {
        guard !steps.isEmpty else { return isDone ? 1 : 0 }
        return Double(steps.filter(\.done).count) / Double(steps.count)
    }

    var displayEmoji: String { emoji.isEmpty ? "✨" : emoji }
}

// MARK: - Routinen

struct RoutineStep: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var emoji: String = "•"
    var minutes: Int = 2
}

struct Routine: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var emoji: String = "☀️"
    var hour: Int = 7
    var minute: Int = 30
    /// Calendar-Wochentage: 1 = Sonntag … 7 = Samstag
    var weekdays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
    var steps: [RoutineStep] = []
    var reminderOn: Bool = true
    var colorIndex: Int = 0
    var completions: [String] = []

    var totalMinutes: Int { steps.reduce(0) { $0 + $1.minutes } }

    var timeString: String { String(format: "%02d:%02d", hour, minute) }

    var color: Color { Theme.routineColors[colorIndex % Theme.routineColors.count] }

    func isDone(on key: String) -> Bool { completions.contains(key) }

    func isScheduled(on date: Date) -> Bool {
        weekdays.contains(Calendar.current.component(.weekday, from: date))
    }
}

// MARK: - Check-in

struct CheckIn: Codable, Hashable {
    var energy: Int? = nil   // 1…5
    var mood: Int? = nil     // 1…5
    var sleepHours: Int? = nil
    var meds: Bool = false
    var water: Int = 0       // Gläser
    var ate: Bool = false
    var moved: Bool = false
}

// MARK: - Einstellungen

struct AppSettings: Codable, Hashable {
    var name: String = ""
    var onboarded: Bool = false
    var nagIntervalMinutes: Int = 10
    var nagCount: Int = 3
    var hapticsOn: Bool = true
    var focusDefaultMinutes: Int = 25
    var breakMinutes: Int = 5
    var medsReminderOn: Bool = false
    var medsHour: Int = 8
    var medsMinute: Int = 0
    var waterGoal: Int = 6
    var dailyPlanReminderOn: Bool = true
    var dailyPlanHour: Int = 8
    var dailyPlanMinute: Int = 30
    var eveningReviewOn: Bool = true
    var eveningHour: Int = 20
    var eveningMinute: Int = 30
}

// MARK: - Statistik

struct Stats: Codable, Hashable {
    var xp: Int = 0
    var completedPerDay: [String: Int] = [:]
    var focusMinutesPerDay: [String: Int] = [:]
    var routinesDone: Int = 0
    var focusSessions: Int = 0
    var tasksDone: Int = 0
}

// MARK: - Gesamter Speicherstand

struct AppData: Codable {
    var tasks: [TaskItem] = []
    var routines: [Routine] = []
    var checkIns: [String: CheckIn] = [:]
    var settings = AppSettings()
    var stats = Stats()
}

// MARK: - Datums-Helfer

enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date = Date()) -> String { formatter.string(from: date) }

    static func date(from key: String) -> Date? { formatter.date(from: key) }

    static func daysAgo(_ n: Int, from date: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .day, value: -n, to: date) ?? date
    }
}

// MARK: - Vorlagen

enum Templates {
    static var morning: Routine {
        Routine(name: "Morgenroutine", emoji: "🌅", hour: 7, minute: 0, steps: [
            RoutineStep(title: "Glas Wasser trinken", emoji: "💧", minutes: 1),
            RoutineStep(title: "Medikament nehmen (falls verordnet)", emoji: "💊", minutes: 1),
            RoutineStep(title: "Zähne putzen", emoji: "🪥", minutes: 3),
            RoutineStep(title: "Anziehen", emoji: "👕", minutes: 5),
            RoutineStep(title: "Frühstück mit Eiweiß", emoji: "🥚", minutes: 10),
            RoutineStep(title: "Tagesplan: 3 wichtigste Dinge wählen", emoji: "📝", minutes: 3)
        ], colorIndex: 0)
    }

    static var evening: Routine {
        Routine(name: "Abendroutine", emoji: "🌙", hour: 21, minute: 30, steps: [
            RoutineStep(title: "Tasche & Schlüssel für morgen bereitlegen", emoji: "🎒", minutes: 3),
            RoutineStep(title: "Kleidung für morgen rauslegen", emoji: "👖", minutes: 2),
            RoutineStep(title: "Handy weg, Bildschirm aus", emoji: "📵", minutes: 1),
            RoutineStep(title: "Zähne putzen", emoji: "🪥", minutes: 3),
            RoutineStep(title: "3 Dinge notieren, die heute gut liefen", emoji: "🌟", minutes: 3)
        ], colorIndex: 1)
    }

    static var leaveHouse: Routine {
        Routine(name: "Aus dem Haus gehen", emoji: "🚪", hour: 8, minute: 0, weekdays: [2, 3, 4, 5, 6], steps: [
            RoutineStep(title: "Handy, Schlüssel, Geldbeutel", emoji: "🔑", minutes: 1),
            RoutineStep(title: "Herd & Fenster checken", emoji: "🔥", minutes: 1),
            RoutineStep(title: "Wasserflasche & Snack", emoji: "🍎", minutes: 1),
            RoutineStep(title: "Jacke & Schuhe", emoji: "🧥", minutes: 2)
        ], reminderOn: false, colorIndex: 2)
    }

    static var all: [Routine] { [morning, evening, leaveHouse] }

    static let breakIdeas: [(String, String)] = [
        ("🚶", "Geh einmal durch die Wohnung oder ums Haus."),
        ("🤸", "10 Hampelmänner – Bewegung hilft dem Dopamin-System."),
        ("💧", "Trink ein großes Glas Wasser."),
        ("🌬️", "Atme 4 Sekunden ein, halte 4, atme 6 aus. 5 Mal."),
        ("🪟", "Schau 1 Minute aus dem Fenster in die Ferne."),
        ("🧘", "Streck dich: Arme hoch, Schultern kreisen."),
        ("🍎", "Iss einen kleinen Snack mit Eiweiß."),
        ("🎵", "Hör ein Lied, das dir gute Laune macht – nur eins!")
    ]

    static let encouragements: [String] = [
        "Stark gemacht! 💪",
        "Boom! Erledigt. 🎉",
        "Dein Gehirn sagt danke. 🧠✨",
        "Ein Schritt nach dem anderen – genau so! 👣",
        "Das zählt. Jeder Haken zählt. ✅",
        "Du bist drangeblieben. Respekt! 🌟",
        "Weiter so – du hast Schwung! 🚀",
        "Kleiner Sieg, große Wirkung. 🏆",
        "Erledigt ist besser als perfekt. 💚",
        "Yes! Das war wieder eins weniger. 🙌"
    ]

    static let gentleNudges: [String] = [
        "Nicht geschafft ist okay. Morgen ist ein neuer Versuch. 💙",
        "Du bist nicht faul – dein Gehirn braucht nur andere Startknöpfe.",
        "Fang mit dem kleinsten Schritt an. Wirklich klein.",
        "Pausen sind Teil des Plans, kein Versagen.",
        "Fortschritt > Perfektion."
    ]
}
