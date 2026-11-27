// Genera l'icona dell'app (1024 px) e tutte le misure per l'asset catalog.
// Uso: swift Scripts/make-icon.swift
import SwiftUI
import AppKit

struct Icon: View {
    var body: some View {
        ZStack {
            // Sfondo con margini della griglia icone macOS (824 px su 1024).
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.24),
                                              Color(red: 0.05, green: 0.06, blue: 0.09)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 4)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)

            // Mouse: il corpo è anche l'indicatore di carica.
            let w: CGFloat = 360, h: CGFloat = 560
            ZStack(alignment: .bottom) {
                Capsule(style: .continuous).fill(.white.opacity(0.08))
                LinearGradient(colors: [Color(red: 0.55, green: 0.95, blue: 0.45),
                                        Color(red: 0.13, green: 0.72, blue: 0.36)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: h * 0.62)
            }
            .frame(width: w, height: h)
            .clipShape(Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(.white, lineWidth: 26))
            .overlay(alignment: .top) {
                // Divisione tasti + rotella
                ZStack(alignment: .top) {
                    Rectangle().fill(.white).frame(width: 14, height: 150)
                    Capsule().fill(.white).frame(width: 40, height: 96).offset(y: 70)
                }
            }
            .overlay {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 150, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                    .offset(y: 110)
            }
            .offset(y: 10)
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func render() throws {
    let r = ImageRenderer(content: Icon())
    r.scale = 1
    guard let cg = r.cgImage else { fatalError("render fallito") }
    let rep = NSBitmapImageRep(cgImage: cg)
    let png = rep.representation(using: .png, properties: [:])!
    let dir = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try png.write(to: dir.appendingPathComponent("icon_1024.png"))
}
try MainActor.assumeIsolated { try render() }

// Misure richieste da macOS: 16, 32, 128, 256, 512 @1x e @2x.
let sizes: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [String] = []
for (pt, scale) in sizes {
    let px = pt * scale
    let name = "icon_\(pt)x\(pt)@\(scale)x.png"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
    p.arguments = ["-z", "\(px)", "\(px)", "Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png",
                   "--out", "Resources/Assets.xcassets/AppIcon.appiconset/\(name)"]
    p.standardOutput = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()
    images.append("""
        { "idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": "\(name)" }
    """)
}
let contents = "{\n  \"images\": [\n" + images.joined(separator: ",\n") + "\n  ],\n  \"info\": { \"version\": 1, \"author\": \"xcode\" }\n}\n"
try contents.write(toFile: "Resources/Assets.xcassets/AppIcon.appiconset/Contents.json", atomically: true, encoding: .utf8)
try "{ \"info\": { \"version\": 1, \"author\": \"xcode\" } }\n".write(toFile: "Resources/Assets.xcassets/Contents.json", atomically: true, encoding: .utf8)
try? FileManager.default.removeItem(atPath: "Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png")
try? FileManager.default.removeItem(atPath: "icona.png")
try? FileManager.default.copyItem(atPath: "Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png", toPath: "icona.png")
