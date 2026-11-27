import SwiftUI
import AppKit
import IOKit.hid
import ServiceManagement
import WidgetKit

@main
struct LogiBatteryApp: App {
    @StateObject private var model = BatteryModel()
    @StateObject private var updater = Updater()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model, updater: updater)
        } label: {
            model.menuBarLabel
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Modello

@MainActor
final class BatteryModel: ObservableObject {
    @Published var devices: [LogiDevice] = []
    @Published var lastUpdate: Date?
    @Published var refreshing = false
    @AppStorage("showNames") var showNames = false
    @AppStorage("interval") var intervalMinutes = 5 { didSet { scheduleTimer() } }

    private var timer: Timer?
    private var hotplug: IOHIDManager?
    private var lastWidgetPayload: [LogiDevice] = []

    init() {
        if let snap = SnapshotStore.load() {
            devices = snap.devices.map { var d = $0; d.online = false; return d }
            lastUpdate = snap.date
        }
        scheduleTimer()
        watchHotplug()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                self?.refresh()
            }
        }
        refresh()
    }

    /// Etichetta nella barra dei menu: icona + percentuale per ogni dispositivo connesso.
    /// Etichetta nella barra dei menu: solo il dispositivo connesso più scarico.
    var menuBarLabel: Image {
        guard let d = devices.filter({ $0.online && $0.percent != nil })
                .min(by: { $0.percent! < $1.percent! }) else {
            return Image(systemName: "computermouse")
        }
        // MenuBarExtra mostra bene solo una Image: disegno icona + testo in un'immagine template.
        let content = HStack(spacing: 3) {
            Image(systemName: d.charging ? "bolt.fill" : d.symbol)
            Text(self.showNames ? "\(d.shortName) \(d.percent!)%" : "\(d.percent!)%").monospacedDigit()
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.black)
        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let ns = renderer.nsImage else { return Image(systemName: "computermouse") }
        ns.isTemplate = true
        return Image(nsImage: ns)
    }

    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        let previous = devices
        Thread.detachNewThread {
            let fresh = HIDPPReader().readAll()
            Task { @MainActor in self.apply(fresh, previous: previous) }
        }
    }

    private func apply(_ fresh: [LogiDevice], previous: [LogiDevice]) {
        refreshing = false
        var merged: [LogiDevice] = []
        for var d in fresh {
            // Spento: tieni l'ultima percentuale letta.
            if !d.online, let old = previous.first(where: { $0.id == d.id || $0.name == d.name }) {
                d.percent = old.percent
                d.lastSeen = old.lastSeen
            }
            merged.append(d)
        }
        // Dispositivi Bluetooth scollegati spariscono dall'elenco HID: mantienili come offline.
        for old in previous where !merged.contains(where: { $0.id == old.id || $0.name == old.name }) {
            var d = old; d.online = false; d.charging = false
            merged.append(d)
        }
        merged.sortByBattery()
        devices = merged
        lastUpdate = Date()
        SnapshotStore.save(BatterySnapshot(date: Date(), devices: merged))
        if merged != lastWidgetPayload {
            lastWidgetPayload = merged
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func forget(_ d: LogiDevice) {
        devices.removeAll { $0.id == d.id }
        SnapshotStore.save(BatterySnapshot(date: lastUpdate ?? Date(), devices: devices))
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(max(1, intervalMinutes) * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// Aggiorna quando un ricevitore o un dispositivo Bluetooth Logitech si collega/scollega.
    private func watchHotplug() {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: 0x046D] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let cb: IOHIDDeviceCallback = { ctx, _, _, _ in
            guard let ctx else { return }
            let me = Unmanaged<BatteryModel>.fromOpaque(ctx).takeUnretainedValue()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                me.refresh()
            }
        }
        IOHIDManagerRegisterDeviceMatchingCallback(m, cb, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, cb, ctx)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        hotplug = m
    }
}

// MARK: - Menu

struct MenuContent: View {
    @ObservedObject var model: BatteryModel
    @ObservedObject var updater: Updater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Batterie Logitech").font(.headline)
                Spacer()
                if model.refreshing { ProgressView().controlSize(.small) }
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(model.refreshing).help("Aggiorna ora")
            }
            if model.devices.isEmpty {
                Text(model.refreshing ? "Ricerca dispositivi…" : "Nessun dispositivo trovato.\nAccendi il mouse o la tastiera e premi Aggiorna.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(model.devices) { d in
                DeviceRow(device: d)
                    .contextMenu { Button("Rimuovi dall'elenco") { model.forget(d) } }
            }
            if let date = model.lastUpdate {
                Text("Aggiornato \(date.formatted(.relative(presentation: .named)))").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Toggle("Mostra nomi nella barra", isOn: $model.showNames)
            Toggle("Apri al login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                    catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            Picker("Aggiorna ogni", selection: $model.intervalMinutes) {
                Text("1 min").tag(1); Text("5 min").tag(5); Text("15 min").tag(15); Text("30 min").tag(30)
            }
            Divider()
            UpdateSection(updater: updater)
            Divider()
            HStack {
                Button("Esci") { NSApp.terminate(nil) }.keyboardShortcut("q")
                Button("Crediti…") { AboutWindow.show() }
                Spacer()
                Text("v\(updater.currentVersion)").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .toggleStyle(.checkbox)
        .padding(14)
        .frame(width: 280)
    }
}

struct UpdateSection: View {
    @ObservedObject var updater: Updater
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch updater.state {
            case .available(let v):
                HStack {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
                    Text("Disponibile la versione \(v)").font(.callout.weight(.medium))
                }
                HStack {
                    Button("Installa e riavvia") { Task { await updater.install() } }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    Button("Novità") { updater.openReleasePage() }.controlSize(.small)
                }
            case .installing:
                HStack { ProgressView().controlSize(.small); Text("Installazione aggiornamento…").font(.callout) }
            default:
                HStack {
                    Button("Cerca aggiornamenti") { Task { await updater.check() } }
                        .disabled(updater.state == .checking)
                    if updater.state == .checking { ProgressView().controlSize(.small) }
                }
                if updater.state == .upToDate {
                    Text("Hai già l'ultima versione.").font(.caption).foregroundStyle(.secondary)
                } else if case .failed(let msg) = updater.state {
                    Text("Errore: \(msg)").font(.caption).foregroundStyle(.red)
                }
            }
            Toggle("Controlla automaticamente", isOn: $updater.autoCheck)
        }
    }
}

