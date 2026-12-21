import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fileManager = FileManager.default
try fileManager.createDirectory(at: outputDir, withIntermediateDirectories: true)

let iconSpecs: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(pixels: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        return nil
    }

    rep.size = NSSize(width: pixels, height: pixels)

    guard let graphicsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        return nil
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphicsContext

    let ctx = graphicsContext.cgContext
    let size = CGFloat(pixels)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Outer macOS icon canvas margin (~10%).
    let inset = size * 0.09
    let cardRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(
        roundedRect: cardRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    // Soft drop shadow behind squircle.
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.025),
        blur: size * 0.06,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45)
    )
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 0.05, green: 0.08, blue: 0.11, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Dark slate-to-teal background gradient clipped inside squircle.
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.07, green: 0.14, blue: 0.20, alpha: 1.0),
        CGColor(red: 0.04, green: 0.07, blue: 0.11, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: size * 0.5, y: cardRect.maxY),
            end: CGPoint(x: size * 0.5, y: cardRect.minY),
            options: []
        )
    }

    // Subtle radial cyan glow in upper center.
    let glowColors = [
        CGColor(red: 0.18, green: 0.85, blue: 0.96, alpha: 0.28),
        CGColor(red: 0.18, green: 0.85, blue: 0.96, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        let glowCenter = CGPoint(x: size * 0.5, y: size * 0.58)
        ctx.drawRadialGradient(
            glow,
            startCenter: glowCenter,
            startRadius: 0,
            endCenter: glowCenter,
            endRadius: size * 0.44,
            options: []
        )
    }

    // Inner dashed drop-zone ring.
    let ringInset = size * 0.165
    let ringRect = CGRect(x: ringInset, y: ringInset, width: size - ringInset * 2, height: size - ringInset * 2)
    let ringRadius = ringRect.width * 0.20
    let ringPath = CGPath(
        roundedRect: ringRect,
        cornerWidth: ringRadius,
        cornerHeight: ringRadius,
        transform: nil
    )
    ctx.addPath(ringPath)
    ctx.setStrokeColor(CGColor(red: 0.35, green: 0.90, blue: 0.98, alpha: 0.32))
    ctx.setLineWidth(max(1.0, size * 0.018))
    let dashLength = max(2.0, size * 0.055)
    ctx.setLineDash(phase: 0, lengths: [dashLength, dashLength * 0.72])
    ctx.strokePath()
    ctx.setLineDash(phase: 0, lengths: [])

    // Central clean droplet glyph.
    let dropPath = CGMutablePath()
    let cx = size * 0.5
    let topY = size * 0.745
    let bottomY = size * 0.255
    let halfW = size * 0.195

    dropPath.move(to: CGPoint(x: cx, y: topY))
    dropPath.addCurve(
        to: CGPoint(x: cx + halfW, y: size * 0.445),
        control1: CGPoint(x: cx + size * 0.04, y: size * 0.65),
        control2: CGPoint(x: cx + halfW, y: size * 0.55)
    )
    dropPath.addCurve(
        to: CGPoint(x: cx, y: bottomY),
        control1: CGPoint(x: cx + halfW, y: size * 0.325),
        control2: CGPoint(x: cx + size * 0.105, y: bottomY)
    )
    dropPath.addCurve(
        to: CGPoint(x: cx - halfW, y: size * 0.445),
        control1: CGPoint(x: cx - size * 0.105, y: bottomY),
        control2: CGPoint(x: cx - halfW, y: size * 0.325)
    )
    dropPath.addCurve(
        to: CGPoint(x: cx, y: topY),
        control1: CGPoint(x: cx - halfW, y: size * 0.55),
        control2: CGPoint(x: cx - size * 0.04, y: size * 0.65)
    )
    dropPath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(dropPath)
    ctx.clip()

    let dropColors = [
        CGColor(red: 0.46, green: 0.96, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.06, green: 0.62, blue: 0.88, alpha: 1.0)
    ] as CFArray
    if let dropGradient = CGGradient(colorsSpace: colorSpace, colors: dropColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            dropGradient,
            start: CGPoint(x: cx - halfW * 0.4, y: topY),
            end: CGPoint(x: cx + halfW * 0.4, y: bottomY),
            options: []
        )
    }

    // Specular highlight arc inside droplet.
    let specRect = CGRect(x: cx - halfW * 0.62, y: size * 0.38, width: halfW * 0.46, height: size * 0.16)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.28))
    ctx.fillEllipse(in: specRect)
    ctx.restoreGState()

    // Crisp sparkle star accent.
    func drawSparkle(center: CGPoint, radius: CGFloat, alpha: CGFloat) {
        let star = CGMutablePath()
        let inner = radius * 0.26
        star.move(to: CGPoint(x: center.x, y: center.y + radius))
        star.addLine(to: CGPoint(x: center.x + inner, y: center.y + inner))
        star.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        star.addLine(to: CGPoint(x: center.x + inner, y: center.y - inner))
        star.addLine(to: CGPoint(x: center.x, y: center.y - radius))
        star.addLine(to: CGPoint(x: center.x - inner, y: center.y - inner))
        star.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        star.addLine(to: CGPoint(x: center.x - inner, y: center.y + inner))
        star.closeSubpath()

        ctx.addPath(star)
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha))
        ctx.fillPath()
    }

    drawSparkle(center: CGPoint(x: size * 0.685, y: size * 0.695), radius: size * 0.08, alpha: 0.92)
    drawSparkle(center: CGPoint(x: size * 0.77, y: size * 0.59), radius: size * 0.04, alpha: 0.68)

    ctx.restoreGState()

    // Subtle outer rim stroke for dark-mode separation.
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 0.45, green: 0.92, blue: 1.0, alpha: 0.35))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for spec in iconSpecs {
    guard let pngData = renderIcon(pixels: spec.pixels) else {
        fputs("Failed to render \(spec.name)\n", stderr)
        exit(1)
    }
    let fileURL = outputDir.appendingPathComponent(spec.name)
    try pngData.write(to: fileURL)
}
