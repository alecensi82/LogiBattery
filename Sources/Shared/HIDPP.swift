import Foundation
import IOKit.hid

/// Lettore minimale del protocollo HID++ 2.0 di Logitech.
public final class HIDPPReader {
    private static let logitechVID = 0x046D
    private static let receiverPIDs: [Int: String] = [
        0xC548: "Bolt", 0xC52B: "Unifying", 0xC532: "Unifying", 0xC534: "Nano", 0xC539: "Lightspeed",
    ]
    private static let swID: UInt8 = 0x0B
    private static let reportShort: UInt8 = 0x10
    private static let reportLong: UInt8 = 0x11

    private var pending: [UInt8]?
    private var waitMatch: (([UInt8]) -> Bool)?
    private let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    public init() {}
    deinit { inputBuffer.deallocate() }

    public func readAll() -> [LogiDevice] {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Ricevitori: interfaccia vendor 0xFF00. Bluetooth (soprattutto BLE): macOS espone
        // un unico device con usage "tastiera/mouse" che contiene anche il report HID++,
        // quindi si cercano tutti i device Logitech e si filtra sotto per trasporto.
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: Self.logitechVID] as CFDictionary)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        defer { IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone)) }
        guard let set = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }

        var result: [LogiDevice] = []
        for hid in set {
            func prop<T>(_ k: String) -> T? { IOHIDDeviceGetProperty(hid, k as CFString) as? T }
            let pid: Int = prop(kIOHIDProductIDKey) ?? 0
            let maxOut: Int = prop(kIOHIDMaxOutputReportSizeKey) ?? 0
            guard maxOut >= 7 else { continue }
            let transport: String = prop(kIOHIDTransportKey) ?? ""
            let page: Int = prop(kIOHIDPrimaryUsagePageKey) ?? 0
            let rxName = Self.receiverPIDs[pid]
            if rxName != nil && page != 0xFF00 { continue }
            if rxName == nil && (!transport.lowercased().contains("bluetooth") || maxOut < 20) { continue }
            guard IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { continue }
            let ctx = Unmanaged.passUnretained(self).toOpaque()
            IOHIDDeviceRegisterInputReportCallback(hid, inputBuffer, 64, { ctx, _, _, _, _, report, length in
                guard let ctx else { return }
                let me = Unmanaged<HIDPPReader>.fromOpaque(ctx).takeUnretainedValue()
                me.received(Array(UnsafeBufferPointer(start: report, count: length)))
            }, ctx)
            IOHIDDeviceScheduleWithRunLoop(hid, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            if let rxName {
                let paired = pairedDevices(hid, bolt: rxName == "Bolt")
                let indices = paired.isEmpty ? Array(1...6) : paired.keys.sorted()
                for idx in indices {
                    if var d = probe(hid, receiver: rxName, index: UInt8(idx)) {
                        if let p = paired[idx], d.name.hasPrefix("Dispositivo ") { d.name = p.name }
                        result.append(d)
                    } else if let p = paired[idx] {
                        result.append(LogiDevice(receiver: rxName, index: idx, name: p.name, kind: p.kind,
                                                 percent: nil, charging: false, online: false))
                    }
                }
            } else {
                let product: String = prop(kIOHIDProductKey) ?? "Bluetooth"
                if var d = probe(hid, receiver: "BT", index: 0xFF) {
                    let serial: String = prop(kIOHIDSerialNumberKey) ?? product
                    d.receiver = "BT-\(serial)"
                    d.name = product
                    result.append(d)
                }
            }
            IOHIDDeviceUnscheduleFromRunLoop(hid, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        // Un dispositivo BT può esporre più interfacce: tieni la prima per nome.
        var seen = Set<String>()
        result = result.filter { $0.receiver.hasPrefix("BT") ? seen.insert($0.name).inserted : true }
        return result.sorted { ($0.kind.rawValue, $0.name) < ($1.kind.rawValue, $1.name) }
    }

    // MARK: - Registri del ricevitore (HID++ 1.0)

    private struct Paired { var name: String; var kind: LogiDevice.Kind }

    private func readRegister(_ hid: IOHIDDevice, address: UInt8, params: [UInt8]) -> [UInt8]? {
        var report = [Self.reportShort, 0xFF, 0x83, address] + params
        report += Array(repeating: 0, count: max(0, 7 - report.count))
        pending = nil
        waitMatch = { r in
            guard r.count >= 5, r[1] == 0xFF else { return false }
            if r[2] == 0x83 && r[3] == address && r[4] == params[0] { return true }
            if r[2] == 0x8F && r[3] == 0x83 && r[4] == address { return true }
            return false
        }
        let rc = report.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(hid, kIOHIDReportTypeOutput, CFIndex(Self.reportShort), $0.baseAddress!, $0.count)
        }
        guard rc == kIOReturnSuccess else { waitMatch = nil; return nil }
        let deadline = Date().addingTimeInterval(0.5)
        while pending == nil && Date() < deadline { CFRunLoopRunInMode(.defaultMode, 0.02, true) }
        waitMatch = nil
        guard let r = pending, r[2] == 0x83 else { return nil }
        return Array(r.dropFirst(4))
    }

    private static func kind(fromHIDPP10 k: UInt8) -> LogiDevice.Kind {
        switch k & 0x0F {
        case 1, 3: return .keyboard
        case 2: return .mouse
        case 8: return .trackball
        case 9: return .touchpad
        default: return .other
        }
    }

    private func pairedDevices(_ hid: IOHIDDevice, bolt: Bool) -> [Int: Paired] {
        var out: [Int: Paired] = [:]
        for n in UInt8(1)...6 {
            if bolt {
                guard let info = readRegister(hid, address: 0xB5, params: [0x50 + n]) else { continue }
                var name = "Dispositivo \(n)"
                if let r = readRegister(hid, address: 0xB5, params: [0x60 + n, 0x01]), r.count > 3 {
                    let len = min(Int(r[2]), r.count - 3)
                    name = String(bytes: r[3..<(3 + len)], encoding: .utf8) ?? name
                }
                out[Int(n)] = Paired(name: name, kind: Self.kind(fromHIDPP10: info[1]))
            } else {
                guard let info = readRegister(hid, address: 0xB5, params: [0x20 + n]) else { continue }
                var name = "Dispositivo \(n)"
                if let r = readRegister(hid, address: 0xB5, params: [0x40 + n]), r.count > 2 {
                    let len = min(Int(r[1]), r.count - 2)
                    name = String(bytes: r[2..<(2 + len)], encoding: .utf8) ?? name
                }
                out[Int(n)] = Paired(name: name, kind: info.count > 7 ? Self.kind(fromHIDPP10: info[7]) : .other)
            }
        }
        return out
    }

    // MARK: - Trasporto

    private func received(_ bytes: [UInt8]) {
        guard pending == nil, let m = waitMatch, m(bytes) else { return }
        pending = bytes
    }

    /// Invia una richiesta HID++ 2.0 e attende la risposta. `nil` = timeout o errore.
    private func request(_ hid: IOHIDDevice, index: UInt8, feature: UInt8, function: UInt8,
                         params: [UInt8] = [], timeout: TimeInterval = 1.0) -> [UInt8]? {
        let fnSw = (function << 4) | Self.swID
        var report = [Self.reportLong, index, feature, fnSw] + params
        report += Array(repeating: 0, count: max(0, 20 - report.count))
        pending = nil
        waitMatch = { r in
            guard r.count >= 4, r[1] == index else { return false }
            if r[2] == feature && r[3] == fnSw { return true }               // risposta
            if r[2] == 0xFF && r[3] == feature && r[4] == fnSw { return true } // errore HID++ 2.0
            if r[0] == Self.reportShort && r[2] == 0x8F { return true }        // errore HID++ 1.0 (offline)
            return false
        }
        let rc = report.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(hid, kIOHIDReportTypeOutput, CFIndex(Self.reportLong), $0.baseAddress!, $0.count)
        }
        guard rc == kIOReturnSuccess else { waitMatch = nil; return nil }
        let deadline = Date().addingTimeInterval(timeout)
        while pending == nil && Date() < deadline {
            CFRunLoopRunInMode(.defaultMode, 0.02, true)
        }
        waitMatch = nil
        guard let r = pending, r[2] == feature else { return nil }
        return Array(r.dropFirst(4))
    }

    private func featureIndex(_ hid: IOHIDDevice, index: UInt8, id: UInt16) -> UInt8? {
        guard let r = request(hid, index: index, feature: 0x00, function: 0,
                              params: [UInt8(id >> 8), UInt8(id & 0xFF)]),
              r[0] != 0 else { return nil }
        return r[0]
    }

    // MARK: - Dispositivo

    private func probe(_ hid: IOHIDDevice, receiver: String, index: UInt8) -> LogiDevice? {
        // Ping (root fn 1): risponde solo se il dispositivo è accoppiato e acceso.
        pending = nil
        // Un dispositivo in standby può impiegare qualche secondo a svegliarsi.
        guard request(hid, index: index, feature: 0x00, function: 1, params: [0, 0, 0xAA], timeout: 3.0) != nil else {
            return nil
        }
        var name = "Dispositivo \(index)"
        var kind = LogiDevice.Kind.other
        if let fi = featureIndex(hid, index: index, id: 0x0005) {
            if let c = request(hid, index: index, feature: fi, function: 0) {
                let len = Int(c[0])
                var chars: [UInt8] = []
                while chars.count < len,
                      let part = request(hid, index: index, feature: fi, function: 1, params: [UInt8(chars.count)]) {
                    chars += part.prefix(len - chars.count)
                    if part.allSatisfy({ $0 == 0 }) { break }
                }
                if let s = String(bytes: chars, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters.union(.whitespaces)), !s.isEmpty {
                    name = s
                }
            }
            if let t = request(hid, index: index, feature: fi, function: 2) {
                switch t[0] {
                case 0, 1: kind = .keyboard
                case 3: kind = .mouse
                case 4: kind = .touchpad
                case 5: kind = .trackball
                default: kind = .other
                }
            }
        }
        var percent: Int?
        var charging = false
        if let fi = featureIndex(hid, index: index, id: 0x1004),
           let r = request(hid, index: index, feature: fi, function: 1) {
            // Unified Battery: [soc%, livello, stato ricarica, alimentazione esterna]
            percent = Int(r[0])
            if percent == 0 { // alcuni dispositivi riportano solo il livello
                switch r[1] {
                case let l where l & 8 != 0: percent = 100
                case let l where l & 4 != 0: percent = 50
                case let l where l & 2 != 0: percent = 20
                case let l where l & 1 != 0: percent = 5
                default: percent = nil
                }
            }
            charging = r[2] == 1 || r[2] == 2
        } else if let fi = featureIndex(hid, index: index, id: 0x1000),
                  let r = request(hid, index: index, feature: fi, function: 0) {
            percent = Int(r[0])
            charging = (1...3).contains(r[2])
        } else if let fi = featureIndex(hid, index: index, id: 0x1001),
                  let r = request(hid, index: index, feature: fi, function: 0) {
            let mv = Int(r[0]) << 8 | Int(r[1])
            percent = Self.percentFromVoltage(mv)
            charging = r[2] & 0x80 != 0
        }
        return LogiDevice(receiver: receiver, index: Int(index), name: name, kind: kind,
                          percent: percent, charging: charging, online: true, lastSeen: Date())
    }

    private static func percentFromVoltage(_ mv: Int) -> Int {
        let table: [(Int, Int)] = [(4186, 100), (4067, 90), (3989, 80), (3922, 70), (3859, 60),
                                   (3811, 50), (3778, 40), (3751, 30), (3717, 20), (3671, 10), (3500, 0)]
        for (v, p) in table where mv >= v { return p }
        return 0
    }
}
