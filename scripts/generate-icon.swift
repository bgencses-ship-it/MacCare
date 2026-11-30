#!/usr/bin/env swift
import Foundation
import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let iconsetDir = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetDir)
try fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

let specs: [(name: String, pixels: Int)] = [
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

func renderIcon(size px: Int) -> Data? {
    let s = CGFloat(px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS Big Sur / Sonoma / Sequoia squircle inset (~10% padding)
    let inset = s * 0.095
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.045, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.2, green: 0.08, blue: 0.35, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for glossy CleanMyMac-style magenta/violet gradient
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.96, green: 0.22, blue: 0.58, alpha: 1.0),
        CGColor(red: 0.56, green: 0.22, blue: 0.92, alpha: 1.0),
        CGColor(red: 0.14, green: 0.16, blue: 0.48, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    // Soft top-left luminous glow
    let glowColors = [
        CGColor(red: 1.0, green: 0.72, blue: 0.88, alpha: 0.45),
        CGColor(red: 1.0, green: 0.72, blue: 0.88, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY - rect.height * 0.22),
            startRadius: 0,
            endCenter: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY - rect.height * 0.22),
            endRadius: rect.width * 0.55,
            options: []
        )
    }

    // Inner glass ring
    let ringCenter = CGPoint(x: s / 2, y: s / 2)
    let ringRadius = rect.width * 0.31
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.setLineWidth(max(1.0, s * 0.022))
    ctx.addArc(center: ringCenter, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Draw four-point sparkle emblem in the center + two accent stars
    func drawSparkle(center: CGPoint, radius r: CGFloat, alpha: CGFloat) {
        let path = CGMutablePath()
        let inner = r * 0.24
        path.move(to: CGPoint(x: center.x, y: center.y + r))
        path.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + inner, y: center.y + inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x + inner, y: center.y - inner))
        path.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - inner, y: center.y - inner))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x - inner, y: center.y + inner))
        path.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: s * 0.04, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.55))
        ctx.addPath(path)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: alpha))
        ctx.fillPath()
        ctx.restoreGState()
    }

    drawSparkle(center: CGPoint(x: s * 0.48, y: s * 0.50), radius: rect.width * 0.28, alpha: 0.98)
    drawSparkle(center: CGPoint(x: s * 0.70, y: s * 0.69), radius: rect.width * 0.11, alpha: 0.90)
    drawSparkle(center: CGPoint(x: s * 0.30, y: s * 0.31), radius: rect.width * 0.075, alpha: 0.78)

    // Subtle specular rim stroke
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for spec in specs {
    if let data = renderIcon(size: spec.pixels) {
        let outURL = URL(fileURLWithPath: iconsetDir).appendingPathComponent(spec.name)
        try data.write(to: outURL)
    }
}
print("Generated iconset at \(iconsetDir)")
