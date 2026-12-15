import Foundation
import UserNotifications

/// Lokale Erinnerungen. Für ADHS wichtig: Eine einzelne Erinnerung wird leicht
/// weggewischt und vergessen. Darum gibt es optionale Nachfass-Erinnerungen
/// ("Nerv mich nochmal"), bis die Aufgabe erledigt ist, und Aktionen direkt in der Mitteilung.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    static let taskCategory = "TASK"
    static let routineCategory = "ROUTINE"
    static let doneAction = "DONE"
    static let snoozeAction = "SNOOZE"
    static let startAction = "START"

    func configure() {
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: "✅ Erledigt", options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "⏰ In 10 Min nochmal", options: [])
        let start = UNNotificationAction(identifier: Self.startAction, title: "▶️ Jetzt starten", options: [.foreground])
        let taskCat = UNNotificationCategory(identifier: Self.taskCategory, actions: [done, start, snooze], intentIdentifiers: [], options: [])
        let routineCat = UNNotificationCategory(identifier: Self.routineCategory, actions: [start, snooze], intentIdentifiers: [], options: [])
        center.setNotificationCategories([taskCat, routineCat])
    }

    func requestPermission(completion: (@MainActor (Bool) -> Void)? = nil) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            Task { @MainActor in completion?(granted) }
        }
    }

    // MARK: Aufgaben

    private func taskIDs(_ id: UUID) -> [String] {
        (0...10).map { "task-\(id.uuidString)-\($0)" }
    }

    func cancel(taskID: UUID) {
        let ids = taskIDs(taskID) + ["snooze-\(taskID.uuidString)"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func schedule(task: TaskItem, settings: AppSettings) {
        cancel(taskID: task.id)
        guard !task.isDone, let remind = task.remindAt, remind > Date() else { return }

        let nags = task.nag ? max(0, min(settings.nagCount, 10)) : 0
        for n in 0...nags {
            let date = remind.addingTimeInterval(TimeInterval(n * settings.nagIntervalMinutes * 60))
            let content = UNMutableNotificationContent()
            content.title = n == 0 ? "\(task.displayEmoji) \(task.title)" : "Kleine Erinnerung: \(task.title)"
            if n == 0 {
                if let step = task.nextStep {
                    content.body = "Erster Mini-Schritt: \(step.title)"
                } else if !task.ifThen.isEmpty {
                    content.body = task.ifThen
                } else {
                    content.body = "Jetzt ist ein guter Moment. Nur anfangen – 5 Minuten reichen."
                }
            } else {
                content.body = ["Noch offen. Wie wär's mit 5 Minuten?",
                                "Ich bin's nochmal 👋 Willst du kurz starten?",
                                "Kein Stress – verschieben ist auch okay. Aber nicht vergessen!"][n % 3]
            }
            content.sound = .default
            content.categoryIdentifier = Self.taskCategory
            content.userInfo = ["taskID": task.id.uuidString]
            if #available(iOS 15.0, *) {
                content.interruptionLevel = task.priority == .must ? .timeSensitive : .active
            }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "task-\(task.id.uuidString)-\(n)", content: content, trigger: trigger))
        }
    }

    func snooze(taskID: String, title: String, body: String, category: String, minutes: Int = 10) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["taskID": taskID]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
        center.add(UNNotificationRequest(identifier: "snooze-\(taskID)", content: content, trigger: trigger))
    }

    // MARK: Routinen

    func cancel(routineID: UUID) {
        let ids = (1...7).map { "routine-\(routineID.uuidString)-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func schedule(routine: Routine) {
        cancel(routineID: routine.id)
        guard routine.reminderOn else { return }
        for wd in routine.weekdays {
            var comps = DateComponents()
            comps.weekday = wd
            comps.hour = routine.hour
            comps.minute = routine.minute
            let content = UNMutableNotificationContent()
            content.title = "\(routine.emoji) \(routine.name)"
            if let first = routine.steps.first {
                content.body = "Zeit für deine Routine. Los geht's mit: \(first.emoji) \(first.title)"
            } else {
                content.body = "Zeit für deine Routine."
            }
            content.sound = .default
            content.categoryIdentifier = Self.routineCategory
            content.userInfo = ["routineID": routine.id.uuidString]
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: "routine-\(routine.id.uuidString)-\(wd)", content: content, trigger: trigger))
        }
    }

    // MARK: Tägliche Impulse

    func scheduleDaily(settings: AppSettings) {
        center.removePendingNotificationRequests(withIdentifiers: ["meds", "plan", "evening"])
        if settings.medsReminderOn {
            add(id: "meds", title: "💊 Medikament", body: "Zeit für deine verordnete Medikation. Danach in der App abhaken.", hour: settings.medsHour, minute: settings.medsMinute)
        }
        if settings.dailyPlanReminderOn {
            add(id: "plan", title: "☀️ Guten Morgen!", body: "Wähle deine 1–3 wichtigsten Dinge für heute. Mehr braucht es nicht.", hour: settings.dailyPlanHour, minute: settings.dailyPlanMinute)
        }
        if settings.eveningReviewOn {
            add(id: "evening", title: "🌙 Tagesrückblick", body: "Schau, was du heute geschafft hast – und leg morgen schon bereit.", hour: settings.eveningHour, minute: settings.eveningMinute)
        }
    }

    private func add(id: String, title: String, body: String, hour: Int, minute: Int) {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // MARK: Fokus

    func scheduleFocusEnd(in seconds: Int, isBreak: Bool) {
        cancelFocusEnd()
        guard seconds > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = isBreak ? "⏰ Pause vorbei" : "🎉 Fokuszeit geschafft!"
        content.body = isBreak ? "Zurück an die Aufgabe – du schaffst das." : "Super! Gönn dir jetzt eine kurze Bewegungspause."
        content.sound = .default
        if #available(iOS 15.0, *) { content.interruptionLevel = .timeSensitive }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        center.add(UNNotificationRequest(identifier: "focus-end", content: content, trigger: trigger))
    }

    func cancelFocusEnd() {
        center.removePendingNotificationRequests(withIdentifiers: ["focus-end"])
    }

    func removeAll() {
        center.removeAllPendingNotificationRequests()
    }

    // MARK: Delegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let taskIDString = info["taskID"] as? String
        let routineIDString = info["routineID"] as? String

        Task { @MainActor in
            let store = Store.shared
            switch action {
            case Self.doneAction:
                if let s = taskIDString, let id = UUID(uuidString: s) {
                    store.complete(id)
                }
            case Self.snoozeAction:
                let key = taskIDString ?? routineIDString ?? UUID().uuidString
                self.snooze(taskID: key, title: content.title, body: "Nochmal zur Erinnerung 👋 " + content.body, category: content.categoryIdentifier)
            case Self.startAction:
                if let s = taskIDString, let id = UUID(uuidString: s) {
                    store.focus.start(minutes: 5, taskID: id)
                    store.pendingTab = .focus
                } else if let s = routineIDString, let id = UUID(uuidString: s) {
                    store.pendingRoutineID = id
                }
            default:
                if let s = routineIDString, let id = UUID(uuidString: s) {
                    store.pendingRoutineID = id
                } else if taskIDString != nil {
                    store.pendingTab = .today
                }
            }
            completionHandler()
        }
    }
}
