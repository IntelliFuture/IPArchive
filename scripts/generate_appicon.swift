#!/usr/bin/env swift

import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

private enum CompositionVariant: String, CaseIterable {
    case a
    case b
    case c
}

private enum GenerationMode {
    case appIcon
    case previews(variants: [CompositionVariant], outputDirectory: URL)
}

private struct Options {
    let mode: GenerationMode
}

private struct AppIconSlot {
    let pointSize: Int
    let scale: Int
    let filename: String

    var pixelSize: Int { pointSize * scale }
}

private enum GeneratorError: LocalizedError {
    case invalidArguments(String)

    var errorDescription: String? {
        switch self {
        case .invalidArguments(let message): message
        }
    }
}

private let previewSizes = [1_024, 128, 32, 16]
private let canvasSize: CGFloat = 1_024
private let selectedAppIconVariant: CompositionVariant = .b
private let appIconSlots = [
    AppIconSlot(pointSize: 16, scale: 1, filename: "icon_16x16.png"),
    AppIconSlot(pointSize: 16, scale: 2, filename: "icon_16x16@2x.png"),
    AppIconSlot(pointSize: 32, scale: 1, filename: "icon_32x32.png"),
    AppIconSlot(pointSize: 32, scale: 2, filename: "icon_32x32@2x.png"),
    AppIconSlot(pointSize: 128, scale: 1, filename: "icon_128x128.png"),
    AppIconSlot(pointSize: 128, scale: 2, filename: "icon_128x128@2x.png"),
    AppIconSlot(pointSize: 256, scale: 1, filename: "icon_256x256.png"),
    AppIconSlot(pointSize: 256, scale: 2, filename: "icon_256x256@2x.png"),
    AppIconSlot(pointSize: 512, scale: 1, filename: "icon_512x512.png"),
    AppIconSlot(pointSize: 512, scale: 2, filename: "icon_512x512@2x.png")
]

private func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: red, green: green, blue: blue, alpha: alpha)
}

private func signedPower(_ value: Double, exponent: Double) -> CGFloat {
    let magnitude = pow(abs(value), exponent)
    return CGFloat(value < 0 ? -magnitude : magnitude)
}

/// A sampled superellipse gives the tile a continuous-corner macOS silhouette.
private func superellipse(in rect: CGRect, exponent: Double = 4.8) -> CGPath {
    let path = CGMutablePath()
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let radiusX = rect.width / 2
    let radiusY = rect.height / 2
    let power = 2 / exponent
    let segmentCount = 192

    for index in 0...segmentCount {
        let angle = (Double(index) / Double(segmentCount)) * 2 * Double.pi
        let point = CGPoint(
            x: center.x + radiusX * signedPower(cos(angle), exponent: power),
            y: center.y + radiusY * signedPower(sin(angle), exponent: power)
        )
        index == 0 ? path.move(to: point) : path.addLine(to: point)
    }

    path.closeSubpath()
    return path
}

private func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

private func downArrowPath(
    centerX: CGFloat = 512,
    topY: CGFloat,
    shaftWidth: CGFloat,
    headTopY: CGFloat,
    headWidth: CGFloat,
    tipY: CGFloat
) -> CGPath {
    let leftShaft = centerX - shaftWidth / 2
    let rightShaft = centerX + shaftWidth / 2
    let leftHead = centerX - headWidth / 2
    let rightHead = centerX + headWidth / 2
    let capRadius = min(shaftWidth * 0.22, 26)
    let path = CGMutablePath()

    path.move(to: CGPoint(x: leftShaft, y: topY - capRadius))
    path.addQuadCurve(
        to: CGPoint(x: leftShaft + capRadius, y: topY),
        control: CGPoint(x: leftShaft, y: topY)
    )
    path.addLine(to: CGPoint(x: rightShaft - capRadius, y: topY))
    path.addQuadCurve(
        to: CGPoint(x: rightShaft, y: topY - capRadius),
        control: CGPoint(x: rightShaft, y: topY)
    )
    path.addLine(to: CGPoint(x: rightShaft, y: headTopY))
    path.addLine(to: CGPoint(x: rightHead, y: headTopY))
    path.addLine(to: CGPoint(x: centerX, y: tipY))
    path.addLine(to: CGPoint(x: leftHead, y: headTopY))
    path.addLine(to: CGPoint(x: leftShaft, y: headTopY))
    path.closeSubpath()
    return path
}

