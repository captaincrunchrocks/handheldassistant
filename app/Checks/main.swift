import Foundation
// Decodes packets.bin with the app's decoder and compares with pcm.bin from the Python one.
let pk = try Data(contentsOf: URL(fileURLWithPath: "packets.bin"))
let want = try Data(contentsOf: URL(fileURLWithPath: "pcm.bin"))
let rec = ClipRecorder()
for i in stride(from: 0, to: pk.count, by: AudioPacket.size) {
    guard let p = AudioPacket(pk.subdata(in: i..<i + AudioPacket.size)) else { fatalError("bad packet") }
    rec.add(p)
}
let got = rec.samples.withUnsafeBufferPointer { Data(buffer: $0) }
guard got == want else { print("FAIL: decoder differs from tools/meeting_recv.py"); exit(1) }
print("PASS: \(rec.samples.count) samples match, \(rec.lost) lost packets filled")
