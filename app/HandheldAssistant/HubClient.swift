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

    func sendAudio(_ wav: URL, kind: String) async throws -> IngestResult {
        var r = request("api/audio", method: "POST", body: try Data(contentsOf: wav), contentType: "audio/wav")
        r.url = r.url?.appending(queryItems: [URLQueryItem(name: "kind", value: kind)])
        return try await call(r, as: IngestResult.self)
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

    let display = DisplayLink()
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

    func note(_ s: String) { log.insert(s, at: 0); if log.count > 50 { log.removeLast() } }

    /// Pull changes (made here, by a voice clip, or by Claude through the connector)
    /// and push the Today screen to the display when it changed.
    func refresh() async {
        guard let hub else { return }
        do {
            let s = try await hub.sync(since: rev)
            merge(&tasks, s.tasks.map { ($0.id, $0) }) { $0.deleted }
            merge(&events, s.events.map { ($0.id, $0) }) { $0.deleted }
            merge(&meetings, s.meetings.map { ($0.id, $0) }) { $0.deleted }
            rev = s.rev
            let text = try await hub.screen().displayText
            if display.ready && text != lastScreen {   // each push is a visible e-ink refresh
                display.push(screenText: text)
                lastScreen = text
            }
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

    private func handle(kind: DisplayLink.ClipKind, clip: ClipRecorder, start: Date, end: Date) async {
        guard let hub else { note("No hub set"); return }
        let url = FileManager.default.temporaryDirectory.appending(path: "clip-\(Int(start.timeIntervalSince1970)).wav")
        do {
            try clip.writeWAV(to: url)
            note("\(kind.rawValue): \(clip.samples.count / 16000) s, \(clip.lost) packets lost")
            let result: IngestResult
            // Apple's file recogniser is meant for short audio; meetings go to the hub.
            if useHubSTT || kind == .meeting {
                result = try await hub.sendAudio(url, kind: kind.rawValue)
            } else {
                let text = try await Transcriber.transcribe(wav: url)
                note("Heard: \(text)")
                result = try await hub.sendTranscript(text, kind: kind.rawValue, start: start, end: end)
            }
            note(result.reply)
            await refresh()
        } catch {
            note("Clip failed: \(error.localizedDescription)")
        }
    }
}
