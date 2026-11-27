import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: BatterySnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .sample) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: context.isPreview ? (SnapshotStore.load() ?? .sample) : SnapshotStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // L'app nella barra dei menu ricarica il widget ad ogni cambiamento;
        // questo è solo un ripiego.
        let entry = Entry(date: .now, snapshot: SnapshotStore.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
}

extension BatterySnapshot {
    static let sample = BatterySnapshot(date: .now, devices: [
        LogiDevice(receiver: "Bolt", index: 1, name: "MX Master 4", kind: .mouse, percent: 72, charging: false, online: true),
        LogiDevice(receiver: "Bolt", index: 2, name: "MX Keys", kind: .keyboard, percent: 45, charging: false, online: true),
        LogiDevice(receiver: "BT-sample", index: 255, name: "MX Anywhere 3", kind: .mouse, percent: 18, charging: true, online: true),
    ])
}

private func color(_ p: Int?) -> Color {
    guard let p else { return .gray }
    return p <= 10 ? .red : p <= 25 ? .orange : .green
}

struct Ring: View {
    let device: LogiDevice
    var size: CGFloat = 52
    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 6)
            Circle()
                .trim(from: 0, to: CGFloat(device.percent ?? 0) / 100)
                .stroke(color(device.percent), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            Image(systemName: device.charging ? "bolt.fill" : device.symbol)
                .font(.system(size: size * 0.34))
                .foregroundStyle(device.charging ? .yellow : .primary)
        }
        .frame(width: size, height: size)
        .opacity(device.online ? 1 : 0.45)
    }
}

struct SmallView: View {
    let devices: [LogiDevice]

    var body: some View {
        let shown = Array(devices.prefix(4))
        // Pochi dispositivi → righe più grandi che riempiono il widget.
        let big = shown.count <= 2
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, d in
                if i > 0 { Spacer(minLength: 4) }
                Row(device: d, big: big, compact: shown.count >= 4)
            }
            if shown.count <= 2 { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    struct Row: View {
        let device: LogiDevice
        let big: Bool
        let compact: Bool
        var body: some View {
            let d = device
            VStack(alignment: .leading, spacing: big ? 5 : 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: d.charging ? "bolt.fill" : d.symbol)
                        .font(big ? .title3 : .callout)
                        .foregroundStyle(d.charging ? .yellow : .secondary)
                        .frame(width: big ? 22 : 18)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(d.shortName)
                            .font(big ? .headline : .subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if !compact {
                            Label(d.connection, systemImage: d.connectionSymbol)
                                .font(.system(size: big ? 10 : 9))
                                .foregroundStyle(.secondary)
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    Spacer(minLength: 2)
                    Text(d.percent.map { "\($0)%" } ?? "—")
                        .font(big ? .title2.bold() : .headline)
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(color(d.percent))
                            .frame(width: g.size.width * CGFloat(d.percent ?? 0) / 100)
                            .widgetAccentable()
                    }
                }
                .frame(height: big ? 8 : 6)
            }
            .opacity(d.online ? 1 : 0.45)
        }
    }
}

struct MediumView: View {
    let devices: [LogiDevice]
    var body: some View {
        let shown = Array(devices.prefix(4))
        HStack(alignment: .center, spacing: 0) {
            ForEach(shown) { d in
                VStack(spacing: 5) {
                    Ring(device: d, size: shown.count <= 3 ? 66 : 56)
                    Text(d.percent.map { "\($0)%" } ?? "—").font(.title3.bold()).monospacedDigit()
                    Text(d.shortName).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                    Label(d.connection, systemImage: d.connectionSymbol)
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct WidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry
    var body: some View {
        Group {
            if let devices = entry.snapshot?.devices.sortedByBattery(), !devices.isEmpty {
                if family == .systemSmall { SmallView(devices: devices) } else { MediumView(devices: devices) }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "computermouse").font(.title2)
                    Text("Apri Logi Battery").font(.caption).multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct LogiBatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LogiBattery", provider: Provider()) { WidgetView(entry: $0) }
            .configurationDisplayName("Batterie Logitech")
            .description("Percentuale di batteria di mouse e tastiere Logitech.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
