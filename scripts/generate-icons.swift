import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

private func srgbColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: srgb, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

private enum Palette {
    static let nightInkTop = srgbColor(37, 42, 45)       // #252A2D
    static let nightInkBottom = srgbColor(22, 24, 26)    // #16181A
    static let nightInkFlat = srgbColor(30, 34, 36)      // #1E2224
    static let nightInkBorder = srgbColor(51, 57, 62)    // #33393E
    static let warmPaper = srgbColor(243, 240, 234)      // #F3F0EA
    static let buteaFlame = srgbColor(255, 90, 5)        // #FF5A05
    static let pureBlack = srgbColor(0, 0, 0)
}

private func makeContext(pixelSize: Int) -> CGContext {
    let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Match SVG coordinate system: origin top-left, +Y downward.
    ctx.translateBy(x: 0, y: CGFloat(pixelSize))
    ctx.scaleBy(x: 1, y: -1)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    return ctx
}

private func encodePNG(_ image: CGImage) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to encode PNG")
    }
    return data as Data
}

private func renderAppIcon(pixelSize: Int) -> Data {
    let ctx = makeContext(pixelSize: pixelSize)
    let canvas = CGFloat(pixelSize)
    let margin: CGFloat = pixelSize >= 32 ? (canvas * 100.0 / 1024.0).rounded() : 1.0
    let tileSize = canvas - 2.0 * margin
    let tileRect = CGRect(x: margin, y: margin, width: tileSize, height: tileSize)
    let cornerRadius = tileSize * 0.225
    let squircle = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: tileRect).cgPath

    if pixelSize >= 64 {
        // Master 64x64 geometry
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()
        let gradient = CGGradient(
            colorsSpace: srgb,
            colors: [Palette.nightInkTop, Palette.nightInkBottom] as CFArray,
            locations: [0.0, 1.0]
        )!
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: tileRect.midX, y: tileRect.minY),
            end: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            options: []
        )
        ctx.restoreGState()

        let u = tileSize / 64.0
        let strokeW = 1.5 * u
        let borderRect = tileRect.insetBy(dx: strokeW * 0.5, dy: strokeW * 0.5)
        let borderRadius = max(0, cornerRadius - strokeW * 0.5)
        let borderPath = RoundedRectangle(cornerRadius: borderRadius, style: .continuous).path(in: borderRect).cgPath
        ctx.saveGState()
        ctx.addPath(borderPath)
        ctx.setStrokeColor(Palette.nightInkBorder)
        ctx.setLineWidth(strokeW)
        ctx.strokePath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: margin, y: margin)
        ctx.scaleBy(x: u, y: u)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Vertical capsule frame
        let capsule = CGPath(roundedRect: CGRect(x: 19, y: 12, width: 26, height: 40), cornerWidth: 13, cornerHeight: 13, transform: nil)
        ctx.addPath(capsule)
        ctx.setStrokeColor(Palette.warmPaper)
        ctx.setLineWidth(3.4)
        ctx.strokePath()

        // Four horizontal grille bars
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 28.5, y: 20)); ctx.addLine(to: CGPoint(x: 35.5, y: 20))
        ctx.move(to: CGPoint(x: 25.0, y: 25)); ctx.addLine(to: CGPoint(x: 39.0, y: 25))
        ctx.move(to: CGPoint(x: 26.5, y: 30)); ctx.addLine(to: CGPoint(x: 37.5, y: 30))
        ctx.move(to: CGPoint(x: 28.5, y: 35)); ctx.addLine(to: CGPoint(x: 35.5, y: 35))
        ctx.setLineWidth(2.8)
        ctx.strokePath()

        // Single Flame Spark LED
        ctx.setFillColor(Palette.buteaFlame)
        ctx.fillEllipse(in: CGRect(x: 32 - 3.6, y: 43.2 - 3.6, width: 7.2, height: 7.2))
        ctx.restoreGState()
    } else {
        // Micro 16x16 subtraction geometry
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.setFillColor(Palette.nightInkFlat)
        ctx.fillPath()
        ctx.restoreGState()

        let u = tileSize / 16.0
        ctx.saveGState()
        ctx.translateBy(x: margin, y: margin)
        ctx.scaleBy(x: u, y: u)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let capsule = CGPath(roundedRect: CGRect(x: 4.5, y: 2.2, width: 7.0, height: 11.6), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        ctx.addPath(capsule)
        ctx.setStrokeColor(Palette.warmPaper)
        ctx.setLineWidth(1.4)
        ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: 6.8, y: 5.5)); ctx.addLine(to: CGPoint(x: 9.2, y: 5.5))
        ctx.move(to: CGPoint(x: 6.4, y: 7.7)); ctx.addLine(to: CGPoint(x: 9.6, y: 7.7))
        ctx.setLineWidth(1.35)
        ctx.strokePath()

        ctx.setFillColor(Palette.buteaFlame)
        ctx.fillEllipse(in: CGRect(x: 8.0 - 1.35, y: 10.7 - 1.35, width: 2.7, height: 2.7))
        ctx.restoreGState()
    }

    return encodePNG(ctx.makeImage()!)
}

