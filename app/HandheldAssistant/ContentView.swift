import SwiftUI

// Layout follows the mockup: Today, Meetings, Device.

extension Color {
    static let ink  = Color(red: 0x1F / 255, green: 0x3A / 255, blue: 0x5F / 255)   // accent
    static let clay = Color(red: 0xB4 / 255, green: 0x56 / 255, blue: 0x1F / 255)   // Claude, pins, warnings
    static let leaf = Color(red: 0x2F / 255, green: 0x7D / 255, blue: 0x4F / 255)   // OK
    static let rec  = Color(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255)   // recording
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            NavigationStack { TodayView() }
                .tabItem { Label("Today", systemImage: "checklist") }
            NavigationStack { MeetingsView(display: model.display) }
                .tabItem { Label("Meetings", systemImage: "waveform") }
            NavigationStack { DeviceView(display: model.display) }
                .tabItem { Label("Device", systemImage: "rectangle.on.rectangle") }
        }
        .tint(.ink)
    }
}

// MARK: - Today

struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var newTask = ""

    private var upcoming: [EventItem] {
        let today = Fmt.todayISO
        return model.events.filter { String($0.start.prefix(10)) >= today }
            .sorted { $0.start < $1.start }.prefix(8).map { $0 }
    }

    private var openTasks: [TaskItem] {
        model.tasks.filter { !$0.done }
            .sorted { ($0.due.isEmpty ? "~" : $0.due) < ($1.due.isEmpty ? "~" : $1.due) }
    }

    var body: some View {
        List {
            Section {
                if let clip = model.lastClip {
                    LastClipCard(clip: clip)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.ink)
                }
            } header: {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
            }

            if let pin = model.screen?.pin {
                Section {
                    Label { Text(pin.text) } icon: { Image(systemName: "pin").foregroundStyle(Color.clay) }
                        .accessibilityLabel("Pinned to the display: \(pin.text)")
                }
            }

            Section {
                HStack {
                    TextField("Add a task", text: $newTask)
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .buttonStyle(.bordered)
                        .disabled(newTask.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section("Calendar") {
                if upcoming.isEmpty {
                    Text("Nothing coming up").foregroundStyle(.secondary)
                }
                ForEach(upcoming) { EventRow(event: $0) }
            }

            Section("Tasks · \(openTasks.count) open") {
                if openTasks.isEmpty {
                    Text("All done").foregroundStyle(.secondary)
                }
                ForEach(openTasks) { t in
                    TaskRow(task: t) { model.setDone(t, true) }
                }
            }
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SyncPill(synced: model.screenSynced) }
        }
        .refreshable { await model.refresh() }
    }

    private func add() {
        model.addTask(newTask)
        newTask = ""
    }
}

struct LastClipCard: View {
    let clip: AppModel.LastClip

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "mic").foregroundStyle(.white.opacity(0.8))
            VStack(alignment: .leading, spacing: 6) {
                Text("LAST CLIP · \(clip.at.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(clip.reply)
                    .font(.headline)
                    .foregroundStyle(.white)
                if !clip.heard.isEmpty {
                    Text(clip.heard)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(Fmt.isRTL(clip.heard) ? .trailing : .leading)
                        .frame(maxWidth: .infinity, alignment: Fmt.isRTL(clip.heard) ? .trailing : .leading)
                }
            }
        }
        .padding(14)
        .accessibilityElement(children: .combine)
    }
}

struct SyncPill: View {
    let synced: Bool
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(synced ? Color.leaf : Color.secondary).frame(width: 7, height: 7)
            Text(synced ? "Display synced" : "Not on display").font(.caption.weight(.medium))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Color.ink.opacity(0.08), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct EventRow: View {
    let event: EventItem
    var body: some View {
        HStack(spacing: 14) {
            Text(Fmt.time(event.start) ?? "All day")
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.ink)
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                let parts: [String?] = [Fmt.isToday(event.start) ? nil : Fmt.day(event.start),
                                        event.location.isEmpty ? nil : event.location]
                let sub = parts.compactMap { $0 }
                if !sub.isEmpty {
                    Text(sub.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct TaskRow: View {
    let task: TaskItem
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onDone) {
                Image(systemName: "square").font(.title3).foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Mark \(task.title) done")

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                if !task.due.isEmpty {
                    Text(Fmt.due(task.due)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            switch task.source {
            case "claude":
                Image(systemName: "sparkles").foregroundStyle(Color.clay)
                    .accessibilityLabel("Added by Claude")
            case "meeting":
                Image(systemName: "person.2").foregroundStyle(.secondary)
                    .accessibilityLabel("From a meeting")
            default:
                EmptyView()
            }
        }
        .padding(.leading, -10)   // the 44 pt tick target already gives the margin
    }
}

// MARK: - Meetings

struct MeetingsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var display: DisplayLink
    @State private var openID: String?           // nil = newest open; "" = all closed

    private var sorted: [MeetingItem] { model.meetings.sorted { $0.startedAt > $1.startedAt } }
    private var expandedID: String? { openID ?? sorted.first?.id }

    var body: some View {
        List {
            if display.recording == .meeting {
                Section {
                    RecordingBanner(since: display.recordingSince) { display.send(command: "stop") }
                }
            }
            ForEach(sorted) { m in
                Section {
                    MeetingCard(meeting: m, expanded: expandedID == m.id) {
                        openID = expandedID == m.id ? "" : m.id
                    }
                }
            }
        }
        .overlay {
            if model.meetings.isEmpty && display.recording != .meeting {
                ContentUnavailableView("No meetings yet", systemImage: "waveform",
                                       description: Text("Tap the remote's button once to record a meeting."))
            }
        }
        .navigationTitle("Meetings")
        .refreshable { await model.refresh() }
    }
}

struct RecordingBanner: View {
    let since: Date?
    let stop: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 12) {
                Circle().fill(Color.rec).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recording from the remote").font(.subheadline.weight(.semibold))
                    Text(Fmt.elapsed(since: since, now: ctx.date))
                        .font(.title3.weight(.bold)).monospacedDigit()
                        .foregroundStyle(Color.rec)
                }
                Spacer()
                Button("Stop", action: stop)
                    .buttonStyle(.bordered).tint(.rec)
            }
        }
    }
}

