import AVFoundation
import SwiftUI

/// WAV files kept in the app's Documents folder (also visible in the Files app).
struct Recording: Identifiable, Hashable {
    let url: URL
    let date: Date
    let seconds: Int
    let isMeeting: Bool
    var id: URL { url }
}

enum RecordingStore {
    static var folder: URL { URL.documentsDirectory }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f
    }()

    static func url(kind: String, start: Date) -> URL {
        folder.appending(path: "\(kind)_\(stamp.string(from: start)).wav")
    }

    static func load() -> [Recording] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { $0.pathExtension == "wav" }.map { u in
            let name = u.deletingPathExtension().lastPathComponent
            let bytes = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 44
            return Recording(url: u, date: stamp.date(from: String(name.suffix(15))) ?? .distantPast,
                             seconds: max(0, bytes - 44) / 32000, isMeeting: name.hasPrefix("meeting"))
        }.sorted { $0.date > $1.date }
    }
}

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing: URL?
    @Published var problem: String?
    private var player: AVAudioPlayer?

    func toggle(_ url: URL) {
        if playing == url { stop(); return }
        do {
            // .playback: heard even with the ring/silent switch on silent.
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.play()
            player = p
            playing = url
            problem = nil
        } catch {
            stop()
            problem = error.localizedDescription
        }
    }

    func stop() { player?.stop(); player = nil; playing = nil }

    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        Task { @MainActor in self.stop() }
    }
}

struct RecordingsSection: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var player = Player()

    var body: some View {
        Section("Recordings on this phone") {
            if model.recordings.isEmpty {
                Text("None yet. Hold the remote's button and talk, or tap it to record a meeting.")
                    .foregroundStyle(.secondary)
            }
            if let p = player.problem { Text("Can't play: \(p)").foregroundStyle(Color.rec) }
            ForEach(model.recordings) { r in
                HStack(spacing: 12) {
                    Button { player.toggle(r.url) } label: {
                        Image(systemName: player.playing == r.url ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title2).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(player.playing == r.url ? "Stop" : "Play")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.isMeeting ? "Meeting" : "Voice note")
                        Text("\(r.date.formatted(date: .abbreviated, time: .shortened)) · \(length(r.seconds))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShareLink(item: r.url) { Image(systemName: "square.and.arrow.up") }
                        .buttonStyle(.borderless)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        if player.playing == r.url { player.stop() }
                        model.delete(r)
                    }
                }
            }
        }
    }

    private func length(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
}
