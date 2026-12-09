#!/usr/bin/env swift
// Draws the DeskWidgets app icon with CoreGraphics and writes every size the asset catalog needs.
//
//   swift Tools/make-icon.swift                      # rewrites deskwidgets/Assets.xcassets/AppIcon.appiconset and docs/images/logo.png
//
// The picture is vector code, so it stays sharp at every size. Change the colors below and run it again.
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: Palette

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let skyTop = rgb(0x7C6BFF), skyMiddle = rgb(0x4B33C9), skyBottom = rgb(0x150C3D)
let teal = rgb(0x5EEAD4), pink = rgb(0xF9A8D4), amber = rgb(0xFCD34D)

// MARK: Drawing helpers (origin top-left, y grows down, like the widgets' own coordinates)

struct Painter {
    let ctx: CGContext

    func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// A superellipse close to Apple's icon shape.
    func squircle(_ r: CGRect) -> CGPath {
        let n: CGFloat = 5, steps = 240
        let path = CGMutablePath()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let c = cos(t), s = sin(t)
            let x = r.midX + r.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
            let y = r.midY + r.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
            i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()
        return path
    }

    func linear(_ colors: [CGColor], _ locations: [CGFloat], from a: CGPoint, to b: CGPoint) {
        let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// A frosted glass card: soft shadow, a faint white fill that is lighter at the top, a bright thin edge.
    func glass(_ r: CGRect, radius: CGFloat, strength: CGFloat = 1) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 22), blur: 46, color: rgb(0x0B0530, 0.45 * strength))
        ctx.addPath(rounded(r, radius)); ctx.setFillColor(rgb(0xFFFFFF, 0.14)); ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(rounded(r, radius)); ctx.clip()
        linear([rgb(0xFFFFFF, 0.34 * strength), rgb(0xFFFFFF, 0.10 * strength)], [0, 1],
               from: CGPoint(x: r.minX, y: r.minY), to: CGPoint(x: r.maxX * 0.9, y: r.maxY))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(rounded(r.insetBy(dx: 1.5, dy: 1.5), radius - 1.5))
        ctx.setStrokeColor(rgb(0xFFFFFF, 0.55)); ctx.setLineWidth(3); ctx.strokePath()
        ctx.restoreGState()
    }

    func pill(_ r: CGRect, _ color: CGColor) {
        ctx.addPath(rounded(r, r.height / 2)); ctx.setFillColor(color); ctx.fillPath()
    }
}

// MARK: The icon