struct MeetingCard: View {
    @EnvironmentObject var model: AppModel
    let meeting: MeetingItem
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                HStack(alignment: .firstTextBaseline) {
                    Text(meeting.title.isEmpty ? "Meeting" : meeting.title)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Text(meeting.whenText).font(.caption).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "Collapse" : "Expand")

            if expanded {
                if !meeting.summary.isEmpty {
                    Text(meeting.summary).font(.subheadline)
                }
                if !meeting.decisions.isEmpty {
                    Text("DECISIONS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(Array(meeting.decisions.enumerated()), id: \.offset) { _, d in
                        Text("• \(d)").font(.subheadline)
                    }
                }
                if !meeting.actionItems.isEmpty {
                    Text("ACTION ITEMS → TASKS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(Array(meeting.actionItems.enumerated()), id: \.offset) { i, item in
                        ActionRow(item: item) {
                            model.setActionItem(meeting, index: i, accept: !item.accepted)
                        }
                    }
                }
            } else {
                Text(meeting.summary.isEmpty
                     ? "\(meeting.decisions.count) decisions · \(meeting.actionItems.count) action items"
                     : meeting.summary)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ActionRow: View {
    let item: ActionItem
    let tap: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.subheadline)
                let sub = [item.owner, item.due.isEmpty ? "" : Fmt.due(item.due)].filter { !$0.isEmpty }
                if !sub.isEmpty {
                    Text(sub.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(item.accepted ? "Added" : "Add", action: tap)
                .buttonStyle(.bordered)
                .tint(item.accepted ? .leaf : .ink)
                .accessibilityHint(item.accepted ? "Takes it off your task list" : "Adds it to your task list")
        }
    }
}

// MARK: - Device

struct DeviceView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var display: DisplayLink

    var body: some View {
        Form {
            Section {
                EinkPreview(doc: model.screen, footer: display.recording != nil ? "REC" : "Listening...")
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            } header: {
                Text("On the display now")
            } footer: {
                Text("Arabic shows as “?” until the display has an Arabic font.")
            }

            Section("Display") {
                LabeledContent("EE04") {
                    Text(display.connected ? "Connected" : "Searching…")
                        .foregroundStyle(display.connected ? Color.leaf : .secondary)
                }
                TimelineView(.periodic(from: .now, by: 2)) { ctx in
                    LabeledContent("Remote") {
                        Text(remoteText(now: ctx.date))
                            .foregroundStyle(remoteLinked(now: ctx.date) ? Color.leaf : .secondary)
                    }
                }
                LabeledContent("Status") {
                    Text(display.lastStatus.isEmpty ? "—" : display.lastStatus)
                        .font(.caption).lineLimit(2)
                }
                Button {
                    display.send(command: display.recording == .meeting ? "stop" : "start")
                } label: {
                    Text(display.recording == .meeting ? "Stop meeting" : "Start meeting")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(display.recording == .meeting ? .rec : .ink)
                .disabled(!display.connected)
            }

            Section("Hub & Claude") {
                LabeledContent("Hub URL") {
                    TextField("http://raspberrypi.local:8787/", text: $model.hubURL)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                LabeledContent("Token") {
                    SecureField("HUB_TOKEN", text: $model.hubToken)
                        .multilineTextAlignment(.trailing)
                }
                Toggle("Transcribe on the hub", isOn: $model.useHubSTT)
                LabeledContent("Hub") {
                    Text(hubText).foregroundStyle(model.health?.ok == true ? Color.leaf : Color.clay)
                }
                LabeledContent("Claude connector") {
                    Text(connectorText).foregroundStyle(model.health?.connector == true ? Color.leaf : Color.clay)
                }
                Button("Save") {
                    model.saveSettings()
                    Task { await model.refresh() }
                }
            }

            Section("Log") {
                if model.log.isEmpty { Text("Nothing yet").foregroundStyle(.secondary) }
                ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption)
                }
            }
        }
        .navigationTitle("Device")
        .refreshable { await model.refresh() }
    }

