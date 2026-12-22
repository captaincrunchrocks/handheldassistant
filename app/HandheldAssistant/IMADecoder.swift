import Foundation

/// Decodes the 166-byte audio packets (see docs/spec.md §4) into 16 kHz PCM.
/// Packet: uint16 seq | int16 pred | uint8 index | uint8 flags | 160 bytes IMA-ADPCM.
struct AudioPacket {
    static let size = 166
    static let samples = 320
    let seq: UInt16
    let late: Bool
    let pushToTalk: Bool
    let pcm: [Int16]

    private static let step: [Int32] = [
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
        50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230,
        253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
        1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
        3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
        12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
    private static let indexTable: [Int] = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]

    init?(_ d: Data) {
        guard d.count == AudioPacket.size else { return nil }
        let b = [UInt8](d)
        seq = UInt16(b[0]) | UInt16(b[1]) << 8
        var pred = Int32(Int16(bitPattern: UInt16(b[2]) | UInt16(b[3]) << 8))
        var index = Int(b[4])
        late = b[5] & 1 != 0
        pushToTalk = b[5] & 2 != 0
        var out = [Int16](); out.reserveCapacity(AudioPacket.samples)
        for byte in b[6...] {
            for code in [Int(byte & 0x0F), Int(byte >> 4)] {
                let s = AudioPacket.step[index]
                var delta = s >> 3
                if code & 4 != 0 { delta += s }
                if code & 2 != 0 { delta += s >> 1 }
                if code & 1 != 0 { delta += s >> 2 }
                pred = code & 8 != 0 ? pred - delta : pred + delta
                pred = min(32767, max(-32768, pred))
                index = min(88, max(0, index + AudioPacket.indexTable[code]))
                out.append(Int16(pred))
            }
        }
        pcm = out
    }
}

/// Collects packets for one clip / meeting, fills gaps with silence, writes a WAV.
final class ClipRecorder {
    private(set) var samples: [Int16] = []
    private var nextSeq: UInt16?
    private(set) var lost = 0

    func add(_ p: AudioPacket) {
        if let n = nextSeq, p.seq != n {
            let gap = Int(p.seq &- n)
            if gap > 0 && gap < 3000 {          // up to 60 s of silence for a gap
                lost += gap
                samples.append(contentsOf: [Int16](repeating: 0, count: gap * AudioPacket.samples))
            }
        }
        samples.append(contentsOf: p.pcm)
        nextSeq = p.seq &+ 1
    }

    func writeWAV(to url: URL) throws {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let bytes = UInt32(samples.count * 2)
        d.append("RIFF".data(using: .ascii)!); u32(36 + bytes)
        d.append("WAVEfmt ".data(using: .ascii)!); u32(16); u16(1); u16(1)
        u32(16000); u32(32000); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(bytes)
        samples.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        try d.write(to: url)
    }
}
