#!/usr/bin/env swift

import AppKit
import SwiftUI

// Draws the app icon: the flat mark (site/assets/mark.svg) on a black tile, on Apple's icon grid.
// Writes the Dock's Resources/AppIcon.icns and the same picture for the app's own dialogs,
// Sources/Gizmate/Resources/logo.png, so the two can never drift apart.
//
// Usage: swift Scripts/generate-icon.swift Resources/AppIcon.icns

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count >= 2 else { fail("Usage: generate-icon.swift <output.icns>") }
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let iconset = root.appendingPathComponent(".build/AppIcon.iconset")
guard let mark = NSImage(contentsOf: root.appendingPathComponent("site/assets/mark.svg")) else { fail("No site/assets/mark.svg") }

/// Everything is in the grid's 1024 units: an 824 tile in the middle, its shadow in the margin.
func render(pixels: Int) -> Data {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                        bytesPerRow: 0, bitsPerPixel: 0),
          let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { fail("No bitmap at \(pixels) px") }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = graphics
    graphics.imageInterpolation = .high
    let context = graphics.cgContext
    let unit = CGFloat(pixels) / 1024
    context.scaleBy(x: unit, y: unit)

    func gradient(_ colors: [(CGFloat, CGFloat)], from top: CGFloat, to bottom: CGFloat) {
        let stops = colors.map { CGColor(red: $0.0, green: $0.0, blue: $0.0 + 0.012, alpha: 1) } as CFArray
        let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops, locations: colors.map(\.1))!
        context.drawLinearGradient(shade, start: CGPoint(x: 512, y: top), end: CGPoint(x: 512, y: bottom), options: [])
    }

    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = RoundedRectangle(cornerRadius: 185.4, style: .continuous).path(in: tileRect).cgPath
    context.saveGState()
    // A shadow is measured in pixels, whatever the scale.
    context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 28 * unit, color: CGColor(gray: 0, alpha: 0.3))
    context.setFillColor(gray: 0.08, alpha: 1)
    context.addPath(tile)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tile)
    context.clip()
    gradient([(0.29, 0), (0.12, 0.55), (0.04, 1)], from: tileRect.maxY, to: tileRect.minY)
    // The light along the rim: half the stroke is outside the clip.
    context.setStrokeColor(gray: 1, alpha: 0.14)
    context.setLineWidth(6)
    context.addPath(tile)
    context.strokePath()
    context.restoreGState()

    let box = CGRect(x: 232, y: 232, width: 560, height: 560)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    mark.draw(in: box)
    context.setBlendMode(.sourceIn)
    gradient([(1, 0), (0.88, 1)], from: box.maxY, to: box.minY)
    context.endTransparencyLayer()

    guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("No PNG at \(pixels) px") }
    return png
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try render(pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
try render(pixels: 512).write(to: root.appendingPathComponent("Sources/Gizmate/Resources/logo.png"))

let iconutil = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", "-o", output.path, iconset.path])
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fail("iconutil failed") }
print("Built \(output.path)")
