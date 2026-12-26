import Foundation

/// REST client for hub/app.py. Base URL and token live in Settings (token in the Keychain
/// in a real build; UserDefaults here to keep the draft short).
struct HubClient {
    var base: URL
    var token: String

    private func request(_ path: String, method: String = "GET", body: Data? = nil,
                         contentType: String = "application/json") -> URLRequest {
        var r = URLRequest(url: base.appending(path: path))
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { r.httpBody = body; r.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        r.timeoutInterval = 180            // a meeting transcript can take a while to process
        return r
    }

    private func call<T: Decodable>(_ r: URLRequest, as: T.Type) async throws -> T {
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func sync(since rev: Int) async throws -> SyncResponse {
        var r = request("api/sync")
        r.url = r.url?.appending(queryItems: [URLQueryItem(name: "since", value: String(rev))])
        return try await call(r, as: SyncResponse.self)
    }

    func screen() async throws -> ScreenDoc {
        try await call(request("api/screen"), as: ScreenDoc.self)
    }

    func sendTranscript(_ text: String, kind: String, start: Date, end: Date) async throws -> IngestResult {
        let iso = ISO8601DateFormatter()
        let body = try JSONSerialization.data(withJSONObject: [
            "text": text, "kind": kind,
            "started_at": iso.string(from: start), "ended_at": iso.string(from: end)])
        return try await call(request("api/transcript", method: "POST", body: body), as: IngestResult.self)
    }

    func sendAudio(_ wav: URL, kind: String, start: Date, end: Date) async throws -> IngestResult {
        let iso = ISO8601DateFormatter()
        var r = request("api/audio", method: "POST", body: try Data(contentsOf: wav), contentType: "audio/wav")
        r.url = r.url?.appending(queryItems: [
            URLQueryItem(name: "kind", value: kind),
            URLQueryItem(name: "started_at", value: iso.string(from: start)),
            URLQueryItem(name: "ended_at", value: iso.string(from: end))])
        return try await call(r, as: IngestResult.self)
    }

    func health() async throws -> HubHealth {
        try await call(request("health"), as: HubHealth.self)
    }

    /// Accept a meeting's action item as a task (accept = true) or take it back off the list.
    func setActionItem(meeting id: String, index: Int, accept: Bool) async throws -> MeetingItem {
        let body = try JSONSerialization.data(withJSONObject: ["accept": accept])
        return try await call(request("api/meetings/\(id)/items/\(index)", method: "POST", body: body),
                              as: MeetingItem.self)
    }

    func setDone(_ id: String, _ done: Bool) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["done": done])
        _ = try await URLSession.shared.data(for: request("api/tasks/\(id)", method: "PATCH", body: body))
    }

    func addTask(_ title: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["title": title])
        _ = try await URLSession.shared.data(for: request("api/tasks", method: "POST", body: body))
    }
}

