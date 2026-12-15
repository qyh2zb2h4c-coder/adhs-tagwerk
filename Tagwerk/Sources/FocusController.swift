import Foundation
import Observation

@MainActor
@Observable
final class FocusController {
    enum Phase: Equatable { case idle, focus, breakTime }

    var phase: Phase = .idle
    var totalSeconds: Int = 25 * 60
    var endDate: Date? = nil
    var pausedRemaining: Int? = nil
    var taskID: UUID? = nil
    var justFinished: Bool = false
    var finishedMinutes: Int = 0
    var now: Date = Date()

    var isRunning: Bool { phase != .idle && pausedRemaining == nil }
    var isPaused: Bool { pausedRemaining != nil }
    var isActive: Bool { phase != .idle }

    var remaining: Int {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return totalSeconds }
        return max(0, Int(endDate.timeIntervalSince(now).rounded(.up)))
    }

    /// Anteil der verbleibenden Zeit (1 = voll, 0 = vorbei)
    var fraction: Double {
        guard totalSeconds > 0 else { return 0 }
        return Double(remaining) / Double(totalSeconds)
    }

    var remainingString: String {
        let r = remaining
        return String(format: "%02d:%02d", r / 60, r % 60)
    }

    func start(minutes: Int, taskID: UUID?) {
        self.taskID = taskID
        totalSeconds = max(1, minutes) * 60
        now = Date()
        endDate = now.addingTimeInterval(TimeInterval(totalSeconds))
        pausedRemaining = nil
        phase = .focus
        justFinished = false
        NotificationManager.shared.scheduleFocusEnd(in: totalSeconds, isBreak: false)
    }

    func startBreak(minutes: Int) {
        taskID = nil
        totalSeconds = max(1, minutes) * 60
        now = Date()
        endDate = now.addingTimeInterval(TimeInterval(totalSeconds))
        pausedRemaining = nil
        phase = .breakTime
        justFinished = false
        NotificationManager.shared.scheduleFocusEnd(in: totalSeconds, isBreak: true)
    }

    func pause() {
        guard isRunning else { return }
        pausedRemaining = remaining
        endDate = nil
        NotificationManager.shared.cancelFocusEnd()
    }

    func resume() {
        guard let p = pausedRemaining else { return }
        now = Date()
        endDate = now.addingTimeInterval(TimeInterval(p))
        pausedRemaining = nil
        NotificationManager.shared.scheduleFocusEnd(in: p, isBreak: phase == .breakTime)
    }

    func addMinutes(_ m: Int) {
        totalSeconds += m * 60
        if let p = pausedRemaining {
            pausedRemaining = p + m * 60
        } else if let e = endDate {
            endDate = e.addingTimeInterval(TimeInterval(m * 60))
            NotificationManager.shared.scheduleFocusEnd(in: remaining, isBreak: phase == .breakTime)
        }
    }

    /// Vorzeitig beenden – die bereits fokussierte Zeit zählt trotzdem.
    func stop(store: Store) {
        let elapsedMinutes = (totalSeconds - remaining) / 60
        if phase == .focus && elapsedMinutes > 0 {
            store.addFocusMinutes(elapsedMinutes, to: taskID)
        }
        reset()
    }

    func reset() {
        phase = .idle
        endDate = nil
        pausedRemaining = nil
        justFinished = false
        NotificationManager.shared.cancelFocusEnd()
    }

    func tick(store: Store) {
        now = Date()
        guard isRunning, remaining <= 0 else { return }
        if phase == .focus {
            let minutes = totalSeconds / 60
            store.addFocusMinutes(minutes, to: taskID)
            finishedMinutes = minutes
            phase = .idle
            endDate = nil
            justFinished = true
        } else {
            phase = .idle
            endDate = nil
            store.celebration = Celebration(title: "Pause vorbei – weiter geht's! 💪", xp: 0)
        }
    }
}