private func archiveBinPath(topY: CGFloat, bottomY: CGFloat, topWidth: CGFloat, bottomWidth: CGFloat) -> CGPath {
    let topLeft = 512 - topWidth / 2
    let topRight = 512 + topWidth / 2
    let bottomLeft = 512 - bottomWidth / 2
    let bottomRight = 512 + bottomWidth / 2
    let path = CGMutablePath()

    path.move(to: CGPoint(x: topLeft + 34, y: topY))
    path.addQuadCurve(to: CGPoint(x: topLeft, y: topY - 34), control: CGPoint(x: topLeft, y: topY))
    path.addLine(to: CGPoint(x: bottomLeft + 16, y: bottomY + 34))
    path.addQuadCurve(to: CGPoint(x: bottomLeft + 50, y: bottomY), control: CGPoint(x: bottomLeft + 16, y: bottomY))
    path.addLine(to: CGPoint(x: bottomRight - 50, y: bottomY))
    path.addQuadCurve(to: CGPoint(x: bottomRight - 16, y: bottomY + 34), control: CGPoint(x: bottomRight - 16, y: bottomY))
    path.addLine(to: CGPoint(x: topRight, y: topY - 34))
    path.addQuadCurve(to: CGPoint(x: topRight - 34, y: topY), control: CGPoint(x: topRight, y: topY))
    path.closeSubpath()
    return path
}

private func negativeSpaceBoxPath(compact: Bool) -> CGPath {
    let left: CGFloat = compact ? 300 : 292
    let right: CGFloat = compact ? 724 : 732
    let top: CGFloat = compact ? 716 : 724
    let bottom: CGFloat = compact ? 280 : 272
    let shoulderY: CGFloat = compact ? 638 : 630
    let inset: CGFloat = compact ? 30 : 38
    let path = CGMutablePath()

    path.move(to: CGPoint(x: left + 44, y: top))
    path.addLine(to: CGPoint(x: right - 44, y: top))
    path.addQuadCurve(to: CGPoint(x: right, y: top - 44), control: CGPoint(x: right, y: top))
    path.addLine(to: CGPoint(x: right, y: shoulderY + 26))
    path.addQuadCurve(to: CGPoint(x: right - 26, y: shoulderY), control: CGPoint(x: right, y: shoulderY))
    path.addLine(to: CGPoint(x: right - inset, y: bottom + 50))
    path.addQuadCurve(to: CGPoint(x: right - inset - 50, y: bottom), control: CGPoint(x: right - inset, y: bottom))
    path.addLine(to: CGPoint(x: left + inset + 50, y: bottom))
    path.addQuadCurve(to: CGPoint(x: left + inset, y: bottom + 50), control: CGPoint(x: left + inset, y: bottom))
    path.addLine(to: CGPoint(x: left + 26, y: shoulderY))
    path.addQuadCurve(to: CGPoint(x: left, y: shoulderY + 26), control: CGPoint(x: left, y: shoulderY))
    path.addLine(to: CGPoint(x: left, y: top - 44))
    path.addQuadCurve(to: CGPoint(x: left + 44, y: top), control: CGPoint(x: left, y: top))
    path.closeSubpath()
    return path
}

private func drawBottomShadow(in context: CGContext, pixelSize: Int) {
    guard pixelSize >= 128 else { return }
    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -8),
        blur: 30,
        color: color(0.06, 0.03, 0.16, 0.12)
    )
    context.setFillColor(color(0.06, 0.03, 0.16, 0.07))
    context.fillEllipse(in: CGRect(x: 250, y: 110, width: 524, height: 18))
    context.restoreGState()
}

private func drawTile(in context: CGContext, pixelSize: Int) {
    let tileRect = CGRect(x: 100, y: 116, width: 824, height: 824)
    let tilePath = superellipse(in: tileRect)

    drawBottomShadow(in: context, pixelSize: pixelSize)

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            color(0.15, 0.17, 0.65),
            color(0.33, 0.27, 0.83),
            color(0.54, 0.23, 0.80)
        ] as CFArray,
        locations: [0, 0.52, 1]
    )!
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 188, y: 898),
        end: CGPoint(x: 870, y: 150),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    context.restoreGState()
}

