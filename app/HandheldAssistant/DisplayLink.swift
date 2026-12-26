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

    static let otaService = CBUUID(string: "7a1e0201-4d2b-4c1e-9b8a-6a5f00c0ffee")
    static let otaInfo    = CBUUID(string: "7a1e0204-4d2b-4c1e-9b8a-6a5f00c0ffee")

    enum ClipKind: String { case ptt, meeting }

    @Published var connected = false
    @Published var lastStatus = ""
    @Published var recording: ClipKind?
    @Published var recordingSince: Date?
    /// When a status line from the remote last arrived (it sends one every 2 s through the
    /// display), and its backlog, e.g. "0.0s". Linked = heard from in the last few seconds.
    @Published var remoteSeen: Date?
    @Published var remoteBacklog = ""

    /// Installed versions, e.g. ["display-p5": "0.4.0", "remote": "0.4.0"].
    @Published var firmware: [String: String] = [:]
    var onOta: ((String) -> Void)?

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
    private var clipKind: ClipKind = .ptt
    private var clipEnd: Date?              // set by "stop"; the clip closes once packets dry up
    private var closeTimer: DispatchWorkItem?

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

    func readFirmware() {
        guard let p = peripheral, let c = chars[Self.otaInfo] else { return }
        p.readValue(for: c)
    }

    @discardableResult
    func otaCommand(_ s: String) -> Bool {
        guard connected, let p = peripheral, let c = chars[Updater.ctrl] else { return false }
        p.writeValue(Data(s.utf8), for: c, type: .withResponse)
        return true
    }

    /// Image bytes per packet: what fits in one write, less the 4-byte offset.
    var otaChunk: Int { max(16, min(244, peripheral?.maximumWriteValueLength(for: .withoutResponse) ?? 20) - 4) }

    func otaData(_ d: Data) -> Bool {
        guard let p = peripheral, let c = chars[Updater.data], p.canSendWriteWithoutResponse else { return false }
        p.writeValue(d, for: c, type: .withoutResponse)
        return true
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
            finishClip()
            openClip(text.contains("mode=meeting") ? .meeting : .ptt)
        } else if (text.hasPrefix("stop") || text.hasPrefix("idle")), clip != nil, clipEnd == nil {
            // "idle" closes a clip whose "stop" was sent while the phone was away.
            recording = nil
            recordingSince = nil
            clipEnd = Date()
            scheduleClose()
        }
    }

    private func openClip(_ kind: ClipKind) {
        clip = ClipRecorder()
        clipKind = kind
        clipStart = Date()
        clipEnd = nil
        recording = kind
        recordingSince = clipStart
    }

    /// The display sends status lines ahead of queued audio, so "stop" can arrive before the
    /// last packets. Wait until none has come for 3 s (an e-ink redraw can hold
    /// them back for about 1.6 s), then hand the clip over.
    private func scheduleClose() {
        closeTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.finishClip() }
        closeTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func finishClip() {
        closeTimer?.cancel()
        closeTimer = nil
        guard let c = clip else { return }
        clip = nil
        recording = nil
        recordingSince = nil
        if !c.samples.isEmpty { onClip?(clipKind, c, clipStart, clipEnd ?? Date()) }
        clipEnd = nil
    }

    private func handleAudio(_ pkt: AudioPacket) {
        if clip == nil {                    // connected after the recording started
            openClip(pkt.pushToTalk ? .ptt : .meeting)
        }
        clip?.add(pkt)
        // No "stop" yet: a push-to-talk clip we joined late may never get one.
        if clipEnd != nil || (pkt.pushToTalk && pkt.late) { scheduleClose() }
    }
}

extension DisplayLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard c.state == .poweredOn else { connected = false; return }
        if let p = peripheral {              // restored by iOS: carry on with the same display
            if p.state == .connected { centralManager(c, didConnect: p) } else { c.connect(p) }
        } else {
            scan()
        }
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
        p.discoverServices([Self.service, Self.otaService])
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        connected = false
        chars = [:]
        firmware = [:]
        if clip != nil { finishClip() }     // keep what arrived; the rest comes after reconnecting
        remoteSeen = nil
        c.connect(p)          // pending connect: iOS reconnects when the display is back in range
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            chars[ch.uuid] = ch
            if [Self.audio, Self.status, Updater.ctrl].contains(ch.uuid) { p.setNotifyValue(true, for: ch) }
        }
        if s.uuid == Self.otaService { readFirmware() }
        if s.uuid == Self.service && ready { onReady?() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let v = ch.value else { return }
        if ch.uuid == Self.status, let s = String(data: v, encoding: .utf8) {
            handleStatus(s)
        } else if ch.uuid == Updater.ctrl, let s = String(data: v, encoding: .utf8) {
            onOta?(s)
        } else if ch.uuid == Self.otaInfo, let s = String(data: v, encoding: .utf8) {
            var f: [String: String] = [:]
            for part in s.split(separator: ";") {
                let kv = part.split(separator: " ", maxSplits: 1).map(String.init)
                if kv.count == 2 { f[kv[0]] = kv[1] }
            }
            firmware = f
        } else if ch.uuid == Self.audio, let pkt = AudioPacket(v) {
            handleAudio(pkt)
        }
    }
}