func drawIcon(into ctx: CGContext, size: CGFloat) {
    // Work in a 1024 point design space.
    ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: size / 1024, y: -size / 1024)
    let p = Painter(ctx: ctx)
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)

    // Body shadow, as in the macOS icon template.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(p.squircle(body)); ctx.setFillColor(skyBottom); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(p.squircle(body)); ctx.clip()

    // Night sky: violet at the top, deep indigo at the bottom, with a bright glow behind the cards.
    p.linear([skyTop, skyMiddle, skyBottom], [0, 0.45, 1], from: CGPoint(x: 300, y: 100), to: CGPoint(x: 700, y: 924))
    let glow = CGGradient(colorsSpace: space, colors: [rgb(0xB8A8FF, 0.55), rgb(0xB8A8FF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 330, y: 330), startRadius: 0,
                           endCenter: CGPoint(x: 330, y: 330), endRadius: 520, options: [])

    // A thin bright arc across the corner, like light on glass.
    ctx.saveGState()
    ctx.addArc(center: CGPoint(x: 100, y: 100), radius: 560, startAngle: 0, endAngle: .pi / 2, clockwise: false)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.16)); ctx.setLineWidth(5); ctx.strokePath()
    ctx.restoreGState()

    // Card 1: a ring gauge (top left, the biggest).
    let a = CGRect(x: 168, y: 214, width: 470, height: 300)
    p.glass(a, radius: 74)
    let ringCenter = CGPoint(x: a.minX + 150, y: a.midY)
    ctx.setLineCap(.round); ctx.setLineWidth(34)
    ctx.addArc(center: ringCenter, radius: 84, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.22)); ctx.strokePath()
    ctx.addArc(center: ringCenter, radius: 84, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * 0.72, clockwise: false)
    ctx.setStrokeColor(teal); ctx.strokePath()
    p.pill(CGRect(x: a.minX + 282, y: a.midY - 52, width: 150, height: 30), rgb(0xFFFFFF, 0.92))
    p.pill(CGRect(x: a.minX + 282, y: a.midY - 4, width: 108, height: 22), rgb(0xFFFFFF, 0.5))
    p.pill(CGRect(x: a.minX + 282, y: a.midY + 34, width: 70, height: 22), rgb(0xFFFFFF, 0.5))

    // Card 2: a line chart (lower right).
    let b = CGRect(x: 436, y: 500, width: 388, height: 290)
    p.glass(b, radius: 70)
    let chart = b.insetBy(dx: 46, dy: 56)
    let values: [CGFloat] = [0.30, 0.52, 0.40, 0.70, 0.56, 0.88, 0.74]
    let points = values.enumerated().map { i, v in
        CGPoint(x: chart.minX + chart.width * CGFloat(i) / CGFloat(values.count - 1), y: chart.maxY - chart.height * v)
    }
    let area = CGMutablePath()
    area.move(to: CGPoint(x: chart.minX, y: chart.maxY)); points.forEach { area.addLine(to: $0) }
    area.addLine(to: CGPoint(x: chart.maxX, y: chart.maxY)); area.closeSubpath()
    ctx.saveGState(); ctx.addPath(area); ctx.clip()
    p.linear([rgb(0xF9A8D4, 0.55), rgb(0xF9A8D4, 0)], [0, 1], from: CGPoint(x: 0, y: chart.minY), to: CGPoint(x: 0, y: chart.maxY))
    ctx.restoreGState()
    ctx.setLineJoin(.round); ctx.setLineCap(.round); ctx.setLineWidth(22); ctx.setStrokeColor(pink)
    ctx.move(to: points[0]); points.dropFirst().forEach { ctx.addLine(to: $0) }; ctx.strokePath()
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: points.last!.x - 19, y: points.last!.y - 19, width: 38, height: 38))

    // Card 3: a play pill (bottom left).
    let c = CGRect(x: 190, y: 598, width: 220, height: 150)
    p.glass(c, radius: 75, strength: 0.9)
    ctx.setFillColor(amber)
    ctx.move(to: CGPoint(x: c.midX - 22, y: c.midY - 38)); ctx.addLine(to: CGPoint(x: c.midX + 44, y: c.midY))
    ctx.addLine(to: CGPoint(x: c.midX - 22, y: c.midY + 38)); ctx.closePath(); ctx.fillPath()

    ctx.restoreGState()

    // Rim light on the body edge.
    ctx.saveGState()
    ctx.addPath(p.squircle(body.insetBy(dx: 1.5, dy: 1.5))); ctx.setStrokeColor(rgb(0xFFFFFF, 0.22)); ctx.setLineWidth(3); ctx.strokePath()
    ctx.restoreGState()
}

// MARK: Output

func png(size: Int) -> Data {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    drawIcon(into: ctx, size: CGFloat(size))
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    return data as Data
}

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
let set = root.appendingPathComponent("deskwidgets/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

var images: [[String: String]] = []
for point in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = point * scale
        let name = "icon_\(point)x\(point)\(scale == 2 ? "@2x" : "").png"
        try png(size: pixels).write(to: set.appendingPathComponent(name))
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(point)x\(point)"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: set.appendingPathComponent("Contents.json"))

let logo = root.appendingPathComponent("docs/images/logo.png")
try FileManager.default.createDirectory(at: logo.deletingLastPathComponent(), withIntermediateDirectories: true)
try png(size: 1024).write(to: logo)
print("wrote \(images.count) icons and docs/images/logo.png")
