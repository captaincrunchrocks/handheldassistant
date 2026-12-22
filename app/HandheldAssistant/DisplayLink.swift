import CoreBluetooth
import Foundation

/// BLE link to the EE04 display (advertises "HA-Meeting", runs T10_relay or later firmware).
/// The phone is the central; the EE04 is a peripheral. The remote never talks to the phone.
final class DisplayLink: NSObject, ObservableObject {
    static let service = CBUUID(string: "7a1e0001-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let audio   = CBUUID(string: "7a1e0002-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let status  = CBUUID(string: "7a1e0003-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let ctrl    = CBUUID(string: "7a1e0004-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let screen  = CBUUID(string: "7a1e0005-4d2b-4c1e-9b8a-6a5f00c0ffee")

    enum ClipKind: String { case ptt, meeting }

    @Published var connected = false
    @Published var lastStatus = ""
    @Published var recording: ClipKind?
    @Published var recordingSince: Date?
    /// When a status line from the remote last arrived (it sends one every 2 s through the
    /// display), and its backlog, e.g. "0.0s". Linked = heard from in the last few seconds.
    @Published var remoteSeen: Date?
    @Published var remoteBacklog = ""

    /// True once the screen characteristic is known, so pushes can be written.
    var ready: Bool { chars[Self.screen] != nil }
    /// Called when the link (re)connects and its characteristics are found.
    var onReady: (() -> Void)?
    /// Called on the main queue when a clip or meeting ends.
    var onClip: ((ClipKind, ClipRecorder, Date, Date) -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var chars: [CBUUID: CBCharacteristic] = [:]
    private var clip: ClipRecorder?
    private var clipStart = Date()

    override init() {
        super.init()
        // Restoration identifier lets iOS relaunch the app for BLE events in the background.
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: "ha.display"])
    }

    func send(command: String) {
        guard let p = peripheral, let c = chars[Self.ctrl] else { return }
        p.writeValue(Data(command.utf8), for: c, type: .withResponse)
    }

    /// Writes the Today screen in chunks: first byte 1 = first, 0 = more, 2 = last, 3 = only.
    func push(screenText: String) {
        guard let p = peripheral, let c = chars[Self.screen] else { return }
        let data = Data(screenText.utf8)
        let chunk = max(20, p.maximumWriteValueLength(for: .withResponse) - 1)
        var parts: [Data] = stride(from: 0, to: data.count, by: chunk).map {
            data.subdata(in: $0..<min($0 + chunk, data.count))
        }
        if parts.isEmpty { parts = [Data()] }
        for (i, part) in parts.enumerated() {
            var flag: UInt8 = i == 0 ? 1 : 0
            if i == parts.count - 1 { flag |= 2 }
            p.writeValue(Data([flag]) + part, for: c, type: .withResponse)
        }
    }

    private func scan() {
        central.scanForPeripherals(withServices: [Self.service])
    }

    private func handleStatus(_ text: String) {
        lastStatus = text
        remoteSeen = Date()
        if let r = text.range(of: #"\(([0-9.]+s)\)"#, options: .regularExpression) {
            remoteBacklog = text[r].trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        }
        if text.hasPrefix("start") {
            recording = text.contains("mode=meeting") ? .meeting : .ptt
            recordingSince = Date()
            clip = ClipRecorder()
            clipStart = Date()
        } else if text.hasPrefix("stop"), let kind = recording, let c = clip {
            recording = nil
            recordingSince = nil
            clip = nil
            // Late packets from the backlog may still be on their way; the firmware sends the
            // backlog before the next clip, so a short grace period is enough for push-to-talk.
            let start = clipStart
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.onClip?(kind, c, start, Date())
            }
        }
    }
}

extension DisplayLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { scan() }
    }

    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral], let p = ps.first {
            peripheral = p
            p.delegate = self
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        c.stopScan()
        peripheral = p
        p.delegate = self
        c.connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        connected = true
        p.discoverServices([Self.service])
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        connected = false
        chars = [:]
        remoteSeen = nil
        c.connect(p)          // pending connect: iOS reconnects when the display is back in range
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] where s.uuid == Self.service {
            p.discoverCharacteristics([Self.audio, Self.status, Self.ctrl, Self.screen], for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            chars[ch.uuid] = ch
            if ch.uuid == Self.audio || ch.uuid == Self.status { p.setNotifyValue(true, for: ch) }
        }
        if ready { onReady?() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let v = ch.value else { return }
        if ch.uuid == Self.status, let s = String(data: v, encoding: .utf8) {
            handleStatus(s)
        } else if ch.uuid == Self.audio, let pkt = AudioPacket(v) {
            clip?.add(pkt)
        }
    }
}
