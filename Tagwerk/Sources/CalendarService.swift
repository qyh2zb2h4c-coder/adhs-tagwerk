import EventKit
import SwiftUI

/// Ein Kalendereintrag, wie Tagwerk ihn sieht (mit Uhrzeit aus dem Betreff).
struct CalItem: Identifiable, Hashable {
    enum Found { case event, subject, none }
    var id: String
    var calendarID: String
    var calendarName: String
    var color: Color
    var rawTitle: String
    var title: String
    var minute: Int?
    var duration: Int
    var found: Found
    var isSubscribed: Bool
}

@MainActor
final class CalendarService {
    static let shared = CalendarService()
    let store = EKEventStore()

    var isAuthorized: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, *) {
            return s == .fullAccess
        }
        return s == .authorized
    }

    var isDenied: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        return s == .denied || s == .restricted
    }

    func requestAccess() async -> Bool {
        do {
            return try await store.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    func calendars() -> [EKCalendar] {
        guard isAuthorized else { return [] }
        return store.calendars(for: .event).sorted { $0.title < $1.title }
    }

    /// Einträge eines Tages, Uhrzeit bevorzugt aus dem Betreff.
    func items(on day: Date, excluded: [String]) -> [CalItem] {
        guard isAuthorized else { return [] }
        let cal = Calendar.german
        let start = cal.startOfDay(for: day)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
        let cals = store.calendars(for: .event).filter { !excluded.contains($0.calendarIdentifier) }
        guard !cals.isEmpty else { return [] }
        let pred = store.predicateForEvents(withStart: start, end: end, calendars: cals)
        let events = store.events(matching: pred)
        var out: [CalItem] = []
        for ev in events {
            let raw = ev.title ?? "Ohne Titel"
            let subjectMinute = TitleTime.minute(in: raw)
            var minute: Int? = nil
            var found: CalItem.Found = .none
            if let subjectMinute {
                minute = subjectMinute
                found = .subject
            } else if !ev.isAllDay, let s = ev.startDate, s >= start {
                minute = TimeFmt.minuteOfDay(s)
                found = .event
            }
            var duration = 60
            if !ev.isAllDay, let s = ev.startDate, let e = ev.endDate {
                duration = max(15, min(240, Int(e.timeIntervalSince(s) / 60)))
            }
            let key = (ev.eventIdentifier ?? raw) + "|" + TimeFmt.dayKey(start)
            let color = ev.calendar.map { Color(cgColor: $0.cgColor) } ?? TW.violet
            out.append(CalItem(id: key,
                               calendarID: ev.calendar?.calendarIdentifier ?? "",
                               calendarName: ev.calendar?.title ?? "Kalender",
                               color: color,
                               rawTitle: raw,
                               title: found == .subject ? TitleTime.cleaned(raw) : raw,
                               minute: minute,
                               duration: duration,
                               found: found,
                               isSubscribed: ev.calendar?.type == .subscription))
        }
        return out.sorted { ($0.minute ?? 2000) < ($1.minute ?? 2000) }
    }
}
