import Foundation
import Speech

/// On-device first pass using Apple's speech recogniser.
/// UNPROVEN for Egyptian Arabic and for mixed Arabic/English: bench Stage 16 compares
/// it with Whisper on the hub using real clips. If it loses, set `useHub = true` and the
/// app uploads the WAV to /api/audio instead.
enum Transcriber {
    static var locale = Locale(identifier: UserDefaults.standard.string(forKey: "sttLocale") ?? "ar-EG")

    static func requestAuth() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
        }
    }

    static func transcribe(wav url: URL) async throws -> String {
        guard let rec = SFSpeechRecognizer(locale: locale), rec.isAvailable else {
            throw NSError(domain: "stt", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No recogniser for \(locale.identifier)"])
        }
        let req = SFSpeechURLRecognitionRequest(url: url)
        req.requiresOnDeviceRecognition = rec.supportsOnDeviceRecognition
        req.addsPunctuation = true
        return try await withCheckedThrowingContinuation { cont in
            var done = false
            rec.recognitionTask(with: req) { result, error in
                if done { return }
                if let error { done = true; cont.resume(throwing: error); return }
                if let result, result.isFinal {
                    done = true
                    cont.resume(returning: result.bestTranscription.formattedString)
                }
            }
        }
    }
}