/// Ties the display link, transcription and the hub together.
@MainActor
final class AppModel: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var events: [EventItem] = []
    @Published var meetings: [MeetingItem] = []
    @Published var log: [String] = []
    @Published var hubURL = UserDefaults.standard.string(forKey: "hubURL") ?? "http://raspberrypi.local:8787/"
    @Published var hubToken = UserDefaults.standard.string(forKey: "hubToken") ?? ""
    @Published var useHubSTT = UserDefaults.standard.bool(forKey: "useHubSTT")
    /// The latest push-to-talk clip: what was heard and what the hub did with it.
    struct LastClip { let at: Date; let heard: String; let reply: String }
    @Published var lastClip: LastClip?
    @Published var screen: ScreenDoc?            // what the e-ink should show
    @Published var screenSynced = false          // ...and the display has it
    @Published var health: HubHealth?

    @Published var recordings: [Recording] = RecordingStore.load()

    let display = DisplayLink()
    lazy var updater = Updater(display: display)
    private var rev = 0
    private var lastScreen = ""          // what the e-ink shows now; push only on change
    private var timer: Timer?

    var hub: HubClient? {
        guard let u = URL(string: hubURL), !hubToken.isEmpty else { return nil }
        return HubClient(base: u, token: hubToken)
    }

    init() {
        display.onReady = { [weak self] in
            self?.lastScreen = ""                // display may have rebooted: redraw it
            self?.screenSynced = false
            Task { await self?.refresh() }
        }
        display.onClip = { [weak self] kind, clip, start, end in
            Task { await self?.handle(kind: kind, clip: clip, start: start, end: end) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
        Task { _ = await Transcriber.requestAuth(); await refresh() }
    }

    func saveSettings() {
        UserDefaults.standard.set(hubURL, forKey: "hubURL")
        UserDefaults.standard.set(hubToken, forKey: "hubToken")
        UserDefaults.standard.set(useHubSTT, forKey: "useHubSTT")
    }

    func addTask(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        Task {
            do { try await hub?.addTask(t) } catch { note("Add failed: \(error.localizedDescription)") }
            await refresh()
        }
    }

    func setDone(_ task: TaskItem, _ done: Bool) {
        Task {
            do { try await hub?.setDone(task.id, done) } catch { note("Update failed: \(error.localizedDescription)") }
            await refresh()
        }
    }

    func setActionItem(_ meeting: MeetingItem, index: Int, accept: Bool) {
        guard let hub else { return }
        Task {
            do {
                let m = try await hub.setActionItem(meeting: meeting.id, index: index, accept: accept)
                if let i = meetings.firstIndex(where: { $0.id == m.id }) { meetings[i] = m }
            } catch { note("Action item failed: \(error.localizedDescription)") }
            await refresh()
        }
    }

    func note(_ s: String) { log.insert(s, at: 0); if log.count > 50 { log.removeLast() } }

    /// Pull changes (made here, by a voice clip, or by Claude through the connector)
    /// and push the Today screen to the display when it changed.
    func refresh() async {
        guard let hub else { health = nil; return }
        health = try? await hub.health()
        do {
            let s = try await hub.sync(since: rev)
            merge(&tasks, s.tasks.map { ($0.id, $0) }) { $0.deleted }
            merge(&events, s.events.map { ($0.id, $0) }) { $0.deleted }
            merge(&meetings, s.meetings.map { ($0.id, $0) }) { $0.deleted }
            rev = s.rev
            let doc = try await hub.screen()
            screen = doc
            let text = doc.displayText
            if display.ready && text != lastScreen {   // each push is a visible e-ink refresh
                display.push(screenText: text)
                lastScreen = text
            }
            screenSynced = display.ready && text == lastScreen
        } catch {
            note("Sync failed: \(error.localizedDescription)")
        }
    }

    private func merge<T: Identifiable>(_ list: inout [T], _ rows: [(T.ID, T)], deleted: (T) -> Bool) {
        for (id, row) in rows {
            list.removeAll { $0.id == id }
            if !deleted(row) { list.append(row) }
        }
    }

    /// No hub yet: a clip is still saved, and push-to-talk is transcribed on the phone.
    private func handleWithoutHub(kind: DisplayLink.ClipKind, wav: URL, start: Date) async {
        guard kind == .ptt else { note("Meeting saved on this phone (no hub set)"); return }
        var heard = ""
        do { heard = try await Transcriber.transcribe(wav: wav) } catch {
            note("Speech-to-text failed: \(error.localizedDescription)")
        }
        lastClip = LastClip(at: start, heard: heard,
                            reply: "Saved on this phone. Set up the hub to turn clips into tasks.")
    }

    func delete(_ r: Recording) {
        try? FileManager.default.removeItem(at: r.url)
        recordings = RecordingStore.load()
    }

    private func handle(kind: DisplayLink.ClipKind, clip: ClipRecorder, start: Date, end: Date) async {
        let url = RecordingStore.url(kind: kind.rawValue, start: start)
        do {
            try clip.writeWAV(to: url)         // saved on the phone first, whatever happens next
            recordings = RecordingStore.load()
            note("\(kind.rawValue): \(clip.samples.count / 16000) s, \(clip.lost) packets lost")
        } catch {
            note("Could not save the recording: \(error.localizedDescription)")
            return
        }
        guard let hub else {
            await handleWithoutHub(kind: kind, wav: url, start: start)
            return
        }
        do {
            let result: IngestResult
            var heard = ""
            // Apple's file recogniser is meant for short audio; meetings go to the hub.
            if useHubSTT || kind == .meeting {
                result = try await hub.sendAudio(url, kind: kind.rawValue, start: start, end: end)
                heard = result.transcript ?? ""
            } else {
                heard = try await Transcriber.transcribe(wav: url)
                note("Heard: \(heard)")
                result = try await hub.sendTranscript(heard, kind: kind.rawValue, start: start, end: end)
            }
            note(result.reply)
            if kind == .ptt { lastClip = LastClip(at: start, heard: heard, reply: result.reply) }
            await refresh()
        } catch {
            note("Clip failed: \(error.localizedDescription)")
        }
    }
}
