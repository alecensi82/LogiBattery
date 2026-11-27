import SwiftUI
import AppKit

/// Finestra "Crediti" aperta dal menu.
@MainActor
enum AboutWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: AboutView()))
            w.title = "Crediti"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct AboutView: View {
    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "Versione \(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 96, height: 96)
            Text("Logi Battery").font(.title2.bold())
            Text(version).font(.caption).foregroundStyle(.secondary)

            Divider().padding(.vertical, 4)

            Text("Ideata e realizzata da").font(.callout).foregroundStyle(.secondary)
            Text("Alessandro Censi").font(.headline)
            Link("alessandrocensi.it", destination: URL(string: "https://www.alessandrocensi.it")!)
                .font(.callout)

            Divider().padding(.vertical, 4)

            Link("Codice e aggiornamenti su GitHub", destination: URL(string: "https://github.com/\(Updater.repo)")!)
                .font(.caption)
            Text("Logitech, MX, Logi Bolt e Unifying sono marchi di Logitech.\nQuesta app non è affiliata a Logitech.")
                .font(.caption2).foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 30).padding(.top, 10).padding(.bottom, 24)
        .frame(width: 320)
    }
}
