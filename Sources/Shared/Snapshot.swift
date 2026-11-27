import Foundation

/// Stato batteria di un dispositivo Logitech collegato a un ricevitore Bolt/Unifying.
public struct LogiDevice: Codable, Hashable, Identifiable {
    public enum Kind: String, Codable { case keyboard, mouse, trackball, touchpad, other }
    public var id: String { "\(receiver)-\(index)" }
    public var receiver: String
    public var index: Int
    public var name: String
    public var kind: Kind
    public var percent: Int?
    public var charging: Bool
    public var online: Bool
    public var lastSeen: Date?
}

public struct BatterySnapshot: Codable {
    public var date: Date
    public var devices: [LogiDevice]
    public init(date: Date, devices: [LogiDevice]) { self.date = date; self.devices = devices }
}

public enum SnapshotStore {
    public static let appGroup = "9F246H82T6.it.censi.LogiBattery"

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("battery.json")
    }

    public static func load() -> BatterySnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(BatterySnapshot.self, from: data)
    }

    public static func save(_ s: BatterySnapshot) {
        guard let url else { return }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? enc.encode(s).write(to: url, options: .atomic)
    }
}

public extension LogiDevice {
    var symbol: String {
        switch kind {
        case .keyboard: return "keyboard.fill"
        case .mouse, .trackball: return "computermouse.fill"
        case .touchpad: return "rectangle.and.hand.point.up.left.fill"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }
    /// Come è collegato: "Bluetooth", "Bolt", "Unifying"…
    var connection: String { receiver.hasPrefix("BT") ? "Bluetooth" : receiver }
    var connectionSymbol: String {
        receiver.hasPrefix("BT") ? "antenna.radiowaves.left.and.right" : "cable.connector.horizontal"
    }
    /// Nome breve per spazi stretti: "MX Master 4" -> "Master 4".
    var shortName: String {
        name.replacingOccurrences(of: "MX ", with: "").replacingOccurrences(of: "Logitech ", with: "")
    }
}

public extension Array where Element == LogiDevice {
    /// Connessi prima, dal più scarico al più carico; poi quelli spenti.
    mutating func sortByBattery() {
        sort { a, b in
            if a.online != b.online { return a.online }
            let pa = a.percent ?? 101, pb = b.percent ?? 101
            return pa != pb ? pa < pb : a.name < b.name
        }
    }
    func sortedByBattery() -> [LogiDevice] { var c = self; c.sortByBattery(); return c }
}