private func drawSymbolShadow(in context: CGContext, path: CGPath, pixelSize: Int) {
    guard pixelSize >= 128 else { return }
    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -5),
        blur: 16,
        color: color(0.09, 0.04, 0.24, 0.15)
    )
    context.addPath(path)
    context.setFillColor(color(0.98, 0.98, 1))
    context.fillPath()
    context.restoreGState()
}

/// A: one connected glyph. The arrow wings join the open bin walls; the center stays purple.
private func drawVariantA(in context: CGContext, pixelSize: Int) {
    let compact = pixelSize <= 32
    let outer = roundedRect(
        CGRect(x: compact ? 292 : 300, y: compact ? 276 : 282, width: compact ? 440 : 424, height: compact ? 390 : 376),
        radius: compact ? 70 : 66
    )
    let inner = roundedRect(
        CGRect(x: compact ? 390 : 386, y: compact ? 374 : 368, width: compact ? 244 : 252, height: compact ? 340 : 338),
        radius: compact ? 24 : 30
    )
    let arrow = downArrowPath(
        topY: compact ? 816 : 806,
        shaftWidth: compact ? 126 : 118,
        headTopY: compact ? 666 : 658,
        headWidth: compact ? 332 : 316,
        tipY: compact ? 466 : 452
    )

    let uShape = CGMutablePath()
    uShape.addPath(outer)
    uShape.addPath(inner)

    context.addPath(uShape)
    context.setFillColor(color(0.985, 0.98, 1))
    context.drawPath(using: .eoFill)
    context.addPath(arrow)
    context.setFillColor(color(0.985, 0.98, 1))
    context.fillPath()
}

/// B: two separate elements with a 160-unit gap (2.5 physical pixels at 16px).
private func drawVariantB(in context: CGContext, pixelSize: Int) {
    let compact = pixelSize <= 32
    let arrow = downArrowPath(
        topY: compact ? 828 : 816,
        shaftWidth: compact ? 130 : 120,
        headTopY: compact ? 724 : 710,
        headWidth: compact ? 322 : 304,
        tipY: compact ? 660 : 592
    )
    let box = archiveBinPath(
        topY: compact ? 500 : 466,
        bottomY: compact ? 240 : 270,
        topWidth: compact ? 424 : 408,
        bottomWidth: compact ? 350 : 342
    )

    drawSymbolShadow(in: context, path: arrow, pixelSize: pixelSize)
    drawSymbolShadow(in: context, path: box, pixelSize: pixelSize)
    context.addPath(arrow)
    context.setFillColor(color(0.985, 0.98, 1))
    context.fillPath()
    context.addPath(box)
    context.setFillColor(color(0.985, 0.98, 1))
    context.fillPath()
}

/// C: one solid archive-bin contour with the arrow punched out as true negative space.
private func drawVariantC(in context: CGContext, pixelSize: Int) {
    let compact = pixelSize <= 32
    let box = negativeSpaceBoxPath(compact: compact)
    let arrow = downArrowPath(
        topY: compact ? 668 : 676,
        shaftWidth: compact ? 124 : 112,
        headTopY: compact ? 548 : 552,
        headWidth: compact ? 286 : 270,
        tipY: compact ? 390 : 382
    )
    let cutout = CGMutablePath()
    cutout.addPath(box)
    cutout.addPath(arrow)

    context.addPath(cutout)
    context.setFillColor(color(0.985, 0.98, 1))
    context.drawPath(using: .eoFill)
}

private func renderIcon(variant: CompositionVariant, pixelSize: Int) throws -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    guard let context = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        throw CocoaError(.fileWriteUnknown)
    }

    context.clear(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    context.scaleBy(x: CGFloat(pixelSize) / canvasSize, y: CGFloat(pixelSize) / canvasSize)
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    drawTile(in: context, pixelSize: pixelSize)

    switch variant {
    case .a: drawVariantA(in: context, pixelSize: pixelSize)
    case .b: drawVariantB(in: context, pixelSize: pixelSize)
    case .c: drawVariantC(in: context, pixelSize: pixelSize)
    }

    guard let image = context.makeImage() else {
        throw CocoaError(.fileWriteUnknown)
    }
    return image
}

private func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw CocoaError(.fileWriteUnknown)
    }
}

