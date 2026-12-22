import Foundation

struct TaskItem: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var notes: String
    var due: String
    var priority: Int
    var done: Bool
    var source: String
    var deleted: Bool
}

struct EventItem: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var start: String
    var end: String
    var location: String
    var notes: String
    var deleted: Bool
}

struct MeetingItem: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var startedAt: String
    var endedAt: String
    var summary: String
    var decisions: [String]
    var deleted: Bool
    enum CodingKeys: String, CodingKey {
        case id, title, summary, decisions, deleted
        case startedAt = "started_at", endedAt = "ended_at"
    }
}

struct SyncResponse: Codable {
    let rev: Int
    let tasks: [TaskItem]
    let events: [EventItem]
    let meetings: [MeetingItem]
}

struct ScreenDoc: Codable {
    struct Ev: Codable { let id: String; let title: String; let start: String }
    struct Tk: Codable { let id: String; let title: String; let due: String; let priority: Int }
    struct Pin: Codable { let id: String; let text: String }
    let rev: Int
    let date: String
    let time: String
    let events: [Ev]
    let tasks: [Tk]
    let tasksOpen: Int
    let pin: Pin?
    enum CodingKeys: String, CodingKey {
        case rev, date, time, events, tasks, pin
        case tasksOpen = "tasks_open"
    }

    /// Line format the EE04 (T10_relay) draws. Same as tools/screen_push.py.
    var displayText: String {
        var lines = ["D \(date)"]
        if let pin { lines.append("P \(pin.text)") }
        for e in events {
            let t = e.start.count > 10 ? String(e.start.dropFirst(11).prefix(5)) : String(e.start.dropFirst(5))
            lines.append("E \(t)  \(e.title)")
        }
        for t in tasks { lines.append("T \(t.priority == 2 ? "! " : "")\(t.title)") }
        if tasksOpen > tasks.count { lines.append("T ... and \(tasksOpen - tasks.count) more") }
        return lines.joined(separator: "\n")
    }
}

struct IngestResult: Codable {
    let reply: String
}
