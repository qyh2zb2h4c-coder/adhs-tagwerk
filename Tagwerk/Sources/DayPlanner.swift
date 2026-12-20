import Foundation

/// Verteilt Aufgaben in die freien Fenster zwischen festen Ankern.
/// Kurze Sachen in kleine Lücken, Großes in lange, mit Puffer und Wegen.
struct PlannedTask: Identifiable, Hashable {
    var id: UUID
    var title: String
    var start: Int
    var minutes: Int
}

struct FreeWindow: Identifiable, Hashable {
    var id: Int { start }
    var start: Int
    var end: Int
    var tasks: [PlannedTask] = []
    var length: Int { end - start }
    var used: Int { tasks.reduce(0) { $0 + $1.minutes } }
    var rest: Int { length - used }
}

enum TimelineKind: Hashable {
    case anchor(DayAnchor)
    case leave(DayAnchor, controllerAway: Int)
    case fixed(TaskItem)
    case window(FreeWindow)
}

struct TimelineRow: Identifiable, Hashable {
    var id: String
    var minute: Int
    var kind: TimelineKind
}

struct DayPlanResult {
    var rows: [TimelineRow] = []
    var windows: [FreeWindow] = []
    var unplaced: [TaskItem] = []
    var nextAnchor: DayAnchor? = nil
}

enum DayPlanner {
    static func plan(anchors: [DayAnchor],
                     fixed: [TaskItem],
                     flexible: [TaskItem],
                     buffer: Double,
                     prep: Int,
                     from start: Int,
                     to end: Int,
                     now: Int?) -> DayPlanResult {
        // Belegte Zeiten
        var busy: [(Int, Int)] = []
        for a in anchors where !a.optional {
            let before = a.travel > 0 ? a.travel + prep : 0
            let after = a.duration + (a.travel > 0 ? a.travel : 0)
            busy.append((a.minute - before, a.minute + after))
        }
        for t in fixed {
            if let m = t.time { busy.append((m, m + max(t.minutes, 15))) }
        }
        busy.sort { $0.0 < $1.0 }
        var merged: [(Int, Int)] = []
        for b in busy {
            if let last = merged.last, b.0 <= last.1 {
                merged[merged.count - 1].1 = max(last.1, b.1)
            } else {
                merged.append(b)
            }
        }
        // Freie Fenster
        var windows: [FreeWindow] = []
        var cursor = start
        for b in merged {
            if b.0 - cursor >= 10 && b.0 > start { windows.append(FreeWindow(start: max(cursor, start), end: min(b.0, end))) }
            cursor = max(cursor, b.1)
            if cursor >= end { break }
        }
        if end - cursor >= 10 { windows.append(FreeWindow(start: max(cursor, start), end: end)) }
        windows = windows.filter { $0.length >= 10 }

        // Aufgaben verteilen: Wichtiges zuerst, dann Großes vor Kleinem, jeweils ins kleinste passende Fenster
        let order = flexible.sorted { a, b in
            if a.isPick != b.isPick { return a.isPick }
            return a.minutes > b.minutes
        }
        var unplaced: [TaskItem] = []
        var placements: [Int: [TaskItem]] = [:]
        var rest = windows.map { $0.length }
        for t in order {
            let need = Int((Double(max(t.minutes, 5)) * buffer).rounded(.up))
            var best: Int? = nil
            for (i, r) in rest.enumerated() where r >= need {
                if best == nil || r < rest[best!] { best = i }
            }
            if let i = best {
                rest[i] -= need
                placements[i, default: []].append(t)
            } else {
                unplaced.append(t)
            }
        }
        for i in windows.indices {
            var c = windows[i].start
            let list = (placements[i] ?? []).sorted { a, b in
                if a.isPick != b.isPick { return a.isPick }
                return a.minutes < b.minutes
            }
            for t in list {
                let need = Int((Double(max(t.minutes, 5)) * buffer).rounded(.up))
                windows[i].tasks.append(PlannedTask(id: t.id, title: t.title, start: c, minutes: need))
                c += need
            }
        }

        // Zeitstrahl
        var rows: [TimelineRow] = []
        for a in anchors {
            if a.travel > 0 && !a.optional {
                let away = a.minute - a.travel - prep
                rows.append(TimelineRow(id: "leave-\(a.id)", minute: away, kind: .leave(a, controllerAway: away)))
            }
            rows.append(TimelineRow(id: "a-\(a.id)", minute: a.minute, kind: .anchor(a)))
        }
        for t in fixed {
            rows.append(TimelineRow(id: "f-\(t.id)", minute: t.time ?? 0, kind: .fixed(t)))
        }
        for w in windows {
            rows.append(TimelineRow(id: "w-\(w.start)", minute: w.start, kind: .window(w)))
        }
        rows.sort { $0.minute < $1.minute }

        let next = anchors.filter { a in
            if a.optional { return false }
            guard let now else { return true }
            return a.minute > now
        }.min { $0.minute < $1.minute }

        return DayPlanResult(rows: rows, windows: windows, unplaced: unplaced, nextAnchor: next)
    }
}
