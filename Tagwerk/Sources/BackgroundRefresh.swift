import Foundation
import BackgroundTasks

/// Rechnet die Fahrzeit im Hintergrund neu, kurz vor dem Aufbruch.
/// iOS entscheidet selbst, ob und wann das läuft.
enum BackgroundRefresh {
    static let id = "de.tagwerk.adhs.travel"

    static func schedule(at date: Date?) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
        guard let date else { return }
        let req = BGAppRefreshTaskRequest(identifier: id)
        req.earliestBeginDate = date
        try? BGTaskScheduler.shared.submit(req)
    }
}
