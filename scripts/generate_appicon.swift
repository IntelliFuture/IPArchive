#!/usr/bin/env swift

import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

private struct Options {
    let previewDirectory: URL?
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

private let previewSizes = [1_024, 256, 128, 32, 16]
private let canvasSize: CGFloat = 1_024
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

private func fillWhite(_ path: CGPath, in context: CGContext) {
    context.addPath(path)
    context.setFillColor(color(0.985, 0.98, 1))
    context.fillPath()
}

/// Final symbol: a downward arrow over a square-sided archival box.
///
/// At 128px and above the lid is a separate, wider band over a vertical body.
/// At 32px both pieces grow and the gaps become exactly one and two physical pixels.
/// At 16px the lid and body overlap into one sturdy silhouette, while the arrow keeps
/// a visible 1.28px purple gap above it. No handle or label is drawn, avoiding a face.
private func drawFinalSymbol(in context: CGContext, pixelSize: Int) {
    let arrow: CGPath
    let box = CGMutablePath()

    if pixelSize <= 16 {
        arrow = downArrowPath(
            topY: 850,
            shaftWidth: 192,
            headTopY: 716,
            headWidth: 384,
            tipY: 604
        )
        box.addPath(roundedRect(CGRect(x: 306, y: 236, width: 412, height: 230), radius: 50))
        box.addPath(roundedRect(CGRect(x: 270, y: 440, width: 484, height: 82), radius: 30))
    } else if pixelSize <= 32 {
        arrow = downArrowPath(
            topY: 842,
            shaftWidth: 166,
            headTopY: 718,
            headWidth: 360,
            tipY: 612
        )
        box.addPath(roundedRect(CGRect(x: 314, y: 246, width: 396, height: 212), radius: 42))
        box.addPath(roundedRect(CGRect(x: 282, y: 490, width: 460, height: 62), radius: 24))
    } else {
        arrow = downArrowPath(
            topY: 816,
            shaftWidth: 120,
            headTopY: 710,
            headWidth: 304,
            tipY: 592
        )
        box.addPath(roundedRect(CGRect(x: 330, y: 270, width: 364, height: 174), radius: 28))
        box.addPath(roundedRect(CGRect(x: 300, y: 466, width: 424, height: 68), radius: 24))
    }

    drawSymbolShadow(in: context, path: arrow, pixelSize: pixelSize)
    drawSymbolShadow(in: context, path: box, pixelSize: pixelSize)
    fillWhite(arrow, in: context)
    fillWhite(box, in: context)
}

private func renderIcon(pixelSize: Int) throws -> CGImage {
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
    drawFinalSymbol(in: context, pixelSize: pixelSize)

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
    Usage: swift scripts/generate_appicon.swift [--preview-dir PATH]

    Always regenerates the formal AppIcon asset catalog. If --preview-dir is supplied,
    it also writes iconfinal_1024/256/128/32/16.png for visual review.
    """
}

private func parseOptions() throws -> Options {
    var previewDirectory: URL?
    let arguments = Array(CommandLine.arguments.dropFirst())
    var index = 0

    while index < arguments.count {
        switch arguments[index] {
        case "--preview-dir":
            guard index + 1 < arguments.count else {
                throw GeneratorError.invalidArguments("--preview-dir requires a path")
            }
            previewDirectory = URL(
                fileURLWithPath: arguments[index + 1],
                isDirectory: true
            ).standardizedFileURL
            index += 2
        case "--help", "-h":
            print(usage())
            exit(EXIT_SUCCESS)
        default:
            throw GeneratorError.invalidArguments("Unknown argument: \(arguments[index])")
        }
    }

    return Options(previewDirectory: previewDirectory)
}

private func generatePreviews(outputDirectory: URL) throws {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

    for pixelSize in previewSizes {
        let filename = "iconfinal_\(pixelSize).png"
        let image = try renderIcon(pixelSize: pixelSize)
        try writePNG(image, to: outputDirectory.appendingPathComponent(filename))
        print("Generated \(filename) (\(pixelSize)x\(pixelSize))")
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
        let image = try renderIcon(pixelSize: slot.pixelSize)
        try writePNG(image, to: appIconURL.appendingPathComponent(slot.filename))
        print("Generated \(slot.filename) (\(slot.pixelSize)x\(slot.pixelSize))")
    }
}

private func generate(options: Options) throws {
    try generateAppIcon()
    if let previewDirectory = options.previewDirectory {
        try generatePreviews(outputDirectory: previewDirectory)
    }
}

do {
    try generate(options: parseOptions())
} catch {
    let message = "Error: \(error.localizedDescription)\n\(usage())\n"
    FileHandle.standardError.write(Data(message.utf8))
    exit(EXIT_FAILURE)
}