    private func remoteLinked(now: Date) -> Bool {
        guard display.connected, let seen = display.remoteSeen else { return false }
        return now.timeIntervalSince(seen) < 6        // the remote reports every 2 s
    }

    private func remoteText(now: Date) -> String {
        guard display.connected else { return "—" }
        guard remoteLinked(now: now) else { return "Not heard from" }
        return display.remoteBacklog.isEmpty ? "Linked" : "Linked · backlog \(display.remoteBacklog)"
    }

    private var hubText: String {
        guard let h = model.health else { return model.hub == nil ? "Not set" : "Not reached" }
        return h.stt ? "Reachable · speech-to-text" : "Reachable"
    }

    private var connectorText: String {
        switch model.health?.connector {
        case .some(true): return "Public address set"
        case .some(false): return "Needs HTTPS"
        case .none: return "—"
        }
    }
}

/// Approximates what the e-ink draws from the same text the phone pushes (T10_relay's
/// drawToday): date, pin, calendar, to-do, status bar. Non-Latin characters show as '?'.
struct EinkPreview: View {
    let doc: ScreenDoc?
    let footer: String

    var body: some View {
        let lines = (doc?.displayText ?? "").split(separator: "\n").map { Fmt.eink(String($0)) }
        let date = lines.first { $0.hasPrefix("D ") }.map { String($0.dropFirst(2)) } ?? "No screen yet"
        let pin = lines.first { $0.hasPrefix("P ") }.map { String($0.dropFirst(2)) }
        let events = lines.filter { $0.hasPrefix("E ") }.map { String($0.dropFirst(2)) }
        let tasks = lines.filter { $0.hasPrefix("T ") }.map { String($0.dropFirst(2)) }

        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(date).font(.system(size: 15, weight: .bold))
                Spacer()
                if let doc { Text("\(doc.tasksOpen) tasks · \(doc.events.count) events") }
            }
            if let pin {
                Text(pin)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .border(Color.black, width: 1)
            }
            if !events.isEmpty {
                Text("CALENDAR").bold().padding(.top, 2)
                ForEach(Array(events.enumerated()), id: \.offset) { _, e in Text(e).lineLimit(1) }
            }
            if !tasks.isEmpty {
                Text("TO DO").bold().padding(.top, 2)
                ForEach(Array(tasks.enumerated()), id: \.offset) { _, t in Text("☐ " + t).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Rectangle().fill(Color.black).frame(height: 1)
            HStack {
                Text("Remote · Phone")
                Spacer()
                Text(footer).bold()
            }
        }
        .font(.system(size: 9))
        .foregroundStyle(Color(white: 0.11))
        .padding(10)
        .aspectRatio(648.0 / 480.0, contentMode: .fit)
        .background(Color(red: 0.91, green: 0.90, blue: 0.86))
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .padding(8)
        .background(Color(white: 0.23), in: RoundedRectangle(cornerRadius: 14))
        .frame(maxWidth: 320)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preview of the e-ink display")
    }
}

// MARK: - Formatting

enum Fmt {
    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var todayISO: String { iso.string(from: .now) }

    static func isToday(_ s: String) -> Bool { s.hasPrefix(todayISO) }

    /// "Today", "Tomorrow" or "Thu 24 Dec" for an ISO local date or datetime.
    static func day(_ s: String) -> String {
        guard let date = iso.date(from: String(s.prefix(10))) else { return s }
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "17:00" from "2026-12-23T17:00", nil for a date alone.
    static func time(_ s: String) -> String? {
        s.count >= 16 ? String(s.dropFirst(11).prefix(5)) : nil
    }

    static func due(_ s: String) -> String {
        let parts: [String?] = [day(s), time(s)]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    static func elapsed(since: Date?, now: Date) -> String {
        guard let since else { return "--:--" }
        let t = max(0, Int(now.timeIntervalSince(since)))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
                         : String(format: "%02d:%02d", t / 60, t % 60)
    }

    /// True when the first letter is Arabic, so the text lines up on the right.
    static func isRTL(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first(where: { CharacterSet.letters.contains($0) }) else { return false }
        return (0x0600...0x06FF).contains(first.value) || (0x0750...0x077F).contains(first.value)
    }

    /// What the display's Latin-only font shows: one '?' per non-ASCII character.
    static func eink(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { $0.isASCII ? $0 : "?" }))
    }
}

extension MeetingItem {
    /// "09:30 · 42 min" today, "Mon · 18 min" earlier.
    var whenText: String {
        let f = ISO8601DateFormatter()
        guard let s = f.date(from: startedAt) else { return "" }
        var t = Calendar.current.isDateInToday(s)
            ? s.formatted(date: .omitted, time: .shortened)
            : s.formatted(.dateTime.weekday(.abbreviated))
        if let e = f.date(from: endedAt) { t += " · \(Int(e.timeIntervalSince(s) / 60)) min" }
        return t
    }
}
