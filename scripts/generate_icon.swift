import AppKit
import CoreGraphics
import Foundation

// Generates a crisp 1024x1024 macOS app icon (rounded squircle with vibrant gradient + sparkles symbol).
let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
let size = CGSize(width: 1024, height: 1024)

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size.width),
    pixelsHigh: Int(size.height),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to create bitmap context\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
let nsContext = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current = nsContext
let ctx = nsContext!.cgContext

// macOS icon safe inset & rounded squircle
let rect = CGRect(x: 92, y: 92, width: 840, height: 840)
let cornerRadius: CGFloat = 196
let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 42, color: NSColor(calibratedRed: 0.10, green: 0.04, blue: 0.22, alpha: 0.55).cgColor)
ctx.addPath(path)
ctx.setFillColor(NSColor(calibratedRed: 0.14, green: 0.08, blue: 0.28, alpha: 1.0).cgColor)
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(path)
ctx.clip()

// Vibrant gradient background
let colors = [
    NSColor(calibratedRed: 0.96, green: 0.26, blue: 0.62, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.56, green: 0.22, blue: 0.96, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.14, green: 0.68, blue: 0.98, alpha: 1.0).cgColor
] as CFArray
let colorSpace = CGColorSpaceCreateDeviceRGB()
let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.52, 1.0])!
ctx.drawLinearGradient(
    gradient,
    start: CGPoint(x: rect.minX, y: rect.maxY),
    end: CGPoint(x: rect.maxX, y: rect.minY),
    options: []
)

// Soft inner glow orb
let glowColors = [
    NSColor.white.withAlphaComponent(0.32).cgColor,
    NSColor.white.withAlphaComponent(0.0).cgColor
] as CFArray
let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
ctx.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: 340, y: 740),
    startRadius: 20,
    endCenter: CGPoint(x: 340, y: 740),
    endRadius: 520,
    options: []
)

// Draw SF Symbol "sparkles" centered in crisp white
if let symbol = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil) {
    let config = NSImage.SymbolConfiguration(pointSize: 380, weight: .semibold)
        .applying(.init(paletteColors: [.white]))
    let configured = symbol.withSymbolConfiguration(config) ?? symbol
    let drawRect = CGRect(x: 242, y: 242, width: 540, height: 540)
    configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
}

ctx.restoreGState()

// Subtle specular border
ctx.addPath(path)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
ctx.setLineWidth(6)
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

do {
    try pngData.write(to: URL(fileURLWithPath: outputPath))
    print("Generated icon at \(outputPath)")
} catch {
    fputs("Failed to write PNG: \(error)\n", stderr)
    exit(1)
}
