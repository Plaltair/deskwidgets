#!/usr/bin/env swift
// Draws the animated picture of the "Animated picture" template: `swift Tools/make-gif.swift .`
// Twelve dots on a ring, each growing and shrinking a step after the one before, over a soft gradient.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let root = CommandLine.arguments.dropFirst().first ?? "."
let size = 240, frames = 24, dots = 12
let url = URL(fileURLWithPath: root).appendingPathComponent("Examples/widgets/images/gif/loop.gif")
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

func frame(_ n: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let gradient = CGGradient(colorsSpace: space, colors: [
        CGColor(red: 0.16, green: 0.14, blue: 0.40, alpha: 1), CGColor(red: 0.07, green: 0.42, blue: 0.55, alpha: 1),
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: CGFloat(size), y: 0), options: [])
    let center = CGFloat(size) / 2
    for dot in 0..<dots {
        let angle = Double(dot) / Double(dots) * 2 * .pi
        // The wave runs once around the ring in `frames` frames.
        let phase = (Double(n) / Double(frames) - Double(dot) / Double(dots)) * 2 * .pi
        let pulse = (cos(phase) + 1) / 2
        let radius = 7 + 12 * pulse
        let x = center + 78 * cos(angle), y = center + 78 * sin(angle)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35 + 0.65 * pulse))
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }
    return context.makeImage()!
}

guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames, nil) else { fatalError("no destination") }
CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for n in 0..<frames {
    CGImageDestinationAddImage(destination, frame(n),
                               [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary)
}
guard CGImageDestinationFinalize(destination) else { fatalError("could not write the GIF") }
print("wrote \(url.path)")