struct DeviceRow: View {
    let device: LogiDevice
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.symbol).frame(width: 22).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(device.name).lineLimit(1)
                    ConnectionBadge(device: device)
                    Spacer()
                    if device.charging { Image(systemName: "bolt.fill").foregroundStyle(.yellow) }
                    Text(device.percent.map { "\($0)%" } ?? "—").monospacedDigit().foregroundStyle(device.online ? .primary : .secondary)
                }
                ProgressView(value: Double(device.percent ?? 0), total: 100)
                    .tint(batteryColor(device.percent))
                    .opacity(device.online ? 1 : 0.4)
                Text(statusText).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
    private var statusText: String {
        if device.online { return device.charging ? "In carica" : "Connesso" }
        if let seen = device.lastSeen {
            return "Spento · visto \(seen.formatted(.relative(presentation: .named)))"
        }
        return "Spento"
    }
}

struct ConnectionBadge: View {
    let device: LogiDevice
    var body: some View {
        Label(device.connection, systemImage: device.connectionSymbol)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(.quaternary, in: Capsule())
            .foregroundStyle(.secondary)
            .help("Connesso tramite \(device.connection)")
    }
}

func batteryColor(_ p: Int?) -> Color {
    guard let p else { return .gray }
    return p <= 10 ? .red : p <= 25 ? .orange : .green
}