private func usage() -> String {
    """
    Usage:
      swift scripts/generate_appicon.swift [--appicon]
      swift scripts/generate_appicon.swift --variant a|b|c|all [--output-dir PATH]

    With no arguments, regenerates the selected B design in the formal appiconset.
    Preview mode defaults to all variants and ./icon-previews when a preview option is used.
    """
}

private func parseOptions() throws -> Options {
    var selected = CompositionVariant.allCases
    var outputDirectory = URL(
        fileURLWithPath: FileManager.default.currentDirectoryPath,
        isDirectory: true
    ).appendingPathComponent("icon-previews", isDirectory: true)
    let arguments = Array(CommandLine.arguments.dropFirst())
    var requestedAppIcon = false
    var requestedPreviews = false
    var index = 0

    while index < arguments.count {
        switch arguments[index] {
        case "--appicon":
            requestedAppIcon = true
            index += 1
        case "--variant":
            requestedPreviews = true
            guard index + 1 < arguments.count else {
                throw GeneratorError.invalidArguments("--variant requires a, b, c, or all")
            }
            let value = arguments[index + 1].lowercased()
            if value == "all" {
                selected = CompositionVariant.allCases
            } else if let variant = CompositionVariant(rawValue: value) {
                selected = [variant]
            } else {
                throw GeneratorError.invalidArguments("Unknown variant: \(value)")
            }
            index += 2
        case "--output-dir":
            requestedPreviews = true
            guard index + 1 < arguments.count else {
                throw GeneratorError.invalidArguments("--output-dir requires a path")
            }
            outputDirectory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
            index += 2
        case "--help", "-h":
            print(usage())
            exit(EXIT_SUCCESS)
        default:
            throw GeneratorError.invalidArguments("Unknown argument: \(arguments[index])")
        }
    }

    guard !(requestedAppIcon && requestedPreviews) else {
        throw GeneratorError.invalidArguments("--appicon cannot be combined with preview options")
    }

    if requestedPreviews {
        return Options(mode: .previews(
            variants: selected,
            outputDirectory: outputDirectory.standardizedFileURL
        ))
    }
    return Options(mode: .appIcon)
}

private func generatePreviews(variants: [CompositionVariant], outputDirectory: URL) throws {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

    for variant in variants {
        for pixelSize in previewSizes {
            let filename = "iconv2_\(variant.rawValue)_\(pixelSize).png"
            let image = try renderIcon(variant: variant, pixelSize: pixelSize)
            try writePNG(image, to: outputDirectory.appendingPathComponent(filename))
            print("Generated \(filename) (\(pixelSize)x\(pixelSize))")
        }
    }
}

private func writeJSON(_ value: Any, to url: URL) throws {
    let data = try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: url, options: .atomic)
}

private func generateAppIcon() throws {
    let scriptURL = URL(fileURLWithPath: #filePath)
    let repositoryRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
    let catalogURL = repositoryRoot
        .appendingPathComponent("Sources/IPAHelper/Assets.xcassets", isDirectory: true)
    let appIconURL = catalogURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
    try FileManager.default.createDirectory(at: appIconURL, withIntermediateDirectories: true)

    try writeJSON(
        ["info": ["author": "xcode", "version": 1]],
        to: catalogURL.appendingPathComponent("Contents.json")
    )

    let images = appIconSlots.map { slot in
        [
            "filename": slot.filename,
            "idiom": "mac",
            "scale": "\(slot.scale)x",
            "size": "\(slot.pointSize)x\(slot.pointSize)"
        ]
    }
    try writeJSON(
        ["images": images, "info": ["author": "xcode", "version": 1]],
        to: appIconURL.appendingPathComponent("Contents.json")
    )

    for slot in appIconSlots {
        let image = try renderIcon(variant: selectedAppIconVariant, pixelSize: slot.pixelSize)
        try writePNG(image, to: appIconURL.appendingPathComponent(slot.filename))
        print("Generated \(slot.filename) (\(slot.pixelSize)x\(slot.pixelSize), variant B)")
    }
}

private func generate(options: Options) throws {
    switch options.mode {
    case .appIcon:
        try generateAppIcon()
    case .previews(let variants, let outputDirectory):
        try generatePreviews(variants: variants, outputDirectory: outputDirectory)
    }
}

do {
    try generate(options: parseOptions())
} catch {
    let message = "Error: \(error.localizedDescription)\n\(usage())\n"
    FileHandle.standardError.write(Data(message.utf8))
    exit(EXIT_FAILURE)
}