private func renderMenuBarTemplate(pixelSize: Int) -> Data {
    let ctx = makeContext(pixelSize: pixelSize)
    let scale = CGFloat(pixelSize) / 18.0
    ctx.scaleBy(x: scale, y: scale)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(Palette.pureBlack)
    ctx.setFillColor(Palette.pureBlack)

    let capsule = CGPath(roundedRect: CGRect(x: 4.75, y: 2.0, width: 8.5, height: 14.0), cornerWidth: 4.25, cornerHeight: 4.25, transform: nil)
    ctx.addPath(capsule)
    ctx.setLineWidth(1.55)
    ctx.strokePath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: 7.4, y: 5.5)); ctx.addLine(to: CGPoint(x: 10.6, y: 5.5))
    ctx.move(to: CGPoint(x: 7.0, y: 8.2)); ctx.addLine(to: CGPoint(x: 11.0, y: 8.2))
    ctx.setLineWidth(1.35)
    ctx.strokePath()

    ctx.fillEllipse(in: CGRect(x: 9.0 - 1.3, y: 12.0 - 1.3, width: 2.6, height: 2.6))
    return encodePNG(ctx.makeImage()!)
}

private func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

private func buildICNS(chunks: [(String, Int)]) -> Data {
    var cache: [Int: Data] = [:]
    var body = Data()
    for (typeCode, size) in chunks {
        let png = cache[size] ?? {
            let rendered = renderAppIcon(pixelSize: size)
            cache[size] = rendered
            return rendered
        }()
        precondition(typeCode.utf8.count == 4)
        body.append(contentsOf: typeCode.utf8)
        appendBigEndianUInt32(UInt32(8 + png.count), to: &body)
        body.append(png)
    }

    var icns = Data()
    icns.append(contentsOf: "icns".utf8)
    appendBigEndianUInt32(UInt32(8 + body.count), to: &icns)
    icns.append(body)
    return icns
}

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesURL = rootURL.appendingPathComponent("Resources", isDirectory: true)
let iconsURL = resourcesURL.appendingPathComponent("Icons", isDirectory: true)
try FileManager.default.createDirectory(at: iconsURL, withIntermediateDirectories: true)

let icnsChunks: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("icp6", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
]

let icnsData = buildICNS(chunks: icnsChunks)
let icnsURL = resourcesURL.appendingPathComponent("AppIcon.icns")
try icnsData.write(to: icnsURL)

let appIcon1024URL = iconsURL.appendingPathComponent("app-icon-1024.png")
try renderAppIcon(pixelSize: 1024).write(to: appIcon1024URL)

for (name, px) in [
    ("menubarTemplate.png", 18),
    ("menubarTemplate@2x.png", 36),
    ("menubarTemplate@3x.png", 54),
] {
    try renderMenuBarTemplate(pixelSize: px).write(to: iconsURL.appendingPathComponent(name))
}

print("Generated \(icnsURL.path) (\(icnsData.count) bytes)")
print("Generated \(appIcon1024URL.path) and menubarTemplate(@1x/@2x/@3x).png")
