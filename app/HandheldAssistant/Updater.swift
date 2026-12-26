import CoreBluetooth
import CryptoKit
import SwiftUI

/// Gets firmware from the newest GitHub release and sends it to the display over BLE.
/// The display passes the remote's image on. Protocol: docs/spec.md, "Firmware updates".
@MainActor
final class Updater: ObservableObject {
    struct Manifest: Decodable {
        struct Item: Decodable { let file: String; let sha256: String; let size: Int }
        let version: String
        let notes: String?
        let firmware: [String: Item]
    }
    struct Failure: LocalizedError { let errorDescription: String? }

    enum Phase: Equatable {
        case idle, downloading, sending(Double), relaying(Double), press(String), installing
        case done(String), failed(String)
        var busy: Bool {
            switch self { case .idle, .done, .failed: return false; default: return true }
        }
    }

    static let releases = URL(string: "https://github.com/captaincrunchrocks/handheldassistant/releases/latest/download/")!
    static let ctrl = CBUUID(string: "7a1e0202-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let data = CBUUID(string: "7a1e0203-4d2b-4c1e-9b8a-6a5f00c0ffee")

    @Published var manifest: Manifest?
    @Published var problem: String?
    @Published var checking = false
    @Published var phase: Phase = .idle

    private let display: DisplayLink
    private var image = Data()
    private var acked: Int?
    private var sent = 0
    private var progressAt = Date()      // last new ack, for going back after a loss
    private var heardAt = Date()
    private var end: String?             // "" = done, otherwise the error

    init(display: DisplayLink) {
        self.display = display
        display.onOta = { [weak self] line in MainActor.assumeIsolated { self?.reply(line) } }
    }

    func check() async {
        checking = true
        defer { checking = false }
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: try await fetch("manifest.json"))
            problem = nil
        } catch {
            problem = "Could not check GitHub: \(error.localizedDescription)"
        }
    }

    private func fetch(_ name: String) async throws -> Data {
        var r = URLRequest(url: Self.releases.appending(path: name))
        r.cachePolicy = .reloadIgnoringLocalCacheData
        let (d, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { throw Failure(errorDescription: "no release yet") }
        guard code == 200 else { throw Failure(errorDescription: "GitHub answered \(code)") }
        return d
    }

    func install(_ name: String) {
        guard !phase.busy, let man = manifest, let item = man.firmware[name] else { return }
        phase = .downloading
        UIApplication.shared.isIdleTimerDisabled = true      // the screen locking would slow it down
        Task {
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            do {
                let d = try await fetch(item.file)
                let sha = SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
                guard sha == item.sha256 else { throw Failure(errorDescription: "the download is damaged") }
                try await send(d, name: name, version: man.version, sha: sha)
                phase = .done("Installed \(man.version). The \(name == "remote" ? "remote" : "display") is restarting.")
            } catch {
                phase = .failed("\(error.localizedDescription). The old firmware is still installed.")
            }
        }
    }

    func cancel() { display.otaCommand("abort") }

    private func send(_ d: Data, name: String, version: String, sha: String) async throws {
        image = d; acked = nil; sent = 0; end = nil
        progressAt = .now; heardAt = .now
        phase = .sending(0)
        guard display.otaCommand("begin name=\(name) ver=\(version) size=\(d.count) sha256=\(sha)") else {
            throw Failure(errorDescription: "The display isn't connected")
        }
        let window = 4096
        while end == nil {
            guard display.connected else { throw Failure(errorDescription: "The display disconnected") }
            var limit: TimeInterval = 40
            if case .press = phase { limit = 160 }
            if Date.now.timeIntervalSince(heardAt) > limit {
                throw Failure(errorDescription: "The display stopped answering")
            }
            if let a = acked {
                if sent > a && Date.now.timeIntervalSince(progressAt) > 1 {   // something was lost: go back
                    sent = a
                    progressAt = .now
                }
                while sent < image.count && sent - a < window {
                    let n = min(display.otaChunk, image.count - sent)
                    var p = withUnsafeBytes(of: UInt32(sent).littleEndian) { Data($0) }
                    p.append(image.subdata(in: sent..<sent + n))
                    guard display.otaData(p) else { break }                  // iOS's queue is full
                    sent += n
                }
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        if let e = end, !e.isEmpty { throw Failure(errorDescription: e) }
    }

    private func reply(_ s: String) {
        guard phase.busy else { return }
        heardAt = .now
        if s.hasPrefix("ack "), let n = Int(s.dropFirst(4)) {
            if n > (acked ?? -1) { acked = n; progressAt = .now }
            if case .sending = phase { phase = .sending(Double(n) / Double(max(1, image.count))) }
        } else if s.hasPrefix("sending "), let n = Int(s.dropFirst(8)) {
            phase = .relaying(Double(n) / Double(max(1, image.count)))
        } else if s.hasPrefix("press") {
            phase = .press(s.contains("remote") ? "Press the remote's button to install"
                                                : "Press KEY1 on the display to install")
        } else if s == "flashing" {
            phase = .installing
        } else if s == "done" {
            end = ""
        } else if s.hasPrefix("err ") {
            end = String(s.dropFirst(4))
        }
    }
}

struct UpdatesSection: View {
    @ObservedObject var display: DisplayLink
    @ObservedObject var updater: Updater

    var body: some View {
        Section {
            if !display.connected {
                Text("Connect the display to see its version.").foregroundStyle(.secondary)
            } else if display.firmware.isEmpty {
                Text("This display's firmware needs one install over USB before it can update from here.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(display.firmware.keys.sorted(), id: \.self) { row($0) }
                if display.firmware["remote"] == nil {
                    LabeledContent("Remote", value: "Not linked")
                }
            }
            status
            if let p = updater.problem { Text(p).font(.caption).foregroundStyle(Color.rec) }
            Button(updater.checking ? "Checking…" : "Check for updates") {
                display.readFirmware()
                Task { await updater.check() }
            }
            .disabled(updater.checking || updater.phase.busy)
        } header: {
            Text("Software updates")
        } footer: {
            if let m = updater.manifest { Text("Newest release: \(m.version). \(m.notes ?? "")") }
        }
        .task { if updater.manifest == nil { await updater.check() } }
    }

    private func row(_ name: String) -> some View {
        let have = display.firmware[name] ?? ""
        let new = updater.manifest.flatMap { $0.firmware[name] == nil ? nil : $0.version }
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name == "remote" ? "Remote" : "Display")
                Text("Version \(have)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let new, new != have {
                Button("Update to \(new)") { updater.install(name) }
                    .buttonStyle(.bordered)
                    .disabled(updater.phase.busy || display.recording != nil)
            } else if new != nil {
                Text("Up to date").foregroundStyle(Color.leaf)
            }
        }
    }

    @ViewBuilder private var status: some View {
        switch updater.phase {
        case .idle: EmptyView()
        case .downloading: ProgressView("Downloading from GitHub")
        case .sending(let f): ProgressView("Sending to the display", value: min(1, f)); cancel
        case .relaying(let f): ProgressView("Display is sending it to the remote", value: min(1, f)); cancel
        case .press(let t): Label(t, systemImage: "hand.tap").fontWeight(.semibold); cancel
        case .installing: ProgressView("Installing. Keep it powered.")
        case .done(let t): Label(t, systemImage: "checkmark.circle").foregroundStyle(Color.leaf)
        case .failed(let t): Label(t, systemImage: "exclamationmark.triangle").foregroundStyle(Color.rec)
        }
    }

    private var cancel: some View { Button("Cancel", role: .destructive) { updater.cancel() } }
}
